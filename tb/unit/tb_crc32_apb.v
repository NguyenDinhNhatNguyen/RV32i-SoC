`timescale 1ns/1ps
// Self-checking testbench for crc32_apb (V2-22). Prints "PASS: ..." if every check passes.
module tb_crc32_apb;
    reg         PCLK = 1'b0;
    reg         PRESETn = 1'b0;
    reg         PSEL = 1'b0, PENABLE = 1'b0, PWRITE = 1'b0;
    reg  [11:0] PADDR = 12'd0;
    reg  [31:0] PWDATA = 32'd0;
    wire [31:0] PRDATA;
    wire        PREADY, PSLVERR;

    crc32_apb dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA), .PRDATA(PRDATA),
        .PREADY(PREADY), .PSLVERR(PSLVERR)
    );

    localparam HALF = 10;
    always #HALF PCLK = ~PCLK;

    localparam A_CTRL = 12'h000, A_DATA_W = 12'h004, A_DATA_B = 12'h008, A_RESULT = 12'h00C;

    integer errors = 0;
    reg [31:0] rd;
    reg        err_seen;

    task check;
        input            cond;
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

    // Reference model: the bit-serial form of the reflected CRC-32 (zlib)
    reg [31:0] model;
    task model_byte;
        input [7:0] b;
        integer i;
        reg     fb;
        begin
            for (i = 0; i < 8; i = i + 1) begin
                fb = model[0] ^ b[i];
                model = model >> 1;
                if (fb) model = model ^ 32'hEDB88320;
            end
        end
    endtask

    integer    t, k, len, seed;
    reg [31:0] w;

    initial begin
        #2000000;
        $display("FAIL: timeout");
        $finish;
    end

    initial begin
        seed = 32'h1234;
        repeat (3) @(posedge PCLK);
        PRESETn = 1;
        apb_read(A_RESULT); check(rd == 32'd0 && !err_seen, "reset: RESULT = 0");

        // Standard check value: CRC-32 of "123456789" is 0xCBF43926
        apb_write(A_DATA_W, 32'h34333231);
        apb_write(A_DATA_W, 32'h38373635);
        apb_write(A_DATA_B, 32'hABCDEF39);      // Only byte [7:0] counts
        apb_read(A_RESULT); check(rd == 32'hCBF43926, "123456789 = 0xCBF43926");
        apb_read(A_RESULT); check(rd == 32'hCBF43926, "reading RESULT keeps the state");

        apb_write(A_CTRL, 32'h0);
        apb_read(A_RESULT); check(rd == 32'hCBF43926, "CTRL bit0 = 0 keeps the state");
        apb_write(A_CTRL, 32'h1);
        apb_read(A_RESULT); check(rd == 32'd0, "CTRL bit0 = 1 restarts");

        // Write only registers read 0, RESULT is read only, other offsets are errors
        apb_read(A_CTRL);   check(rd == 32'd0 && !err_seen, "CTRL reads 0");
        apb_read(A_DATA_W); check(rd == 32'd0 && !err_seen, "DATA_W reads 0");
        apb_write(A_DATA_B, 32'h61);
        apb_write(A_RESULT, 32'h0); check(err_seen, "write RESULT -> PSLVERR");
        apb_write(12'h010, 32'h1);  check(err_seen, "write offset 0x10 -> PSLVERR");
        apb_read(12'h010);          check(err_seen && rd == 32'd0, "read offset 0x10");
        apb_write(12'h006, 32'h1);  check(err_seen, "misaligned write -> PSLVERR");
        apb_read(A_RESULT); check(rd == 32'hE8B7BE43, "bad accesses keep CRC of 'a'");

        // Random blocks that mix word and byte writes
        for (t = 0; t < 200; t = t + 1) begin
            apb_write(A_CTRL, 32'h1);
            model = 32'hFFFFFFFF;
            len = 1 + ($unsigned($random(seed)) % 12);
            for (k = 0; k < len; k = k + 1) begin
                w = $random(seed);
                if ($random(seed) & 1) begin
                    apb_write(A_DATA_W, w);
                    model_byte(w[7:0]);   model_byte(w[15:8]);
                    model_byte(w[23:16]); model_byte(w[31:24]);
                end else begin
                    apb_write(A_DATA_B, w);
                    model_byte(w[7:0]);
                end
            end
            apb_read(A_RESULT); check(rd == ~model, "random block matches the model");
        end

        PRESETn = 0; repeat (2) @(posedge PCLK); PRESETn = 1;
        apb_read(A_RESULT); check(rd == 32'd0, "async reset restarts");

        if (errors == 0)
            $display("PASS: crc32_apb - check value, 200 random blocks, PSLVERR");
        else
            $display("FAIL: crc32_apb - %0d errors", errors);
        $finish;
    end
endmodule
