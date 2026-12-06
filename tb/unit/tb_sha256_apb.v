`timescale 1ns/1ps
`default_nettype none
// tb_sha256_apb.v - Unit testbench for sha256_apb across SHA_ROUND_CYCLES = 1 and 2
// (NIST FIPS 180-4 vectors, IRQ, PMU enable, PSLVERR).

module tb_sha256_apb;

    reg         clk      = 1'b0;
    reg         rst_n    = 1'b0;
    reg         pmu_en   = 1'b1;
    reg         sel_rc2  = 1'b0;
    reg         psel     = 1'b0;
    reg         penable  = 1'b0;
    reg         pwrite   = 1'b0;
    reg  [11:0] paddr    = 12'h0;
    reg  [31:0] pwdata   = 32'h0;

    wire [31:0] prdata1, prdata2;
    wire        pready1, pready2;
    wire        pslverr1, pslverr2;
    wire        busy1, busy2;
    wire        irq1, irq2;

    wire [31:0] prdata  = sel_rc2 ? prdata2  : prdata1;
    wire        pready  = sel_rc2 ? pready2  : pready1;
    wire        pslverr = sel_rc2 ? pslverr2 : pslverr1;
    wire        busy_o  = sel_rc2 ? busy2    : busy1;
    wire        irq     = sel_rc2 ? irq2     : irq1;

    always #5 clk = ~clk;
    initial begin #1000000; $display("FAIL: tb_sha256_apb timeout"); $finish; end

    sha256_apb #(.SHA_ROUND_CYCLES(1)) dut1 (
        .PCLK     (clk),
        .PRESETn  (rst_n),
        .pmu_en_i (pmu_en),
        .PSEL     (psel & ~sel_rc2),
        .PENABLE  (penable),
        .PWRITE   (pwrite),
        .PADDR    (paddr),
        .PWDATA   (pwdata),
        .PRDATA   (prdata1),
        .PREADY   (pready1),
        .PSLVERR  (pslverr1),
        .busy_o   (busy1),
        .irq      (irq1)
    );

    sha256_apb #(.SHA_ROUND_CYCLES(2)) dut2 (
        .PCLK     (clk),
        .PRESETn  (rst_n),
        .pmu_en_i (pmu_en),
        .PSEL     (psel & sel_rc2),
        .PENABLE  (penable),
        .PWRITE   (pwrite),
        .PADDR    (paddr),
        .PWDATA   (pwdata),
        .PRDATA   (prdata2),
        .PREADY   (pready2),
        .PSLVERR  (pslverr2),
        .busy_o   (busy2),
        .irq      (irq2)
    );

    integer errors = 0;

    task fail(input [8*80-1:0] msg);
        begin
            errors = errors + 1;
            $display("FAIL [rc=%0d]: %0s (t=%0t)", sel_rc2 ? 2 : 1, msg, $time);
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

    reg [31:0] iv [0:7];
    reg [31:0] h_prev [0:7];
    reg [31:0] h_out  [0:7];
    reg [31:0] rd;
    reg        err;
    integer    i, cyc, rep;

    task load_iv;
        begin
            apb_write(12'h000, 32'h1, err);
            if (err) fail("CTRL INIT write failed");
        end
    endtask

    task run_block_and_accum(input [31:0] ctrl_val, output integer busy_cycs);
        begin
            for (i = 0; i < 8; i = i + 1) begin
                apb_read(12'h020, h_prev[i], err);
                if (err) fail("DIGEST save read failed");
            end
            apb_write(12'h000, ctrl_val, err);
            if (err) fail("CTRL START write failed");
            busy_cycs = 0;
            @(posedge clk);
            while (busy_o) begin
                busy_cycs = busy_cycs + 1;
                @(posedge clk);
            end
            for (i = 0; i < 8; i = i + 1) begin
                apb_read(12'h020, rd, err);
                if (err) fail("DIGEST out read failed");
                h_out[i] = h_prev[i] + rd;
            end
            for (i = 0; i < 8; i = i + 1) begin
                apb_write(12'h018, h_out[i], err);
                if (err) fail("STATE write failed");
            end
        end
    endtask

    task run_suite(input integer exp_cyc);
        begin
            rst_n <= 1'b0; pmu_en <= 1'b1;
            repeat (3) @(posedge clk);
            rst_n <= 1'b1;
            repeat (2) @(posedge clk);

            // 1. Load IV & verify two consecutive 8-word DIGEST reads circularly restore state
            load_iv();
            for (rep = 0; rep < 2; rep = rep + 1) begin
                for (i = 0; i < 8; i = i + 1) begin
                    apb_read(12'h020, rd, err);
                    if (err || rd !== iv[i]) fail("IV circular DIGEST read mismatch");
                end
            end

            // 2. NIST empty string "" (1 block, IRQ_EN=1, verify exact 64 or 128 cycle run)
            apb_write(12'h010, 32'h80000000, err);
            for (i = 1; i < 16; i = i + 1) apb_write(12'h010, 32'h0, err);
            run_block_and_accum(32'h6, cyc); // IRQ_EN | START
            if (cyc !== exp_cyc) fail("unexpected busy cycle count for 1 block");
            if (!irq) fail("IRQ not asserted after DONE with IRQ_EN=1");
            apb_write(12'h004, 32'h2, err); // W1C DONE
            @(posedge clk); @(posedge clk);
            if (irq) fail("IRQ did not clear after STATUS W1C");
            if (h_out[7] !== 32'he3b0c442 || h_out[6] !== 32'h98fc1c14 ||
                h_out[5] !== 32'h9afbf4c8 || h_out[4] !== 32'h996fb924 ||
                h_out[3] !== 32'h27ae41e4 || h_out[2] !== 32'h649b934c ||
                h_out[1] !== 32'ha495991b || h_out[0] !== 32'h7852b855)
                fail("NIST empty string digest mismatch");

            // 3. NIST "abc" via DIN_LE + mid-run PMU disable/resume verification
            load_iv();
            for (i = 0; i < 8; i = i + 1) apb_read(12'h020, h_prev[i], err);
            apb_write(12'h014, 32'h80636261, err);
            for (i = 1; i < 15; i = i + 1) apb_write(12'h010, 32'h0, err);
            apb_write(12'h010, 32'h00000018, err);
            apb_write(12'h000, 32'h6, err);
            repeat (21) @(posedge clk);
            pmu_en <= 1'b0;
            repeat (5) @(posedge clk);
            if (busy_o || irq) fail("busy_o/irq must be 0 when pmu_en=0");
            apb_read(12'h004, rd, err);
            if (!err || rd !== 32'h0) fail("APB read while pmu_en=0 must PSLVERR and return 0");
            pmu_en <= 1'b1;
            while (!irq) @(posedge clk);
            for (i = 0; i < 8; i = i + 1) begin
                apb_read(12'h020, rd, err);
                h_out[i] = h_prev[i] + rd;
            end
            apb_write(12'h000, 32'h0, err);
            apb_write(12'h004, 32'h2, err);
            if (h_out[7] !== 32'hba7816bf || h_out[6] !== 32'h8f01cfea ||
                h_out[5] !== 32'h414140de || h_out[4] !== 32'h5dae2223 ||
                h_out[3] !== 32'hb00361a3 || h_out[2] !== 32'h96177a9c ||
                h_out[1] !== 32'hb410ff61 || h_out[0] !== 32'hf20015ad)
                fail("NIST abc digest mismatch after PMU freeze/resume");

            // 4. NIST 2-block 56-byte "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
            load_iv();
            apb_write(12'h010, 32'h61626364, err); apb_write(12'h010, 32'h62636465, err);
            apb_write(12'h010, 32'h63646566, err); apb_write(12'h010, 32'h64656667, err);
            apb_write(12'h010, 32'h65666768, err); apb_write(12'h010, 32'h66676869, err);
            apb_write(12'h010, 32'h6768696a, err); apb_write(12'h010, 32'h68696a6b, err);
            apb_write(12'h010, 32'h696a6b6c, err); apb_write(12'h010, 32'h6a6b6c6d, err);
            apb_write(12'h010, 32'h6b6c6d6e, err); apb_write(12'h010, 32'h6c6d6e6f, err);
            apb_write(12'h010, 32'h6d6e6f70, err); apb_write(12'h010, 32'h6e6f7071, err);
            apb_write(12'h010, 32'h80000000, err); apb_write(12'h010, 32'h00000000, err);
            run_block_and_accum(32'h2, cyc);
            if (cyc !== exp_cyc) fail("block 1 cycle count mismatch");
            for (i = 0; i < 15; i = i + 1) apb_write(12'h010, 32'h0, err);
            apb_write(12'h010, 32'h000001c0, err);
            run_block_and_accum(32'h2, cyc);
            if (cyc !== exp_cyc) fail("block 2 cycle count mismatch");
            if (h_out[7] !== 32'h248d6a61 || h_out[6] !== 32'hd20638b8 ||
                h_out[5] !== 32'he5c02693 || h_out[4] !== 32'h0c3e6039 ||
                h_out[3] !== 32'ha33ce459 || h_out[2] !== 32'h64ff2167 ||
                h_out[1] !== 32'hf6ecedd4 || h_out[0] !== 32'h19db06c1)
                fail("NIST 2-block 56B digest mismatch");

            // 5. PSLVERR checks
            apb_write(12'h020, 32'hdeadbeef, err);
            if (!err) fail("write to RO DIGEST must PSLVERR");
            apb_read(12'h024, rd, err);
            if (!err) fail("read from unmapped 0x024 must PSLVERR");
            apb_read(12'h002, rd, err);
            if (!err) fail("unaligned read must PSLVERR");
        end
    endtask

    initial begin
        iv[0] = 32'h5be0cd19; iv[1] = 32'h1f83d9ab;
        iv[2] = 32'h9b05688c; iv[3] = 32'h510e527f;
        iv[4] = 32'ha54ff53a; iv[5] = 32'h3c6ef372;
        iv[6] = 32'hbb67ae85; iv[7] = 32'h6a09e667;

        sel_rc2 = 1'b0;
        run_suite(64);

        sel_rc2 = 1'b1;
        run_suite(128);

        if (errors == 0)
            $display("PASS: tb_sha256_apb (SHA_ROUND_CYCLES=1 [64 cyc] & 2 [128 cyc], NIST empty/abc/56B, IRQ, PMU, PSLVERR)");
        else
            $display("FAIL: tb_sha256_apb: %0d errors", errors);
        $finish;
    end

endmodule

`default_nettype wire
