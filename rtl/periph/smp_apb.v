`timescale 1ns/1ps
`default_nettype none
// smp_apb.v - spinlocks and mailboxes for the two cores, APB3 slave (V2-28, tier S3).
// Base: 0x2000_9000 (APB slot 11, 4 KB window), present only with ENABLE_CORE1 = 1.
// Word access only, other offsets -> PSLVERR. Spec settled by Phat on 04/12
// (docs/spec/v2_map.md section 8, docs/spec/periph.md section 13).
//
//   0x00..0x1C LOCK0..7     R: test-and-set. Reads 0 and takes the lock when it was free,
//                              reads 1 when it is already taken.
//                           W: bit0 = 0 releases the lock (bit0 = 1 takes it without a test)
//   0x20       MBOX0        Core 0 -> core 1. W: stores the word and sets FULL0.
//                           R: returns the word and clears FULL0
//   0x24       MBOX1        Core 1 -> core 0. W: stores the word and sets FULL1.
//                           R: returns the word and clears FULL1
//   0x28       MBOX_STATUS  RO bit0 FULL0, bit1 FULL1. A write -> PSLVERR
//   0x2C       MBOX_IRQ_EN  RW bit0 lets FULL0 interrupt core 1, bit1 lets FULL1 interrupt core 0
//
// irq0 (level) = FULL0 & IRQ_EN[0], wired to irq_external_i of core 1.
// irq1 (level) = FULL1 & IRQ_EN[1], wired to IRQC bit 6 (SOC_IRQ_MBOX) for core 0.
// sys_bus has at most 1 request waiting, so a read of LOCKn is atomic between the two cores
// and the DMA. A write to a full mailbox overwrites the word, software checks FULL first.
// Every flop has an asynchronous reset to 0.

module smp_apb #(
    parameter N_LOCK = 8                    // 1..8 spinlocks at 0x00..0x1C
) (
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,
    output wire        irq0,                // Mailbox 0 full, to core 1
    output wire        irq1                 // Mailbox 1 full, to core 0 through IRQC
);

    localparam [9:0] R_MBOX0  = 10'd8,
                     R_MBOX1  = 10'd9,
                     R_STATUS = 10'd10,
                     R_IRQ_EN = 10'd11;

    wire [9:0] widx     = PADDR[11:2];
    wire       is_lock  = (widx < N_LOCK);
    wire       addr_ok  = (PADDR[1:0] == 2'b00) &&
                          (is_lock || (widx >= R_MBOX0 && widx <= R_IRQ_EN));
    wire       access   = PSEL & PENABLE;
    wire       ro_wr    = access & PWRITE & (widx == R_STATUS);
    wire       wr_ok    = access & PWRITE & addr_ok & ~ro_wr;
    wire       rd_ok    = access & ~PWRITE & addr_ok;

    assign PREADY  = 1'b1;
    assign PSLVERR = access & (~addr_ok | ro_wr);

    reg [N_LOCK-1:0] lock_q;
    reg [31:0]       mbox0_q, mbox1_q;
    reg              full0_q, full1_q;
    reg [1:0]        irq_en_q;

    integer i;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            lock_q   <= {N_LOCK{1'b0}};
            mbox0_q  <= 32'd0;
            mbox1_q  <= 32'd0;
            full0_q  <= 1'b0;
            full1_q  <= 1'b0;
            irq_en_q <= 2'b00;
        end else begin
            // Spinlocks: a read takes a free lock, a write sets it to bit0
            for (i = 0; i < N_LOCK; i = i + 1) begin
                if (widx == i[9:0]) begin
                    if (rd_ok)
                        lock_q[i] <= 1'b1;
                    else if (wr_ok)
                        lock_q[i] <= PWDATA[0];
                end
            end
            // Mailboxes: a write fills, a read empties
            if (wr_ok && widx == R_MBOX0) begin
                mbox0_q <= PWDATA;
                full0_q <= 1'b1;
            end else if (rd_ok && widx == R_MBOX0) begin
                full0_q <= 1'b0;
            end
            if (wr_ok && widx == R_MBOX1) begin
                mbox1_q <= PWDATA;
                full1_q <= 1'b1;
            end else if (rd_ok && widx == R_MBOX1) begin
                full1_q <= 1'b0;
            end
            if (wr_ok && widx == R_IRQ_EN)
                irq_en_q <= PWDATA[1:0];
        end
    end

    assign irq0 = full0_q & irq_en_q[0];
    assign irq1 = full1_q & irq_en_q[1];

    // Read data, the old lock value (0 = the read took the lock)
    always @(*) begin
        PRDATA = 32'd0;
        if (is_lock)
            PRDATA = {31'd0, lock_q[widx[2:0]]};
        else case (widx)
            R_MBOX0:  PRDATA = mbox0_q;
            R_MBOX1:  PRDATA = mbox1_q;
            R_STATUS: PRDATA = {30'd0, full1_q, full0_q};
            R_IRQ_EN: PRDATA = {30'd0, irq_en_q};
            default:  PRDATA = 32'd0;
        endcase
    end


endmodule

`default_nettype wire
