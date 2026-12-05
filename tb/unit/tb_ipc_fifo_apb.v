`timescale 1ns/1ps
`default_nettype none
// Self-checking unit testbench for ipc_fifo_apb.
module tb_ipc_fifo_apb;
    reg         PCLK    = 1'b0;
    reg         PRESETn = 1'b0;
    reg         PSEL    = 1'b0, PENABLE = 1'b0, PWRITE = 1'b0;
    reg  [11:0] PADDR   = 12'h0;
    reg  [31:0] PWDATA  = 32'h0;
    wire [31:0] PRDATA;
    wire        PREADY, PSLVERR, active_o, irq;

    ipc_fifo_apb dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .pmu_en_i(1'b1), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA),
        .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR), .active_o(active_o), .irq(irq)
    );

    localparam HALF = 5;
    always #HALF PCLK = ~PCLK;

    localparam [11:0] A_DATA   = 12'h000,
                      A_STATUS = 12'h004,
                      A_CTRL   = 12'h008,
                      A_PEEK   = 12'h00C;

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

    initial begin
        repeat (3) @(posedge PCLK);
        PRESETn = 1'b1;

        // 1. Reset defaults & disabled behavior
        apb_read(A_STATUS); check(rd == 32'h08 && !err_seen, "reset STATUS: EMPTY=1, LEVEL=0");
        apb_read(A_CTRL);   check(rd == 32'h00 && !err_seen, "reset CTRL = 0");
        apb_write(A_DATA, 32'hDEAD_BEEF);
        apb_read(A_STATUS); check(rd == 32'h08, "push ignored while EN=0");
        apb_read(A_DATA);   check(rd == 32'h0 && !err_seen, "read while EN=0 returns 0 without UDF");
        apb_read(A_STATUS); check(rd == 32'h08, "no UDF while EN=0");

        // 2. Enable, push 4 words, PEEK, FULL, OVF
        apb_write(A_CTRL, 32'h19); // EN=1, WM=3 (threshold 4), IE_WM=0, IE_NE=0
        apb_write(A_DATA, 32'h1111_0001);
        apb_write(A_DATA, 32'h2222_0002);
        apb_write(A_DATA, 32'h3333_0003);
        apb_read(A_STATUS); check(rd == 32'h03, "level = 3");
        apb_write(A_DATA, 32'h4444_0004);
        apb_read(A_STATUS); check(rd == 32'h14, "FULL=1, level = 4");
        check(!irq, "irq low while IE bits = 0");

        // Overflow on 5th push preserves queued words
        apb_write(A_DATA, 32'h9999_9999);
        apb_read(A_STATUS); check(rd == 32'h34, "OVF=1, FULL=1, level=4");
        apb_write(A_STATUS, 32'h20); // W1C OVF
        apb_read(A_STATUS); check(rd == 32'h14, "OVF cleared");

        // PEEK reads head without popping
        apb_read(A_PEEK);   check(rd == 32'h1111_0001 && !err_seen, "PEEK returns head");
        apb_read(A_STATUS); check(rd == 32'h14, "PEEK keeps level=4");

        // 3. Watermark & not-empty interrupts
        apb_write(A_CTRL, 32'h1D); // EN=1, IE_WM=1, WM=3 (threshold 4)
        @(posedge PCLK); #1;
        check(irq === 1'b1, "irq high at WM threshold 4");

        // Pop all 4 words in FIFO order
        apb_read(A_DATA); check(rd == 32'h1111_0001, "pop 0");
        @(posedge PCLK); #1;
        check(irq === 1'b0, "irq drops once level < 4");
        apb_read(A_DATA); check(rd == 32'h2222_0002, "pop 1");
        apb_read(A_DATA); check(rd == 32'h3333_0003, "pop 2");
        apb_read(A_DATA); check(rd == 32'h4444_0004, "pop 3");
        apb_read(A_STATUS); check(rd == 32'h08, "EMPTY=1, level=0");

        // Underflow on empty pop + W1C
        apb_read(A_DATA);   check(rd == 32'h0, "empty pop returns 0");
        apb_read(A_STATUS); check(rd == 32'h48, "UDF=1, EMPTY=1");
        apb_write(A_STATUS, 32'h40);
        apb_read(A_STATUS); check(rd == 32'h08, "UDF cleared");

        // 4. IE_NE interrupt & CTRL bit[8] flush
        apb_write(A_CTRL, 32'h03); // EN=1, IE_NE=1
        apb_write(A_DATA, 32'hA5A5_5A5A);
        apb_write(A_DATA, 32'h5A5A_A5A5);
        @(posedge PCLK); #1;
        check(irq === 1'b1, "IE_NE raises irq when non-empty");
        apb_write(A_CTRL, 32'h103); // Flush (bit 8) while keeping EN=1, IE_NE=1
        apb_read(A_STATUS); check(rd == 32'h08, "flush resets pointers to EMPTY");
        @(posedge PCLK); #1;
        check(irq === 1'b0, "flush drops irq");

        // 5. PSLVERR on write to PEEK, unmapped offset, misaligned address
        apb_write(A_PEEK, 32'h1); check(err_seen, "write PEEK -> PSLVERR");
        apb_read(12'h010);        check(err_seen && rd == 32'h0, "read 0x10 -> PSLVERR");
        apb_write(12'h010, 32'h1);check(err_seen, "write 0x10 -> PSLVERR");
        apb_read(12'h002);        check(err_seen && rd == 32'h0, "misaligned read -> PSLVERR");

        if (errors == 0)
            $display("PASS: ipc_fifo_apb - 4x32 FIFO, PEEK, OVF/UDF W1C, watermark/NE irq, flush, PSLVERR correct");
        else
            $display("FAIL: ipc_fifo_apb - %0d errors", errors);
        $finish;
    end

    initial begin
        #500_000;
        $display("FAIL: ipc_fifo_apb - timeout");
        $finish;
    end
endmodule

`default_nettype wire
