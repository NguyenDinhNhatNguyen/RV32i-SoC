`timescale 1ns/1ps
// Edge-case UVM tests for accel_apb. Reuses the agent and the scoreboard of tb/uvm_accel.
package accel_edge_pkg;
    import uvm_pkg::*;
    import accel_uvm_pkg::*;
    `include "uvm_macros.svh"

    // START accepted at cycle t: BUSY is read as 1 from t+1 to t+11 (1 CLR and 10 RUN cycles).
    localparam int BUSY_CYCLES = 11;
    // Two transfers of the driver are 3 + idle cycles apart.
    localparam int XFER_GAP = 3;

    // Scoreboard with the exact BUSY length, the 20-bit result width and the reset.
    class edge_scoreboard extends accel_scoreboard;
        `uvm_component_utils(edge_scoreboard)
        virtual rst_if rif;
        int     depth;          // STARTs since the last clearing START
        int     n_busy_wr, n_undef_wr, n_wrap, n_reset;

        int     cv_target, cv_phase, cv_depth;
        bit     cv_wrap, cv_wr, cv_busy;
        int     cv_rgn;
        covergroup cg_busy_write;
            cp_target: coverpoint cv_target {
                bins ctrl = {0}; bins status = {1}; bins a_buf = {2}; bins b_buf = {3};
            }
            cp_phase: coverpoint cv_phase {
                bins busy_early = {[1:BUSY_CYCLES-1]};
                bins busy_last  = {BUSY_CYCLES};
                bins idle_first = {BUSY_CYCLES+1};
            }
            x_target_phase: cross cp_target, cp_phase;
        endgroup
        covergroup cg_accum;
            cp_depth: coverpoint cv_depth { bins run[] = {[1:8]}; }
            cp_wrap:  coverpoint cv_wrap;
        endgroup
        covergroup cg_undef;
            cp_rgn: coverpoint cv_rgn {
                bins regs = {0}; bins a_buf = {1}; bins b_buf = {2}; bins c_buf = {3};
                bins outside = {[4:15]};
            }
            cp_wr: coverpoint cv_wr;
            x_rgn_wr: cross cp_rgn, cp_wr;
            cp_busy: coverpoint cv_busy;
        endgroup

        function new(string name, uvm_component parent);
            super.new(name, parent);
            cg_busy_write = new(); cg_accum = new(); cg_undef = new();
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual rst_if)::get(this, "", "rif", rif))
                `uvm_fatal("SB", "no rif")
        endfunction

        task run_phase(uvm_phase phase);
            forever begin
                @(posedge rif.req);
                foreach (a[i]) begin a[i] = 0; b[i] = 0; c[i] = 0; end
                irq_en = 0; started = 0; done = 0; depth = 0;
                n_reset++;
            end
        endtask

        function void write(apb_item t);
            longint    real_cycle, d;
            bit [11:0] w;
            bit        in_run, is_busy;
            int        starts_before, i;
            w          = {t.addr[11:2], 2'b00};
            real_cycle = t.cycle;
            d          = t.cycle - start_cycle;
            in_run     = started;
            is_busy    = in_run && d <= BUSY_CYCLES;

            if (undefined_addr(t.addr)) begin
                cv_rgn = t.addr[11:8]; cv_wr = t.write; cv_busy = is_busy; cg_undef.sample();
                if (t.write) n_undef_wr++;
            end
            if (is_busy && t.irq !== 1'b0)
                `uvm_error("IRQ_BUSY", $sformatf("irq=%0b %0d cycles after START", t.irq, d))
            if (in_run && t.write && d <= BUSY_CYCLES + 1) begin
                cv_target = -1;
                if (w == CTRL)                              cv_target = 0;
                if (w == STATUS)                            cv_target = 1;
                if (w >= A_BUF && w <= A_BUF + 12'h00C)     cv_target = 2;
                if (w >= B_BUF && w <= B_BUF + 12'h00C)     cv_target = 3;
                if (cv_target >= 0) begin
                    cv_phase = d; cg_busy_write.sample();
                    if (is_busy) n_busy_wr++;
                end
            end

            // The base scoreboard does not judge cycles 11 to 13 after START. Move them to the
            // side the spec gives: cycle 11 is still BUSY, from cycle 12 the run is finished.
            if (in_run && d == BUSY_CYCLES)               t.cycle = start_cycle + 10;
            if (in_run && d > BUSY_CYCLES && d < 14)      t.cycle = start_cycle + 14;
            starts_before = n_start;
            super.write(t);
            t.cycle = real_cycle;

            if (n_start != starts_before) begin
                start_cycle = real_cycle;
                depth   = t.wdata[2] ? depth + 1 : 1;
                cv_wrap = 0;
                // C_BUF is the 20-bit sum, sign-extended
                for (i = 0; i < 16; i++) begin
                    if (c[i] > 524287 || c[i] < -524288) cv_wrap = 1;
                    c[i] = $signed(c[i][19:0]);
                end
                if (cv_wrap) n_wrap++;
                cv_depth = depth; cg_accum.sample();
            end
        endfunction

        function void report_phase(uvm_phase phase);
            super.report_phase(phase);
            `uvm_info("SB", $sformatf(
                "BUSY writes: %0d, undefined writes: %0d, 20-bit wraps: %0d, resets: %0d",
                n_busy_wr, n_undef_wr, n_wrap, n_reset), UVM_NONE)
            `uvm_info("COV", $sformatf("busy write %.2f%%, accumulation %.2f%%, undefined %.2f%%",
                cg_busy_write.get_inst_coverage(), cg_accum.get_inst_coverage(),
                cg_undef.get_inst_coverage()), UVM_NONE)
        endfunction
    endclass

    class edge_base_seq extends accel_base_seq;
        `uvm_object_utils(edge_base_seq)
        rand bit [31:0] av[4], bv[4];
        virtual rst_if rif;
        function new(string name = "edge_base_seq"); super.new(name); endfunction

        task load_random();
            if (!this.randomize()) `uvm_fatal("SEQ", "randomize failed")
            load(av, bv);
        endtask

        // Reads back everything software can see, the scoreboard compares it
        task read_all();
            int i;
            xfer(0, CTRL, 0);
            xfer(0, STATUS, 0);
            xfer(0, INFO, 0);
            for (i = 0; i < 4; i++)  xfer(0, A_BUF + i*4, 0);
            for (i = 0; i < 4; i++)  xfer(0, B_BUF + i*4, 0);
            for (i = 0; i < 16; i++) xfer(0, C_BUF + i*4, 0);
        endtask
    endclass

    // Every undefined offset, read and written, and every write to C_BUF return PSLVERR and
    // change nothing. The submitted RTL gives 168 read and 120 write errors here.
    class undef_access_seq extends edge_base_seq;
        `uvm_object_utils(undef_access_seq)
        function new(string name = "undef_access_seq"); super.new(name); endfunction
        function bit defined_write(int ad);
            return ad <= 'h008 || (ad >= 'h100 && ad <= 'h10C) || (ad >= 'h200 && ad <= 'h20C);
        endfunction
        task body();
            int ad;
            load_random();
            xfer(1, CTRL, 32'h3);
            xfer(0, STATUS, 0, 16);
            for (ad = 0; ad < 4096; ad += 4)
                if (!defined_write(ad)) begin
                    if (ad[11:8] != 4'h3 || ad > 'h33C) xfer(0, ad[11:0], 0);
                    xfer(1, ad[11:0], 32'hFFFF_FFFF);
                end
            read_all();
            // INFO is defined and read-only, a write is ignored without an error
            xfer(1, INFO, 32'hFFFF_FFFF);
            read_all();
            // Errors during a run do not disturb it
            xfer(1, CTRL, 32'h1);
            xfer(1, 12'h00C, 32'hFFFF_FFFF);
            xfer(0, 12'h400, 0);
            xfer(1, C_BUF,   32'hFFFF_FFFF);
            xfer(0, STATUS, 0, 16);
            read_all();
        endtask
    endclass

    // Longest accumulation the spec allows, at both ends of the range, and one START more
    class accum_limit_seq extends edge_base_seq;
        `uvm_object_utils(accum_limit_seq)
        function new(string name = "accum_limit_seq"); super.new(name); endfunction
        task body();
            bit [31:0] a4[4], b4[4];
            int s, k;
            for (s = 0; s < 2; s++) begin
                for (k = 0; k < 4; k++) begin
                    a4[k] = 32'h8080_8080;
                    b4[k] = (s == 0) ? 32'h8080_8080 : 32'h7F7F_7F7F;
                end
                load(a4, b4);
                for (k = 0; k < 7; k++) run_and_check(k != 0, k[0]);
            end
            // 8 runs of -128 x -128 give 524288, outside the spec: the sum wraps to -524288
            for (k = 0; k < 4; k++) begin a4[k] = 32'h8080_8080; b4[k] = 32'h8080_8080; end
            load(a4, b4);
            for (k = 0; k < 8; k++) run_and_check(k != 0, 0);
            // A START without ACC_KEEP recovers from the wrap
            load_random();
            run_and_check(0, 0);
            // ACC_KEEP without START does nothing
            xfer(1, CTRL, 32'h4);
            xfer(0, STATUS, 0, 16);
            read_all();
        endtask
    endclass

    // CTRL, STATUS, A and B written at every reachable cycle of a run, up to the first idle one
    class busy_write_seq extends edge_base_seq;
        `uvm_object_utils(busy_write_seq)
        function new(string name = "busy_write_seq"); super.new(name); endfunction
        task body();
            int gap, tgt;
            bit ie;
            for (gap = 0; gap <= BUSY_CYCLES + 1 - XFER_GAP; gap++)
                for (tgt = 0; tgt < 10; tgt++) begin
                    ie = gap[0] ^ tgt[0];
                    load_random();
                    xfer(1, CTRL, {30'd0, ie, 1'b1});
                    case (tgt)
                        0:          xfer(1, CTRL, {29'd0, 1'b1, ~ie, 1'b1}, gap);
                        1:          xfer(1, STATUS, 32'h2, gap);
                        2, 3, 4, 5: xfer(1, A_BUF + (tgt-2)*4, ~av[tgt-2], gap);
                        default:    xfer(1, B_BUF + (tgt-6)*4, ~bv[tgt-6], gap);
                    endcase
                    xfer(0, STATUS, 0, 16);
                    read_all();
                    xfer(1, STATUS, 32'h2);
                    xfer(0, STATUS, 0);
                end
        endtask
    endclass

    // irq = DONE & IRQ_EN through every way of setting and clearing the two bits
    class irq_seq extends edge_base_seq;
        `uvm_object_utils(irq_seq)
        function new(string name = "irq_seq"); super.new(name); endfunction
        task body();
            int gap;
            repeat (20) begin
                load_random();
                xfer(1, CTRL, 32'h2);               // Enable with no run
                xfer(0, STATUS, 0);
                xfer(1, CTRL, 32'h3);
                xfer(0, STATUS, 0);
                xfer(0, STATUS, 0, 16);             // irq high
                xfer(1, CTRL, 32'h0);               // Mask, DONE stays
                xfer(0, STATUS, 0);
                xfer(1, CTRL, 32'h2);               // Unmask, irq comes back
                xfer(0, STATUS, 0);
                xfer(1, STATUS, 32'hFFFF_FFFD);     // bit1 = 0 does not clear DONE
                xfer(0, STATUS, 0);
                xfer(1, STATUS, 32'h2);
                xfer(0, STATUS, 0);
                xfer(1, CTRL, 32'h3);               // Leave DONE set for the next START
                xfer(0, STATUS, 0, 16);
                xfer(1, CTRL, 32'h3);               // START alone clears DONE and irq
                xfer(0, STATUS, 0);
                xfer(0, STATUS, 0, 16);
                read_all();
                xfer(1, STATUS, 32'h2);
            end
            // First cycle in which DONE and irq are visible
            for (gap = 0; gap <= 12; gap++) begin
                xfer(1, CTRL, 32'h3);
                xfer(0, STATUS, 0, gap);
                xfer(1, STATUS, 32'h2, 16);
            end
        endtask
    endclass

    // Reset at every cycle of a run, then a run with ACC_KEEP, which must start from 0
    class reset_seq extends edge_base_seq;
        `uvm_object_utils(reset_seq)
        function new(string name = "reset_seq"); super.new(name); endfunction
        task body();
            int k;
            for (k = 0; k <= 14; k++) begin
                load_random();
                xfer(1, CTRL, 32'h3);
                rif.pulse(k);
                read_all();
                load_random();
                run_and_check(1, 1);
                read_all();
            end
        endtask
    endclass

    // Short trace for the waveform figure
    class wave_seq extends edge_base_seq;
        `uvm_object_utils(wave_seq)
        function new(string name = "wave_seq"); super.new(name); endfunction
        task body();
            xfer(1, A_BUF, 32'h0403_0201);
            xfer(1, B_BUF, 32'h0000_0005);
            xfer(1, CTRL, 32'h3);
            xfer(1, A_BUF, 32'hDEAD_BEEF);
            xfer(0, STATUS, 0, 8);
            xfer(0, C_BUF, 0);
            xfer(1, STATUS, 32'h2);
            xfer(0, 12'h110, 0, 2);
            xfer(1, 12'h210, 32'hFFFF_FFFF);
        endtask
    endclass

    class edge_base_test extends accel_base_test;
        `uvm_component_utils(edge_base_test)
        virtual rst_if rif;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            accel_scoreboard::type_id::set_type_override(edge_scoreboard::get_type());
            if (!uvm_config_db#(virtual rst_if)::get(this, "", "rif", rif))
                `uvm_fatal("TEST", "no rif")
            super.build_phase(phase);
        endfunction
    endclass

    `define EDGE_TEST(NAME, SEQ) \
    class NAME extends edge_base_test; \
        `uvm_component_utils(NAME) \
        function new(string name, uvm_component parent); super.new(name, parent); endfunction \
        virtual function accel_base_seq make_seq(); \
            SEQ s; \
            s = SEQ::type_id::create("s"); \
            s.rif = rif; \
            return s; \
        endfunction \
    endclass

    `EDGE_TEST(accel_undef_access_test, undef_access_seq)
    `EDGE_TEST(accel_accum_limit_test, accum_limit_seq)
    `EDGE_TEST(accel_busy_write_test,  busy_write_seq)
    `EDGE_TEST(accel_irq_test,         irq_seq)
    `EDGE_TEST(accel_reset_test,       reset_seq)
    `EDGE_TEST(accel_wave_test,        wave_seq)
endpackage
