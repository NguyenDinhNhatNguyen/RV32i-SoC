`timescale 1ns/1ps
// tb_timer_hart1 - self-checking test of timer_apb with N_HART = 2 (second core, V2-26).
// tb_timer_apb keeps testing the default N_HART = 1 (offset 0x14 -> PSLVERR).
//   - Reset values of MTIMECMP1_LO/HI (0xFFFFFFFF) and MSIP1 (0), all irq outputs low.
//   - MSIP and MSIP1 drive only their own irq_software output.
//   - mtimecmp1 drives only irq_timer1, from the shared mtime, and the 64-bit compare uses
//     both halves. Raising mtimecmp1 clears it.
//   - Offset 0x20 and misaligned accesses -> PSLVERR, 0x14 to 0x1C are mapped.
// Prints "PASS: ..." at the end if every check passes.
module tb_timer_hart1;
    reg         PCLK = 1'b0;
    reg         PRESETn = 1'b0;
    reg         PSEL = 1'b0;
    reg         PENABLE = 1'b0;
    reg         PWRITE = 1'b0;
    reg  [11:0] PADDR = 12'd0;
    reg  [31:0] PWDATA = 32'd0;
    wire [31:0] PRDATA;
    wire        PREADY;
    wire        PSLVERR;
    wire        irq_timer, irq_software, irq_timer1, irq_software1;
    wire [63:0] mtime;

    timer_apb #(.N_HART(2)) dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA), .PRDATA(PRDATA),
        .PREADY(PREADY), .PSLVERR(PSLVERR),
        .irq_timer(irq_timer), .irq_software(irq_software), .mtime_o(mtime),
        .irq_timer1(irq_timer1), .irq_software1(irq_software1)
    );

    localparam HALF = 10;
    always #HALF PCLK = ~PCLK;

    localparam MTIME_LO = 12'h000, MTIME_HI = 12'h004,
               CMP_LO   = 12'h008, CMP_HI   = 12'h00C,
               MSIP     = 12'h010,
               CMP1_LO  = 12'h014, CMP1_HI  = 12'h018,
               MSIP1    = 12'h01C;

    integer    errors = 0;
    integer    cyc;
    reg [31:0] rd;
    reg        err_seen;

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
        end
    endtask

    initial begin
        #4000000;
        $display("FAIL: timeout");
        $finish;
    end

    initial begin
        // ---- 1. Reset ----
        wait_clks(3);
        PRESETn = 1;
        wait_clks(2);
        check(!irq_timer1 && !irq_software1 && !irq_timer && !irq_software, "reset: irq low");
        apb_read(CMP1_LO); check(!err_seen && rd == 32'hFFFF_FFFF, "reset: mtimecmp1_lo");
        apb_read(CMP1_HI); check(!err_seen && rd == 32'hFFFF_FFFF, "reset: mtimecmp1_hi");
        apb_read(MSIP1);   check(!err_seen && rd == 32'd0,         "reset: msip1 = 0");

        // ---- 2. MSIP and MSIP1 are independent ----
        apb_write(MSIP1, 32'd1);
        check(!err_seen && irq_software1 && !irq_software, "msip1 drives irq_software1 only");
        apb_read(MSIP1);   check(rd == 32'd1, "msip1 readback");
        apb_read(MSIP);    check(rd == 32'd0, "msip unchanged by msip1");
        apb_write(MSIP, 32'd1);
        check(irq_software && irq_software1, "both msip set");
        apb_write(MSIP1, 32'hFFFF_FFFE);
        check(!irq_software1 && irq_software, "msip1 cleared, msip kept");
        apb_write(MSIP, 32'd0);

        // ---- 3. mtimecmp1 drives irq_timer1 only, from the shared mtime ----
        apb_write(MTIME_HI, 32'd0);
        apb_write(MTIME_LO, 32'd0);
        apb_write(CMP1_LO, 32'd100);
        apb_write(CMP1_HI, 32'd0);
        check(!irq_timer1, "irq_timer1 low before mtime reaches cmp1");
        cyc = 0;
        while (!irq_timer1 && cyc < 2000) begin @(posedge PCLK); cyc = cyc + 1; end
        check(irq_timer1 && !irq_timer, "irq_timer1 rises, irq_timer stays low");
        check(mtime >= 64'd100 && mtime < 64'd130, "irq_timer1 rises at mtime ~ cmp1");
        apb_read(CMP_LO);  check(rd == 32'hFFFF_FFFF, "mtimecmp unchanged by mtimecmp1");

        // ---- 4. Clear by raising mtimecmp1, 64-bit compare on the high word ----
        apb_write(CMP1_HI, 32'd1);              // cmp1 = {1, 100}
        wait_clks(3);
        check(!irq_timer1, "irq_timer1 clears when cmp1_hi rises");
        apb_write(MTIME_LO, 32'hFFFF_FF00);     // mtime = {0, FFFFFF00}
        wait_clks(20);
        check(!irq_timer1, "high word smaller: no irq_timer1");
        cyc = 0;
        while (!irq_timer1 && cyc < 2000) begin @(posedge PCLK); cyc = cyc + 1; end
        check(irq_timer1, "irq_timer1 after the high word reaches 1");
        apb_write(CMP1_HI, 32'hFFFF_FFFF);
        apb_write(CMP1_LO, 32'hFFFF_FFFF);
        wait_clks(3);
        check(!irq_timer1, "irq_timer1 cleared again");

        // ---- 5. hart 0 compare still works next to hart 1 ----
        apb_write(MTIME_HI, 32'd0);
        apb_write(MTIME_LO, 32'd0);
        apb_write(CMP_LO, 32'd50);
        apb_write(CMP_HI, 32'd0);
        cyc = 0;
        while (!irq_timer && cyc < 2000) begin @(posedge PCLK); cyc = cyc + 1; end
        check(irq_timer && !irq_timer1, "irq_timer rises, irq_timer1 stays low");
        apb_write(CMP_HI, 32'hFFFF_FFFF);

        // ---- 6. Bad accesses ----
        apb_write(12'h020, 32'hDEAD_BEEF);
        check(err_seen, "write offset 0x20 -> PSLVERR");
        apb_read(12'h020);
        check(err_seen && rd == 32'd0, "read offset 0x20 -> PSLVERR, rdata 0");
        apb_write(12'h016, 32'h1234_5678);
        check(err_seen, "misaligned write -> PSLVERR");
        apb_read(CMP1_LO);
        check(!err_seen && rd == 32'hFFFF_FFFF, "mtimecmp1_lo unchanged after bad access");

        if (errors == 0)
            $display({"PASS: timer_apb N_HART=2 - mtimecmp1, msip1, irq_timer1, irq_software1, ",
                      "PSLVERR correct"});
        else
            $display("FAIL: timer_apb N_HART=2 - %0d errors", errors);
        $finish;
    end
endmodule
