`timescale 1ns/1ps
`default_nettype none
// Self-checking unit testbench for ptimer_apb.
module tb_ptimer_apb;
    reg         PCLK    = 1'b0;
    reg         PRESETn = 1'b0;
    reg         PSEL    = 1'b0, PENABLE = 1'b0, PWRITE = 1'b0;
    reg  [11:0] PADDR   = 12'h0;
    reg  [31:0] PWDATA  = 32'h0;
    wire [31:0] PRDATA;
    wire        PREADY, PSLVERR, irq;

    ptimer_apb dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA),
        .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR), .irq(irq)
    );

    localparam HALF = 5;
    always #HALF PCLK = ~PCLK;

    localparam [11:0] A_CTRL     = 12'h000,
                      A_LOAD     = 12'h004,
                      A_PRESCALE = 12'h008,
                      A_COUNT    = 12'h00C,
                      A_STATUS   = 12'h010;

    integer    errors = 0;
    reg [31:0] rd;
    reg        err_seen;

    task check(input cond, input [8*56-1:0] msg);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL: %0s (t=%0t)", msg, $time);
            end
        end
    endtask

    task apb_write(input [11:0] a, input [31:0] d);
        begin
            @(negedge PCLK); PSEL = 1'b1; PWRITE = 1'b1; PADDR = a; PWDATA = d; PENABLE = 1'b0;
            @(negedge PCLK); PENABLE = 1'b1;
            #(HALF-1) err_seen = PSLVERR;
            @(negedge PCLK); PSEL = 1'b0; PENABLE = 1'b0; PWRITE = 1'b0;
        end
    endtask

    task apb_read(input [11:0] a);
        begin
            @(negedge PCLK); PSEL = 1'b1; PWRITE = 1'b0; PADDR = a; PENABLE = 1'b0;
            @(negedge PCLK); PENABLE = 1'b1;
            #(HALF-1) begin rd = PRDATA; err_seen = PSLVERR; end
            @(negedge PCLK); PSEL = 1'b0; PENABLE = 1'b0;
        end
    endtask

    integer wraps, k;

    initial begin
        repeat (3) @(posedge PCLK);
        PRESETn = 1'b1;

        // 1. Reset values & idle freeze
        apb_read(A_CTRL);     check(rd == 32'h0 && !err_seen, "reset CTRL = 0");
        apb_read(A_LOAD);     check(rd == 32'hFFFF && !err_seen, "reset LOAD = 0xFFFF");
        apb_read(A_PRESCALE); check(rd == 32'h0 && !err_seen, "reset PRESCALE = 0");
        apb_read(A_COUNT);    check(rd == 32'hFFFF && !err_seen, "reset COUNT = 0xFFFF");
        apb_read(A_STATUS);   check(rd == 32'h0 && !err_seen, "reset STATUS = 0");
        repeat (10) @(posedge PCLK);
        apb_read(A_COUNT);    check(rd == 32'hFFFF, "COUNT frozen while EN=0");

        // 2. Periodic mode with prescaler: LOAD=3 (4 ticks), PRESCALE=2 (div by 3) -> period = 12 clks
        apb_write(A_LOAD, 32'd3);
        apb_write(A_PRESCALE, 32'd2);
        apb_write(A_CTRL, 32'h05); // EN=1, ONESHOT=0, IE=1
        wraps = 0;
        for (k = 0; k < 30; k = k + 1) begin
            @(posedge PCLK); #1;
            if (irq && wraps == 0) begin
                wraps = 1;
                check(k >= 11 && k <= 14, "first periodic wrap at ~12 cycles");
            end
        end
        check(wraps == 1, "periodic wrap asserted irq");
        apb_read(A_STATUS); check(rd == 32'h1, "STATUS.WRAP = 1");
        // Counter keeps auto-reloading in periodic mode
        apb_write(A_STATUS, 32'h1); // W1C
        @(posedge PCLK); #1;
        check(!irq, "W1C clears irq");
        repeat (14) @(posedge PCLK);
        #1;
        check(irq === 1'b1, "second periodic wrap fires automatically");
        apb_write(A_CTRL, 32'h00);
        apb_write(A_STATUS, 32'h1);

        // 3. One-shot mode: LOAD=4, PRESCALE=0 -> wraps once, clears EN, keeps irq until W1C
        apb_write(A_LOAD, 32'd4);
        apb_write(A_PRESCALE, 32'd0);
        apb_write(A_CTRL, 32'h07); // EN=1, ONESHOT=1, IE=1
        repeat (10) @(posedge PCLK);
        #1;
        check(irq === 1'b1, "one-shot wrap raises irq even after EN clears");
        apb_read(A_CTRL);   check(rd == 32'h06, "ONESHOT auto-cleared EN=0");
        apb_write(A_STATUS, 32'h1);
        repeat (12) @(posedge PCLK);
        apb_read(A_STATUS); check(rd == 32'h0, "one-shot does not wrap a second time");

        // 4. Explicit RELOAD pulse (CTRL bit 8)
        apb_write(A_LOAD, 32'd200);
        apb_write(A_CTRL, 32'h01); // EN=1
        repeat (20) @(posedge PCLK);
        apb_read(A_COUNT);  check(rd < 32'd190, "counting down");
        apb_write(A_CTRL, 32'h101); // RELOAD + EN=1
        apb_read(A_COUNT);  check(rd >= 32'd198 && rd <= 32'd200, "CTRL[8] reloads COUNT");
        apb_write(A_CTRL, 32'h00);

        // 5. PSLVERR checks
        apb_write(A_COUNT, 32'h0);  check(err_seen, "write COUNT -> PSLVERR");
        apb_read(12'h014);          check(err_seen && rd == 32'h0, "read 0x14 -> PSLVERR");
        apb_write(12'h014, 32'h1);  check(err_seen, "write 0x14 -> PSLVERR");
        apb_read(12'h001);          check(err_seen && rd == 32'h0, "misaligned -> PSLVERR");

        if (errors == 0)
            $display("PASS: ptimer_apb - prescaler, periodic reload, one-shot, W1C irq, PSLVERR correct");
        else
            $display("FAIL: ptimer_apb - %0d errors", errors);
        $finish;
    end

    initial begin
        #500_000;
        $display("FAIL: ptimer_apb - timeout");
        $finish;
    end
endmodule

`default_nettype wire
