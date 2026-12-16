`timescale 1ns/1ps
// UVM environment for accel_apb. The scoreboard is written from docs/spec/accel.md.
package accel_uvm_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    localparam bit [11:0] CTRL = 12'h000, STATUS = 12'h004, INFO = 12'h008;
    localparam bit [11:0] A_BUF = 12'h100, B_BUF = 12'h200, C_BUF = 12'h300;

    class apb_item extends uvm_sequence_item;
        bit          write;
        bit [11:0]   addr;
        bit [31:0]   wdata, rdata;
        bit          slverr, irq;
        int unsigned idle;      // Idle cycles before the transfer
        longint      cycle;     // Cycle of the access phase, set by the monitor
        `uvm_object_utils(apb_item)
        function new(string name = "apb_item"); super.new(name); endfunction
    endclass

    class apb_driver extends uvm_driver #(apb_item);
        `uvm_component_utils(apb_driver)
        virtual apb_if vif;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
                `uvm_fatal("DRV", "no vif")
        endfunction
        task run_phase(uvm_phase phase);
            apb_item it;
            vif.psel <= 0; vif.penable <= 0; vif.pwrite <= 0; vif.paddr <= 0; vif.pwdata <= 0;
            wait (vif.rst_n === 1'b1);
            forever begin
                seq_item_port.get_next_item(it);
                repeat (it.idle) @(posedge vif.clk);
                @(posedge vif.clk);
                vif.psel <= 1; vif.penable <= 0; vif.pwrite <= it.write;
                vif.paddr <= it.addr; vif.pwdata <= it.wdata;
                @(posedge vif.clk);
                vif.penable <= 1;
                do @(posedge vif.clk); while (vif.pready !== 1'b1);
                it.rdata = vif.prdata; it.slverr = vif.pslverr;
                vif.psel <= 0; vif.penable <= 0;
                seq_item_port.item_done();
            end
        endtask
    endclass

    class apb_monitor extends uvm_monitor;
        `uvm_component_utils(apb_monitor)
        virtual apb_if vif;
        uvm_analysis_port #(apb_item) ap;
        function new(string name, uvm_component parent);
            super.new(name, parent);
            ap = new("ap", this);
        endfunction
        function void build_phase(uvm_phase phase);
            if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
                `uvm_fatal("MON", "no vif")
        endfunction
        task run_phase(uvm_phase phase);
            apb_item it;
            longint cyc = 0;
            forever begin
                @(posedge vif.clk);
                cyc++;
                if (vif.rst_n === 1'b1 && vif.psel && vif.penable && vif.pready) begin
                    it = apb_item::type_id::create("it");
                    it.write = vif.pwrite; it.addr = vif.paddr; it.wdata = vif.pwdata;
                    it.rdata = vif.prdata; it.slverr = vif.pslverr; it.irq = vif.irq;
                    it.cycle = cyc;
                    ap.write(it);
                end
            end
        endtask
    endclass

    class accel_scoreboard extends uvm_subscriber #(apb_item);
        `uvm_component_utils(accel_scoreboard)
        bit [7:0] a[16], b[16];
        int       c[16];
        bit       irq_en, started, done;
        longint   start_cycle;
        int       n_start, n_c_checked, n_slverr;

        // Sampled values for functional coverage
        int       cv_val;
        bit       cv_keep, cv_irq_en, cv_write, cv_err;
        int       cv_region;
        covergroup cg_operand;
            cp_val: coverpoint cv_val {
                bins min_neg = {-128};
                bins neg     = {[-127:-2]};
                bins minus1  = {-1};
                bins zero    = {0};
                bins plus1   = {1};
                bins pos     = {[2:126]};
                bins max_pos = {127};
            }
        endgroup
        covergroup cg_start;
            cp_keep: coverpoint cv_keep;
            cp_irq:  coverpoint cv_irq_en;
            x_keep_irq: cross cp_keep, cp_irq;
        endgroup
        covergroup cg_access;
            cp_region: coverpoint cv_region {
                bins ctrl_regs = {0};
                bins a_buf     = {1};
                bins b_buf     = {2};
                bins c_buf     = {3};
                bins outside   = {[4:15]};
            }
            cp_write: coverpoint cv_write;
            x_region_rw: cross cp_region, cp_write;
        endgroup

        function new(string name, uvm_component parent);
            super.new(name, parent);
            cg_operand = new(); cg_start = new(); cg_access = new();
        endfunction

        function bit undefined_addr(bit [11:0] ad);
            bit [11:0] w;
            w = {ad[11:2], 2'b00};
            if (w inside {CTRL, STATUS, INFO}) return 0;
            if (w >= A_BUF && w <= A_BUF + 12'h00C) return 0;
            if (w >= B_BUF && w <= B_BUF + 12'h00C) return 0;
            if (w >= C_BUF && w <= C_BUF + 12'h03C) return 0;
            return 1;
        endfunction

        function void write(apb_item t);
            bit [11:0] w;
            bit        busy, exp_err;
            int        idx, s, i, j, k;
            w = {t.addr[11:2], 2'b00};
            busy = started && (t.cycle - start_cycle) < 11;
            if (started && (t.cycle - start_cycle) >= 14) begin
                done = 1; started = 0;
            end

            cv_region = t.addr[11:8]; cv_write = t.write; cg_access.sample();

            exp_err = undefined_addr(t.addr) || (t.write && w >= C_BUF && w <= C_BUF + 12'h03C);
            if (t.slverr !== exp_err)
                `uvm_error("SLVERR", $sformatf("%s 0x%03h: pslverr=%0b, spec says %0b",
                           t.write ? "write" : "read ", t.addr, t.slverr, exp_err))
            if (t.slverr) n_slverr++;
            if (exp_err || t.slverr) return;

            if (!busy && !started && t.irq !== (done & irq_en))
                `uvm_error("IRQ", $sformatf("irq=%0b, expected DONE(%0b) & IRQ_EN(%0b)",
                           t.irq, done, irq_en))

            if (t.write) begin
                if (w == CTRL && !busy) begin
                    irq_en = t.wdata[1];
                    if (t.wdata[0]) begin
                        for (i = 0; i < 4; i++)
                            for (j = 0; j < 4; j++) begin
                                s = t.wdata[2] ? c[i*4+j] : 0;
                                for (k = 0; k < 4; k++)
                                    s += $signed(a[i*4+k]) * $signed(b[k*4+j]);
                                c[i*4+j] = s;
                            end
                        for (i = 0; i < 16; i++) begin
                            cv_val = $signed(a[i]); cg_operand.sample();
                            cv_val = $signed(b[i]); cg_operand.sample();
                        end
                        cv_keep = t.wdata[2]; cv_irq_en = t.wdata[1]; cg_start.sample();
                        started = 1; done = 0; start_cycle = t.cycle; n_start++;
                    end
                end else if (w == STATUS) begin
                    if (t.wdata[1] && !started) done = 0;
                end else if (!busy && t.addr[11:8] == 1) begin
                    idx = w[3:2];
                    for (i = 0; i < 4; i++) a[idx*4+i] = t.wdata[i*8 +: 8];
                end else if (!busy && t.addr[11:8] == 2) begin
                    idx = w[3:2];
                    for (i = 0; i < 4; i++) b[idx*4+i] = t.wdata[i*8 +: 8];
                end
            end else begin
                case (t.addr[11:8])
                    0: begin
                        if (w == INFO && t.rdata !== 32'h0408_140A)
                            `uvm_error("INFO", $sformatf("INFO=0x%08h", t.rdata))
                        if (w == CTRL && t.rdata !== {30'd0, irq_en, 1'b0})
                            `uvm_error("CTRL", $sformatf("CTRL=0x%08h", t.rdata))
                        if (w == STATUS) begin
                            if (busy && t.rdata[1:0] !== 2'b01)
                                `uvm_error("STATUS", $sformatf("expected BUSY, got %b", t.rdata[1:0]))
                            if (!busy && !started && t.rdata[1:0] !== {done, 1'b0})
                                `uvm_error("STATUS", $sformatf("expected DONE=%0b, got %b",
                                           done, t.rdata[1:0]))
                        end
                    end
                    1, 2: begin
                        idx = w[3:2];
                        for (i = 0; i < 4; i++)
                            if (t.rdata[i*8 +: 8] !== (t.addr[11:8] == 1 ? a[idx*4+i] : b[idx*4+i]))
                                `uvm_error("BUF", $sformatf("read 0x%03h byte %0d = 0x%02h",
                                           t.addr, i, t.rdata[i*8 +: 8]))
                    end
                    3: if (!busy && !started) begin
                        idx = w[5:2];
                        n_c_checked++;
                        if ($signed(t.rdata) !== c[idx])
                            `uvm_error("RESULT", $sformatf("C[%0d][%0d] = %0d, expected %0d",
                                       idx/4, idx%4, $signed(t.rdata), c[idx]))
                    end
                endcase
            end
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("SB", $sformatf(
                "STARTs: %0d, result words checked: %0d, PSLVERR responses: %0d",
                n_start, n_c_checked, n_slverr), UVM_NONE)
            `uvm_info("COV", $sformatf("operand %.2f%%, start options %.2f%%, access %.2f%%",
                cg_operand.get_inst_coverage(), cg_start.get_inst_coverage(),
                cg_access.get_inst_coverage()), UVM_NONE)
        endfunction
    endclass

    class accel_env extends uvm_env;
        `uvm_component_utils(accel_env)
        apb_driver                drv;
        apb_monitor               mon;
        uvm_sequencer #(apb_item) sqr;
        accel_scoreboard          sb;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            drv = apb_driver::type_id::create("drv", this);
            mon = apb_monitor::type_id::create("mon", this);
            sqr = new("sqr", this);
            sb  = accel_scoreboard::type_id::create("sb", this);
        endfunction
        function void connect_phase(uvm_phase phase);
            drv.seq_item_port.connect(sqr.seq_item_export);
            mon.ap.connect(sb.analysis_export);
        endfunction
    endclass

    // Common register helpers for all sequences
    class accel_base_seq extends uvm_sequence #(apb_item);
        `uvm_object_utils(accel_base_seq)
        function new(string name = "accel_base_seq"); super.new(name); endfunction

        task xfer(bit wr, bit [11:0] ad, bit [31:0] d, int unsigned idle_cycles = 0);
            apb_item it;
            it = apb_item::type_id::create("it");
            start_item(it);
            it.write = wr; it.addr = ad; it.wdata = d; it.idle = idle_cycles;
            finish_item(it);
        endtask

        task load(bit [31:0] av[4], bit [31:0] bv[4]);
            int i;
            for (i = 0; i < 4; i++) xfer(1, A_BUF + i*4, av[i]);
            for (i = 0; i < 4; i++) xfer(1, B_BUF + i*4, bv[i]);
        endtask

        task run_and_check(bit keep, bit ie);
            int i;
            xfer(1, CTRL, {29'd0, keep, ie, 1'b1});
            xfer(0, STATUS, 0, 16);
            for (i = 0; i < 16; i++) xfer(0, C_BUF + i*4, 0);
            xfer(1, STATUS, 32'h2);
            xfer(0, STATUS, 0);
        endtask
    endclass

    class random_seq extends accel_base_seq;
        `uvm_object_utils(random_seq)
        rand bit [31:0] av[4], bv[4];
        rand bit        ie;
        function new(string name = "random_seq"); super.new(name); endfunction
        task body();
            repeat (2000) begin
                if (!this.randomize()) `uvm_fatal("SEQ", "randomize failed")
                load(av, bv);
                run_and_check(0, ie);
            end
        endtask
    endclass

    class corner_seq extends accel_base_seq;
        `uvm_object_utils(corner_seq)
        function new(string name = "corner_seq"); super.new(name); endfunction
        task body();
            bit [7:0]  vals[5];
            bit [31:0] av[4], bv[4];
            int x, y, i;
            vals[0] = 8'h80; vals[1] = 8'hFF; vals[2] = 8'h00; vals[3] = 8'h01; vals[4] = 8'h7F;
            for (x = 0; x < 5; x++)
                for (y = 0; y < 5; y++) begin
                    for (i = 0; i < 4; i++) begin av[i] = {4{vals[x]}}; bv[i] = {4{vals[y]}}; end
                    load(av, bv);
                    run_and_check(0, 0);
                end
            // Identity times a ramp matrix
            for (i = 0; i < 4; i++) begin
                av[i] = 32'h1 << (8*i);
                bv[i] = {8'(i*4+3), 8'(i*4+2), 8'(i*4+1), 8'(i*4)};
            end
            load(av, bv);
            run_and_check(0, 0);
        endtask
    endclass

    class acc_irq_seq extends accel_base_seq;
        `uvm_object_utils(acc_irq_seq)
        rand bit [31:0] av[4], bv[4];
        function new(string name = "acc_irq_seq"); super.new(name); endfunction
        task body();
            int chain, k;
            xfer(0, INFO, 0);
            for (chain = 0; chain < 200; chain++) begin
                // One clearing START, then up to 6 STARTs with ACC_KEEP
                for (k = 0; k < 1 + (chain % 7); k++) begin
                    if (!this.randomize()) `uvm_fatal("SEQ", "randomize failed")
                    load(av, bv);
                    xfer(0, A_BUF, 0);
                    xfer(0, B_BUF + 12, 0);
                    run_and_check(k != 0, chain[0]);
                    xfer(0, CTRL, 0);
                end
            end
            // Writes while BUSY must be ignored
            av = '{32'h01020304, 32'h05060708, 32'h090A0B0C, 32'h0D0E0F10};
            bv = av;
            load(av, bv);
            xfer(1, CTRL, 32'h1);
            xfer(1, A_BUF, 32'hDEAD_BEEF);
            xfer(0, STATUS, 0);
            xfer(0, A_BUF, 0, 20);
            for (k = 0; k < 16; k++) xfer(0, C_BUF + k*4, 0);
        endtask
    endclass

    class error_seq extends accel_base_seq;
        `uvm_object_utils(error_seq)
        function new(string name = "error_seq"); super.new(name); endfunction
        task body();
            int ad;
            // Every word offset of the 4 KB window, read
            for (ad = 0; ad < 4096; ad += 4) xfer(0, ad[11:0], 0);
            // Writes into the read-only result buffer
            for (ad = 'h300; ad <= 'h33C; ad += 4) xfer(1, ad[11:0], 32'h1234_5678);
        endtask
    endclass

    class accel_base_test extends uvm_test;
        `uvm_component_utils(accel_base_test)
        accel_env env;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            env = accel_env::type_id::create("env", this);
        endfunction
        virtual function accel_base_seq make_seq();
            return null;
        endfunction
        task run_phase(uvm_phase phase);
            accel_base_seq s;
            phase.raise_objection(this);
            s = make_seq();
            s.start(env.sqr);
            #200;
            phase.drop_objection(this);
        endtask
    endclass

    `define ACCEL_TEST(NAME, SEQ) \
    class NAME extends accel_base_test; \
        `uvm_component_utils(NAME) \
        function new(string name, uvm_component parent); super.new(name, parent); endfunction \
        virtual function accel_base_seq make_seq(); \
            SEQ s; \
            s = SEQ::type_id::create("s"); \
            return s; \
        endfunction \
    endclass

    `ACCEL_TEST(accel_random_test,  random_seq)
    `ACCEL_TEST(accel_corner_test,  corner_seq)
    `ACCEL_TEST(accel_acc_irq_test, acc_irq_seq)
    `ACCEL_TEST(accel_error_test,   error_seq)
endpackage
