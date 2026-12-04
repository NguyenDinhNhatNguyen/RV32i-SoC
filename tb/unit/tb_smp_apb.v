`timescale 1ns/1ps
// tb_smp_apb - self-checking test of smp_apb (spinlocks and mailboxes, V2-28).
//   - Reset: STATUS, IRQ_EN and both irq outputs are 0.
//   - Each of the 8 locks: the first read takes it (reads 0), the next read reads 1, other
//     locks are not affected, a write of 0 releases it, a write of 1 takes it.
//   - Mailboxes: a write fills and sets FULL, a read returns the word and clears FULL, a write
//     to a full mailbox overwrites it. irq0 / irq1 follow FULL and IRQ_EN, each on its own.
//   - PSLVERR: write to STATUS, offsets 0x30 and above, misaligned accesses.
// Prints "PASS: ..." at the end if every check passes.
module tb_smp_apb;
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
    wire        irq0, irq1;

    smp_apb dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE),
        .PWRITE(PWRITE), .PADDR(PADDR), .PWDATA(PWDATA), .PRDATA(PRDATA),
        .PREADY(PREADY), .PSLVERR(PSLVERR), .irq0(irq0), .irq1(irq1)
    );

    localparam HALF = 10;
    always #HALF PCLK = ~PCLK;

    localparam [11:0] MBOX0 = 12'h020, MBOX1 = 12'h024, STATUS = 12'h028, IRQ_EN = 12'h02C;

    integer    errors = 0;
    integer    k;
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

    initial begin
        #4000000;
        $display("FAIL: timeout");
        $finish;
    end

    initial begin
        // ---- 1. Reset ----
        repeat (3) @(posedge PCLK);
        PRESETn = 1;
        repeat (2) @(posedge PCLK);
        check(!irq0 && !irq1, "reset: irq low");
        apb_read(STATUS);  check(!err_seen && rd == 32'd0, "reset: STATUS = 0");
        apb_read(IRQ_EN);  check(!err_seen && rd == 32'd0, "reset: IRQ_EN = 0");

        // ---- 2. Spinlocks: test-and-set on read, release on write 0 ----
        for (k = 0; k < 8; k = k + 1) begin
            apb_read(k * 4);
            check(!err_seen && rd == 32'd0, "free lock: first read takes it (0)");
            apb_read(k * 4);
            check(rd == 32'd1, "taken lock: next read returns 1");
        end
        apb_write(12'h008, 32'd0);              // Release lock 2 only
        for (k = 0; k < 8; k = k + 1) begin
            apb_read(k * 4);
            check(rd == ((k == 2) ? 32'd0 : 32'd1), "only the released lock is free again");
        end
        for (k = 0; k < 8; k = k + 1)
            apb_write(k * 4, 32'hFFFF_FFFE);    // bit0 = 0: release all
        apb_read(12'h014);  check(rd == 32'd0, "write of 0 releases");
        apb_write(12'h014, 32'd1);              // bit0 = 1 takes it without a test
        apb_read(12'h014);  check(rd == 32'd1, "write of 1 takes the lock");
        apb_write(12'h014, 32'd0);
        apb_read(12'h018);  check(rd == 32'd0, "lock 6 still free");
        apb_write(12'h018, 32'd0);

        // ---- 3. Mailbox 0: core 0 -> core 1 ----
        apb_write(MBOX0, 32'hCAFE_0001);
        check(!err_seen && !irq0, "mailbox 0 full, no irq while IRQ_EN = 0");
        apb_read(STATUS);  check(rd == 32'h1, "STATUS FULL0");
        apb_write(IRQ_EN, 32'h1);
        @(negedge PCLK);   check(irq0 && !irq1, "irq0 = FULL0 & IRQ_EN0, irq1 low");
        apb_write(MBOX0, 32'hCAFE_0002);        // Overwrite while full
        apb_read(MBOX0);   check(rd == 32'hCAFE_0002, "mailbox 0 read returns the last word");
        check(!irq0, "read of mailbox 0 clears FULL0 and irq0");
        apb_read(STATUS);  check(rd == 32'h0, "STATUS empty after the read");

        // ---- 4. Mailbox 1: core 1 -> core 0 ----
        apb_write(IRQ_EN, 32'h2);
        apb_write(MBOX1, 32'h1234_5678);
        @(negedge PCLK);   check(irq1 && !irq0, "irq1 = FULL1 & IRQ_EN1, irq0 low");
        apb_read(STATUS);  check(rd == 32'h2, "STATUS FULL1");
        apb_read(IRQ_EN);  check(rd == 32'h2, "IRQ_EN readback");
        apb_read(MBOX1);   check(rd == 32'h1234_5678, "mailbox 1 word");
        check(!irq1, "read clears FULL1 and irq1");
        apb_write(IRQ_EN, 32'h0);

        // ---- 5. PSLVERR ----
        apb_write(STATUS, 32'h3);   check(err_seen, "write STATUS -> PSLVERR");
        apb_read(STATUS);           check(!err_seen && rd == 32'h0, "STATUS unchanged");
        apb_write(12'h030, 32'h1);  check(err_seen, "write 0x30 -> PSLVERR");
        apb_read(12'h030);          check(err_seen && rd == 32'd0, "read 0x30 -> PSLVERR");
        apb_read(12'hFFC);          check(err_seen, "read 0xFFC -> PSLVERR");
        apb_write(12'h022, 32'h1);  check(err_seen, "misaligned write -> PSLVERR");
        apb_read(STATUS);           check(rd == 32'h0, "misaligned write did not fill");
        apb_read(12'h001);          check(err_seen, "misaligned read -> PSLVERR");
        apb_read(12'h000);
        check(!err_seen && rd == 32'd0, "misaligned read did not take lock 0");

        if (errors == 0)
            $display("PASS: smp_apb - 8 spinlocks, 2 mailboxes, irq0, irq1, PSLVERR correct");
        else
            $display("FAIL: smp_apb - %0d errors", errors);
        $finish;
    end
endmodule
