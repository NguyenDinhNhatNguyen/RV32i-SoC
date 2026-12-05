`timescale 1ns/1ps
`default_nettype none
// tb_pmu_apb.v - Unit testbench for pmu_apb (PERIPH_EN, STATUS, SLEEP_CNT W1C, PSLVERR).

module tb_pmu_apb;

    reg         clk        = 1'b0;
    reg         rst_n      = 1'b0;
    reg         psel       = 1'b0;
    reg         penable    = 1'b0;
    reg         pwrite     = 1'b0;
    reg  [11:0] paddr      = 12'h0;
    reg  [31:0] pwdata     = 32'h0;
    wire [31:0] prdata;
    wire        pready;
    wire        pslverr;
    wire        en_ipc_o;
    wire        en_sha_o;
    reg         ipc_active = 1'b0;
    reg         sha_busy   = 1'b0;
    reg         core_sleep = 1'b0;

    always #5 clk = ~clk;
    initial begin #200000; $display("FAIL: tb_pmu_apb timeout"); $finish; end

    pmu_apb dut (
        .PCLK         (clk),
        .PRESETn      (rst_n),
        .PSEL         (psel),
        .PENABLE      (penable),
        .PWRITE       (pwrite),
        .PADDR        (paddr),
        .PWDATA       (pwdata),
        .PRDATA       (prdata),
        .PREADY       (pready),
        .PSLVERR      (pslverr),
        .en_ipc_o     (en_ipc_o),
        .en_sha_o     (en_sha_o),
        .ipc_active_i (ipc_active),
        .sha_busy_i   (sha_busy),
        .core_sleep_i (core_sleep)
    );

    integer errors = 0;

    task fail(input [8*80-1:0] msg);
        begin
            errors = errors + 1;
            $display("FAIL: %0s (t=%0t)", msg, $time);
        end
    endtask

    task apb_write(input [11:0] a, input [31:0] d, output reg err);
        begin
            @(posedge clk);
            psel <= 1'b1; penable <= 1'b0; pwrite <= 1'b1; paddr <= a; pwdata <= d;
            @(posedge clk);
            penable <= 1'b1;
            @(posedge clk);
            while (!pready) @(posedge clk);
            err = pslverr;
            psel <= 1'b0; penable <= 1'b0; pwrite <= 1'b0;
            #1;
        end
    endtask

    task apb_read(input [11:0] a, output reg [31:0] d, output reg err);
        begin
            @(posedge clk);
            psel <= 1'b1; penable <= 1'b0; pwrite <= 1'b0; paddr <= a;
            @(posedge clk);
            penable <= 1'b1;
            @(posedge clk);
            while (!pready) @(posedge clk);
            d   = prdata;
            err = pslverr;
            psel <= 1'b0; penable <= 1'b0;
        end
    endtask

    reg [31:0] rd;
    reg        err;

    initial begin
        repeat (3) @(posedge clk);
        rst_n <= 1'b1;
        repeat (2) @(posedge clk);

        // 1. Reset values: both extra peripherals enabled (0x3), SLEEP_CNT = 0
        apb_read(12'h000, rd, err);
        if (err || rd !== 32'h3 || !en_ipc_o || !en_sha_o) fail("reset PERIPH_EN mismatch");
        apb_read(12'h008, rd, err);
        if (err || rd !== 32'h0) fail("reset SLEEP_CNT mismatch");

        // 2. Toggle enables and check STATUS reflection
        ipc_active <= 1'b1; sha_busy <= 1'b1;
        apb_write(12'h000, 32'h1, err);
        if (err || !en_ipc_o || en_sha_o) fail("PERIPH_EN=1 mismatch");
        apb_read(12'h004, rd, err);
        if (err || rd !== 32'h0301) fail("STATUS reflection mismatch");
        apb_write(12'h000, 32'h2, err);
        if (err || en_ipc_o || !en_sha_o) fail("PERIPH_EN=2 mismatch");
        apb_write(12'h000, 32'h3, err);
        ipc_active <= 1'b0; sha_busy <= 1'b0;

        // 3. SLEEP_CNT counts exact cycles where core_sleep=1, holds when 0, W1C clears
        @(posedge clk);
        core_sleep <= 1'b1;
        repeat (12) @(posedge clk);
        core_sleep <= 1'b0;
        repeat (5) @(posedge clk);
        apb_read(12'h008, rd, err);
        if (err || rd !== 32'd12) fail("SLEEP_CNT did not count 12 sleep cycles");
        apb_write(12'h008, 32'h0, err); // writing bit0=0 does not clear
        apb_read(12'h008, rd, err);
        if (err || rd !== 32'd12) fail("SLEEP_CNT cleared on 0 write");
        apb_write(12'h008, 32'h1, err); // W1C
        apb_read(12'h008, rd, err);
        if (err || rd !== 32'd0) fail("SLEEP_CNT W1C failed");

        // 4. PSLVERR checks (RO STATUS write, unmapped offset, unaligned offset)
        apb_write(12'h004, 32'h0, err);
        if (!err) fail("write to RO STATUS must PSLVERR");
        apb_read(12'h00C, rd, err);
        if (!err) fail("read from unmapped 0x00C must PSLVERR");
        apb_read(12'h002, rd, err);
        if (!err) fail("unaligned read must PSLVERR");

        if (errors == 0)
            $display("PASS: tb_pmu_apb - PERIPH_EN, STATUS, SLEEP_CNT W1C, PSLVERR correct");
        else
            $display("FAIL: tb_pmu_apb: %0d errors", errors);
        $finish;
    end

endmodule

`default_nettype wire
