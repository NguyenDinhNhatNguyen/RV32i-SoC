`timescale 1ns/1ps
// Self-checking testbench for sysctrl_apb (V2-06). Prints "PASS: ..." at the end if every check
// passes. The tb builds the two resets the same way as soc_top: POR_RESETn = pin through a
// 2-flop synchronizer, PRESETn = (pin AND wdt_rst_n) through another one.
module tb_sysctrl_apb;
    localparam [31:0] ID  = 32'h0036_0200;
    localparam [31:0] KEY = 32'h5A5A_A5A5;
    localparam        RSTC = 8;

    reg          PCLK = 1'b0;
    reg          pin_rst_n = 1'b0;
    reg          PSEL = 1'b0;
    reg          PENABLE = 1'b0;
    reg          PWRITE = 1'b0;
    reg  [11:0]  PADDR = 12'd0;
    reg  [31:0]  PWDATA = 32'd0;
    wire [31:0]  PRDATA;
    wire         PREADY;
    wire         PSLVERR;
    wire         irq, wdt_rst_n, boot_lock, core1_run;

    // Reset synchronizers, same behavior as rtl/bus/reset_sync.v
    reg por_m = 1'b0, por_s = 1'b0, sys_m = 1'b0, sys_s = 1'b0;
    wire sys_in = pin_rst_n & wdt_rst_n;
    always @(posedge PCLK or negedge pin_rst_n)
        if (!pin_rst_n) begin por_m <= 1'b0; por_s <= 1'b0; end
        else            begin por_m <= 1'b1; por_s <= por_m; end
    always @(posedge PCLK or negedge sys_in)
        if (!sys_in)    begin sys_m <= 1'b0; sys_s <= 1'b0; end
        else            begin sys_m <= 1'b1; sys_s <= sys_m; end
    wire POR_RESETn = por_s;
    wire PRESETn    = sys_s;

    sysctrl_apb #(.SOC_ID(ID), .WDT_KEY(KEY), .RST_CYCLES(RSTC)) dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .POR_RESETn(POR_RESETn),
        .PSEL(PSEL), .PENABLE(PENABLE), .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA),
        .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR),
        .irq(irq), .wdt_rst_n(wdt_rst_n), .boot_lock(boot_lock), .core1_run(core1_run)
    );

    localparam HALF = 10;      // Half period (ns): 50 MHz
    always #HALF PCLK = ~PCLK;

    localparam [11:0] A_ID = 12'h000, A_CAUSE = 12'h004, A_LOCK = 12'h008, A_CTRL = 12'h00C,
                      A_LOAD = 12'h010, A_KICK = 12'h014, A_COUNT = 12'h018,
                      A_STATUS = 12'h01C, A_CORE1 = 12'h020;

    integer      errors = 0;
    reg  [31:0]  rd, c1, c2;
    reg          err_seen;
    integer      k, low_cycles;

    task check;
        input        cond;
        input [8*48-1:0] tag;
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s (t=%0t)", tag, $time);
            end
        end
    endtask

    task apb_write;
        input [11:0] a;
        input [31:0] d;
        begin
            @(negedge PCLK); PSEL = 1; PWRITE = 1; PADDR = a; PWDATA = d; PENABLE = 0;
            @(negedge PCLK); PENABLE = 1;
            #(HALF-2) err_seen = PSLVERR;
            @(negedge PCLK); PSEL = 0; PENABLE = 0; PWRITE = 0;
        end
    endtask

    task apb_read;
        input [11:0] a;
        begin
            @(negedge PCLK); PSEL = 1; PWRITE = 0; PADDR = a; PENABLE = 0;
            @(negedge PCLK); PENABLE = 1;
            #(HALF-2) rd = PRDATA; err_seen = PSLVERR;
            @(negedge PCLK); PSEL = 0; PENABLE = 0;
        end
    endtask

    task wait_clks;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1) @(posedge PCLK);
            @(negedge PCLK);
        end
    endtask

    // APB write whose access cycle is the cycle where WDT_COUNT is 0 (at_zero), for the
    // same-cycle cases. Waits until the count is 1, so the next rising edge makes it 0, then
    // the access phase (PENABLE = 1) covers the following rising edge. Checks the alignment.
    task apb_write_at_zero;
        input [11:0] a;
        input [31:0] d;
        integer i;
        begin
            @(negedge PCLK);
            i = 0;
            while (dut.cnt_q != 32'd1 && i < 2000) begin @(negedge PCLK); i = i + 1; end
            PSEL = 1; PWRITE = 1; PADDR = a; PWDATA = d; PENABLE = 0;
            @(negedge PCLK); PENABLE = 1;
            check(dut.cnt_q == 32'd0 && dut.en_q, "write aligned to WDT_COUNT = 0");
            @(negedge PCLK); PSEL = 0; PENABLE = 0; PWRITE = 0;
        end
    endtask

    // Wait for the system reset to be released (PRESETn = 1), at most 100 cycles
    task wait_run;
        integer i;
        begin
            i = 0;
            while (!PRESETn && i < 100) begin @(negedge PCLK); i = i + 1; end
            check(PRESETn, "system reset released");
            wait_clks(1);
        end
    endtask

    task check_defaults;
        input [8*16-1:0] when;
        begin
            apb_read(A_ID);     check(!err_seen && rd == ID,            "SOC_ID");
            apb_read(A_LOCK);   check(!err_seen && rd == 32'd0,         "BOOT_LOCK reset 0");
            apb_read(A_CTRL);   check(!err_seen && rd == 32'd0,         "WDT_CTRL reset 0");
            apb_read(A_LOAD);   check(!err_seen && rd == 32'hFFFF_FFFF, "WDT_LOAD reset");
            apb_read(A_COUNT);  check(!err_seen && rd == 32'hFFFF_FFFF, "WDT_COUNT reset, stopped");
            apb_read(A_STATUS); check(!err_seen && rd == 32'd0,         "WDT_STATUS reset 0");
            apb_read(A_CORE1);  check(!err_seen && rd == 32'd0,         "CORE1_CTRL reset 0");
            apb_read(A_KICK);   check(!err_seen && rd == 32'd0,         "WDT_KICK reads 0");
            check(!boot_lock && !core1_run && !irq && wdt_rst_n,        "outputs after reset");
            if (errors != 0) $display("  (defaults checked %0s)", when);
        end
    endtask

    initial begin
        // ---- 1. Pin reset, reset values ----
        wait_clks(3); pin_rst_n = 1'b1; wait_run;
        check_defaults("after pin reset");
        apb_read(A_CAUSE); check(!err_seen && rd == 32'h1, "RESET_CAUSE = PIN after pin reset");

        // ---- 2. PSLVERR ----
        apb_write(A_ID, 32'h1234);     check(err_seen, "write SOC_ID -> PSLVERR");
        apb_write(A_COUNT, 32'h1234);  check(err_seen, "write WDT_COUNT -> PSLVERR");
        apb_read(12'h024);             check(err_seen && rd == 32'd0, "read 0x24 -> PSLVERR");
        apb_write(12'h024, 32'h1);     check(err_seen, "write 0x24 -> PSLVERR");
        apb_read(12'hFFC);             check(err_seen, "read 0xFFC -> PSLVERR");
        apb_read(12'h009);             check(err_seen, "misaligned read -> PSLVERR");
        apb_write(12'h00A, 32'h1);     check(err_seen, "misaligned write -> PSLVERR");
        apb_read(A_LOCK);              check(rd == 32'd0, "misaligned write did not set LOCK");
        apb_read(A_ID);                check(rd == ID, "SOC_ID unchanged");

        // ---- 3. BOOT_LOCK write-1-to-set, sticky until reset ----
        apb_write(A_LOCK, 32'h0);      check(!err_seen, "write LOCK 0");
        apb_read(A_LOCK);              check(rd == 32'd0 && !boot_lock, "LOCK 0 ignored");
        apb_write(A_LOCK, 32'h1);      apb_read(A_LOCK);
        check(rd == 32'h1 && boot_lock, "LOCK set");
        apb_write(A_LOCK, 32'h0);      apb_read(A_LOCK);
        check(rd == 32'h1 && boot_lock, "LOCK cannot be cleared by software");

        // ---- 4. CORE1_CTRL ----
        apb_write(A_CORE1, 32'hFFFF_FFFF); apb_read(A_CORE1);
        check(rd == 32'h1 && core1_run, "CORE1 RUN set, 1 bit kept");
        apb_write(A_CORE1, 32'h0);     apb_read(A_CORE1);
        check(rd == 32'h0 && !core1_run, "CORE1 RUN cleared");

        // ---- 5. RESET_CAUSE write-1-to-clear ----
        apb_write(A_CAUSE, 32'h2);     apb_read(A_CAUSE);
        check(rd == 32'h1, "CAUSE W1C bit1 leaves PIN");
        apb_write(A_CAUSE, 32'h1);     apb_read(A_CAUSE);
        check(rd == 32'h0, "CAUSE W1C clears PIN");

        // ---- 6. Watchdog count, kick ----
        apb_write(A_LOAD, 32'd1000);
        apb_read(A_COUNT);             check(rd == 32'hFFFF_FFFF, "count does not move while EN = 0");
        apb_write(A_CTRL, 32'h1);      // EN, no IRQ_EN, no RST_EN
        apb_read(A_COUNT); c1 = rd;
        check(c1 <= 32'd1000 && c1 >= 32'd990, "EN 0->1 loads WDT_LOAD");
        wait_clks(50);
        apb_read(A_COUNT); c2 = rd;
        check(c2 < c1 && (c1 - c2) >= 50 && (c1 - c2) <= 60, "count runs down");
        apb_write(A_KICK, 32'h1234_5678);
        apb_read(A_COUNT);             check(rd < c2, "wrong key ignored");
        apb_write(A_KICK, KEY);
        apb_read(A_COUNT);             check(rd <= 32'd1000 && rd >= 32'd995, "kick reloads");
        apb_write(A_CTRL, 32'h1);      // EN already 1: no reload
        apb_read(A_COUNT); c1 = rd;
        wait_clks(10);
        apb_read(A_COUNT);             check(rd < c1 - 32'd5, "CTRL write with EN = 1 does not reload");

        // ---- 7. First stage: TIMEOUT, irq only with IRQ_EN ----
        apb_write(A_LOAD, 32'd40);
        apb_write(A_KICK, KEY);
        wait_clks(48);
        apb_read(A_STATUS);            check(rd == 32'h1, "TIMEOUT after the count reaches 0");
        check(!irq, "no irq while IRQ_EN = 0");
        apb_write(A_CTRL, 32'h3);      // EN, IRQ_EN
        wait_clks(1);                  check(irq, "irq = TIMEOUT & IRQ_EN");
        apb_write(A_STATUS, 32'h1);    // Clear, then kick before the next zero
        apb_write(A_KICK, KEY);
        apb_read(A_STATUS);            check(rd == 32'h0 && !irq, "TIMEOUT W1C, irq low");

        // ---- 8. Second stage with RST_EN = 0: no reset ----
        apb_write(A_CTRL, 32'h1);      // EN only
        low_cycles = 0;
        for (k = 0; k < 150; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == 0, "no reset while RST_EN = 0");
        apb_read(A_STATUS);            check(rd == 32'h1, "TIMEOUT stays set");
        apb_read(A_CAUSE);             check(rd == 32'h0, "CAUSE unchanged without reset");

        // ---- 9. Second stage with RST_EN = 1: watchdog reset ----
        apb_write(A_LOCK, 32'h1);
        apb_write(A_CORE1, 32'h1);
        apb_write(A_STATUS, 32'h1);
        apb_write(A_KICK, KEY);
        apb_write(A_CTRL, 32'h5);      // EN, RST_EN
        low_cycles = 0;
        for (k = 0; k < 200; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == RSTC, "wdt_rst_n low for RST_CYCLES cycles");
        wait_run;
        check_defaults("after watchdog reset");
        apb_read(A_CAUSE);             check(rd == 32'h2, "RESET_CAUSE = WDT after watchdog reset");

        // ---- 10. Pin reset in the middle: CAUSE back to PIN, no new reset pulse ----
        apb_write(A_LOAD, 32'd20);
        apb_write(A_CTRL, 32'h5);
        wait_clks(10);
        pin_rst_n = 1'b0; wait_clks(3); pin_rst_n = 1'b1;
        low_cycles = 0;
        for (k = 0; k < 100; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == 0, "pin reset clears the watchdog, no reset pulse");
        check_defaults("after second pin reset");
        apb_read(A_CAUSE);             check(rd == 32'h1, "RESET_CAUSE = PIN after pin reset");

        // ---- 11. LOAD = 0: two stages back to back, still one clean pulse ----
        apb_write(A_LOAD, 32'd0);
        apb_write(A_CTRL, 32'h5);
        low_cycles = 0;
        for (k = 0; k < 60; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == RSTC, "LOAD = 0: one pulse of RST_CYCLES");
        wait_run;
        apb_read(A_CAUSE);             check(rd == 32'h2, "RESET_CAUSE = WDT, LOAD = 0");

        // ---- 12. LOAD = 0, RST_EN = 0: each stage lasts 1 cycle ----
        // EN 0 -> 1 loads COUNT = 0, the next edge is stage 1 (TIMEOUT), the one after it is
        // stage 2, with no reset while RST_EN = 0. COUNT keeps reloading 0.
        apb_write(A_LOAD, 32'd0);
        apb_write(A_CTRL, 32'h3);      // EN, IRQ_EN. Returns right after the access edge
        check(!dut.timeout_q && dut.cnt_q == 32'd0, "LOAD = 0: COUNT = 0 at the EN edge");
        wait_clks(1);                  // The next edge is stage 1
        check(dut.timeout_q, "LOAD = 0: TIMEOUT one cycle after EN");
        check(irq, "LOAD = 0: irq with IRQ_EN");
        low_cycles = 0;
        for (k = 0; k < 20; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == 0, "LOAD = 0, RST_EN = 0: no reset");
        apb_read(A_COUNT);             check(rd == 32'd0, "LOAD = 0: COUNT stays 0");
        apb_write(A_CTRL, 32'h0);
        apb_write(A_STATUS, 32'h1);
        apb_read(A_STATUS);            check(rd == 32'h0, "TIMEOUT cleared with EN = 0");
        // Enable RST_EN while EN = 1 and TIMEOUT = 1 (LOAD still 0): stage 2 at the next edge
        apb_write(A_CTRL, 32'h3);
        wait_clks(1);
        check(dut.timeout_q && wdt_rst_n, "LOAD = 0: stage 1 sets TIMEOUT again");
        apb_write(A_CTRL, 32'h7);      // EN stays 1 (no reload), only RST_EN turns on
        wait_clks(1);
        check(dut.fire_q && wdt_rst_n, "LOAD = 0: stage 2 one cycle after RST_EN");
        wait_clks(1);
        check(!wdt_rst_n, "LOAD = 0: wdt_rst_n low one cycle after stage 2");
        wait_run;
        apb_write(A_CAUSE, 32'h2);

        // ---- 13. Kick in the cycle COUNT reaches 0: the kick wins, TIMEOUT is not cleared ----
        apb_write(A_LOAD, 32'd30);
        apb_write(A_CTRL, 32'h1);      // EN only
        apb_write_at_zero(A_KICK, KEY);
        apb_read(A_STATUS);            check(rd == 32'h0, "kick at zero: no stage 1");
        apb_read(A_COUNT);             check(rd >= 32'd20 && rd <= 32'd30, "kick at zero reloads");
        wait_clks(40);                 // Let stage 1 happen, TIMEOUT = 1
        apb_read(A_STATUS);            check(rd == 32'h1, "stage 1 after the kick");
        apb_write(A_CTRL, 32'h5);      // EN, RST_EN: the next zero would be a reset
        apb_write_at_zero(A_KICK, KEY);
        low_cycles = 0;
        for (k = 0; k < 10; k = k + 1) begin
            @(negedge PCLK); if (!wdt_rst_n) low_cycles = low_cycles + 1;
        end
        check(low_cycles == 0, "kick at zero: no stage 2 reset");
        apb_read(A_STATUS);            check(rd == 32'h1, "kick does not clear TIMEOUT");
        apb_write(A_CTRL, 32'h0);
        apb_write(A_STATUS, 32'h1);

        // ---- 14. TIMEOUT set in the cycle of a write-1-to-clear: the set wins ----
        apb_write(A_LOAD, 32'd30);
        apb_write(A_CTRL, 32'h1);
        apb_write_at_zero(A_STATUS, 32'h1);
        apb_read(A_STATUS);            check(rd == 32'h1, "set wins over W1C in the same cycle");
        apb_write(A_STATUS, 32'h1);
        apb_read(A_STATUS);            check(rd == 32'h0, "W1C in another cycle clears");
        apb_write(A_CTRL, 32'h0);

        // ---- 15. A new WDT_LOAD only applies at the next reload ----
        apb_write(A_LOAD, 32'd1000);
        apb_write(A_CTRL, 32'h1);
        wait_clks(20);
        apb_read(A_COUNT); c2 = rd;
        apb_write(A_LOAD, 32'd50);
        apb_read(A_COUNT);
        check(rd > 32'd900 && rd < c2, "new LOAD does not reload COUNT");
        apb_write(A_KICK, KEY);
        apb_read(A_COUNT);             check(rd <= 32'd50, "next reload uses the new LOAD");
        apb_write(A_LOAD, 32'd20);
        apb_read(A_COUNT); c1 = rd;
        wait_clks(60);                 // Reload at zero, also with the new value
        apb_read(A_COUNT);             check(rd <= 32'd20, "reload at zero uses the new LOAD");
        check(c1 <= 32'd50, "count kept running between the LOAD writes");
        apb_write(A_CTRL, 32'h0);

        // ---- Result ----
        if (errors == 0)
            $display({"PASS: sysctrl_apb - registers, PSLVERR, BOOT_LOCK, two-stage watchdog, ",
                      "reset pulse, RESET_CAUSE, 4 edge cases correct"});
        else
            $display("FAIL: sysctrl_apb - %0d errors", errors);
        $finish;
    end

    initial begin
        #2_000_000;
        $display("FAIL: sysctrl_apb - timeout");
        $finish;
    end
endmodule
