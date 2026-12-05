`timescale 1ns/1ps
`default_nettype none
// ipc_fifo_apb.v - 4-entry 32-bit message FIFO with watermark interrupt, APB3 slave.
// Base: 0x2000_A000 (APB slot 12, 4 KB window), gated by SOC_HAS_IPC_FIFO / ENABLE_IPC_FIFO.
// Word access only, other offsets or writes to read-only PEEK -> PSLVERR.
//
//   0x00 DATA    RW    W (when EN=1): push PWDATA if not full, else set OVF (data kept).
//                      R: returns head word (0 when empty); if EN=1 pops when not empty,
//                         else sets UDF.
//   0x04 STATUS  R/W1C [2:0] LEVEL (0..4), [3] EMPTY, [4] FULL, [5] OVF (W1C), [6] UDF (W1C)
//   0x08 CTRL    RW    [0] EN, [1] IE_NE (level > 0), [2] IE_WM (level >= WM+1),
//                      [4:3] WM (0..3 -> threshold 1..4). Writing [8]=1 flushes pointers/flags.
//   0x0C PEEK    RO    Returns head word (0 when empty) without popping. Write -> PSLVERR.
//
// Low-power & timing:
//   - 4 x 32-bit flop storage (no SRAM macro), each entry enabled only on push to its index.
//   - Pointers and flags update only on active operations while EN=1 (or CTRL flush).
//   - PRDATA, PSLVERR, and irq are all driven directly from flip-flops (0 wait states).

module ipc_fifo_apb (
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,
    output wire        irq
);

    localparam [9:0] R_DATA   = 10'd0,
                     R_STATUS = 10'd1,
                     R_CTRL   = 10'd2,
                     R_PEEK   = 10'd3;

    wire [9:0] widx    = PADDR[11:2];
    wire       addr_ok = (PADDR[1:0] == 2'b00) && (widx <= R_PEEK);
    wire       ro_wr   = PWRITE && addr_ok && (widx == R_PEEK);
    wire       bad_req = ~addr_ok | ro_wr;

    wire setup_ph  = PSEL & ~PENABLE;
    wire access_ph = PSEL & PENABLE;
    wire wr_ok     = access_ph & PWRITE & ~bad_req;
    wire rd_data   = access_ph & ~PWRITE & addr_ok & (widx == R_DATA);

    reg [31:0] mem0_q, mem1_q, mem2_q, mem3_q;
    reg [2:0]  wptr_q, rptr_q;
    reg        ovf_q, udf_q;
    reg        en_q, ie_ne_q, ie_wm_q;
    reg [1:0]  wm_q;
    reg [31:0] prdata_q;
    reg        pslverr_q;
    reg        irq_q;

    wire       empty = (wptr_q == rptr_q);
    wire       full  = (wptr_q[2] != rptr_q[2]) && (wptr_q[1:0] == rptr_q[1:0]);
    wire [2:0] level = wptr_q - rptr_q;

    reg [31:0] head_word;
    always @(*) begin
        case (rptr_q[1:0])
            2'd0:    head_word = mem0_q;
            2'd1:    head_word = mem1_q;
            2'd2:    head_word = mem2_q;
            default: head_word = mem3_q;
        endcase
    end

    wire [31:0] head_or_zero = empty ? 32'h0 : head_word;

    reg [31:0] rdata_mux;
    always @(*) begin
        case (widx)
            R_DATA:   rdata_mux = head_or_zero;
            R_STATUS: rdata_mux = {25'h0, udf_q, ovf_q, full, empty, level};
            R_CTRL:   rdata_mux = {27'h0, wm_q, ie_wm_q, ie_ne_q, en_q};
            default:  rdata_mux = head_or_zero; // R_PEEK
        endcase
    end

    wire wr_data   = wr_ok & (widx == R_DATA);
    wire wr_status = wr_ok & (widx == R_STATUS);
    wire wr_ctrl   = wr_ok & (widx == R_CTRL);
    wire clr_pulse = wr_ctrl & PWDATA[8];

    wire push_fire = en_q & wr_data & ~full;
    wire pop_fire  = en_q & rd_data & ~empty;
    wire ovf_set   = en_q & wr_data & full;
    wire udf_set   = en_q & rd_data & empty;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            mem0_q    <= 32'h0;
            mem1_q    <= 32'h0;
            mem2_q    <= 32'h0;
            mem3_q    <= 32'h0;
            wptr_q    <= 3'd0;
            rptr_q    <= 3'd0;
            ovf_q     <= 1'b0;
            udf_q     <= 1'b0;
            en_q      <= 1'b0;
            ie_ne_q   <= 1'b0;
            ie_wm_q   <= 1'b0;
            wm_q      <= 2'd0;
            prdata_q  <= 32'h0;
            pslverr_q <= 1'b0;
            irq_q     <= 1'b0;
        end else begin
            pslverr_q <= setup_ph & bad_req;
            if (setup_ph & ~PWRITE)
                prdata_q <= addr_ok ? rdata_mux : 32'h0;

            if (wr_ctrl) begin
                en_q    <= PWDATA[0];
                ie_ne_q <= PWDATA[1];
                ie_wm_q <= PWDATA[2];
                wm_q    <= PWDATA[4:3];
            end

            if (push_fire && (wptr_q[1:0] == 2'd0)) mem0_q <= PWDATA;
            if (push_fire && (wptr_q[1:0] == 2'd1)) mem1_q <= PWDATA;
            if (push_fire && (wptr_q[1:0] == 2'd2)) mem2_q <= PWDATA;
            if (push_fire && (wptr_q[1:0] == 2'd3)) mem3_q <= PWDATA;

            if (clr_pulse) begin
                wptr_q <= 3'd0;
                rptr_q <= 3'd0;
            end else begin
                if (push_fire) wptr_q <= wptr_q + 3'd1;
                if (pop_fire)  rptr_q <= rptr_q + 3'd1;
            end

            if (clr_pulse)
                ovf_q <= 1'b0;
            else if (ovf_set)
                ovf_q <= 1'b1;
            else if (wr_status && PWDATA[5])
                ovf_q <= 1'b0;

            if (clr_pulse)
                udf_q <= 1'b0;
            else if (udf_set)
                udf_q <= 1'b1;
            else if (wr_status && PWDATA[6])
                udf_q <= 1'b0;

            irq_q <= en_q & ((ie_ne_q & ~empty) | (ie_wm_q & (level >= ({1'b0, wm_q} + 3'd1))));
        end
    end

    assign PREADY  = 1'b1;
    assign PRDATA  = prdata_q;
    assign PSLVERR = pslverr_q;
    assign irq     = irq_q;

endmodule

`default_nettype wire
