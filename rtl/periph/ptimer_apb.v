`timescale 1ns/1ps
`default_nettype none
// ptimer_apb.v - 16-bit prescaled periodic / one-shot down-counter timer, APB3 slave.
// Base: 0x2000_B000 (APB slot 13, 4 KB window), gated by SOC_HAS_PTIMER / ENABLE_PTIMER.
// Word access only, other offsets or writes to read-only COUNT -> PSLVERR.
//
//   0x00 CTRL      RW    [0] EN, [1] ONESHOT, [2] IE. Writing [8]=1 reloads COUNT & prescaler.
//                        Rising edge on EN (0->1) also loads COUNT=LOAD and prescaler=PRESCALE.
//   0x04 LOAD      RW    [15:0] Reload value (reset 0xFFFF). Period = (LOAD+1)*(PRESCALE+1) clks.
//   0x08 PRESCALE  RW    [7:0]  Prescaler divider minus 1 (reset 0 -> divide by 1).
//   0x0C COUNT     RO    [15:0] Current down-counter value. Write -> PSLVERR.
//   0x10 STATUS    R/W1C [0] WRAP: set when counter wraps at 0, write 1 clears (wrap wins on tie).
//
// Low-power & timing:
//   - Narrow 16-bit counter / 8-bit prescaler / 16-bit prdata_q (0 constant flops, ~70 FFs total).
//   - Counter and prescaler flops update only while EN=1 or on explicit reload.
//   - PRDATA, PSLVERR, and irq are driven directly from flip-flops (0 wait states).

module ptimer_apb (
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

    localparam [9:0] R_CTRL     = 10'd0,
                     R_LOAD     = 10'd1,
                     R_PRESCALE = 10'd2,
                     R_COUNT    = 10'd3,
                     R_STATUS   = 10'd4;

    wire [9:0] widx    = PADDR[11:2];
    wire       addr_ok = (PADDR[1:0] == 2'b00) && (widx <= R_STATUS);
    wire       ro_wr   = PWRITE && addr_ok && (widx == R_COUNT);
    wire       bad_req = ~addr_ok | ro_wr;

    wire setup_ph  = PSEL & ~PENABLE;
    wire access_ph = PSEL & PENABLE;
    wire wr_ok     = access_ph & PWRITE & ~bad_req;

    reg        en_q, oneshot_q, ie_q;
    reg [15:0] load_q;
    reg [7:0]  psc_cfg_q;
    reg [15:0] cnt_q;
    reg [7:0]  psc_cnt_q;
    reg        wrap_q;
    reg [15:0] prdata_q;
    reg        pslverr_q;
    reg        irq_q;

    reg [15:0] rdata_mux;
    always @(*) begin
        case (widx)
            R_CTRL:     rdata_mux = {13'h0, ie_q, oneshot_q, en_q};
            R_LOAD:     rdata_mux = load_q;
            R_PRESCALE: rdata_mux = {8'h0, psc_cfg_q};
            R_COUNT:    rdata_mux = cnt_q;
            default:    rdata_mux = {15'h0, wrap_q}; // R_STATUS
        endcase
    end

    wire wr_ctrl     = wr_ok & (widx == R_CTRL);
    wire wr_load     = wr_ok & (widx == R_LOAD);
    wire wr_prescale = wr_ok & (widx == R_PRESCALE);
    wire wr_status   = wr_ok & (widx == R_STATUS);

    wire reload_now = wr_ctrl & (PWDATA[8] | (PWDATA[0] & ~en_q));
    wire tick       = en_q & (psc_cnt_q == 8'd0);
    wire wrap_evt   = tick & (cnt_q == 16'd0);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            en_q      <= 1'b0;
            oneshot_q <= 1'b0;
            ie_q      <= 1'b0;
            load_q    <= 16'hFFFF;
            psc_cfg_q <= 8'h00;
            cnt_q     <= 16'hFFFF;
            psc_cnt_q <= 8'h00;
            wrap_q    <= 1'b0;
            prdata_q  <= 16'h0000;
            pslverr_q <= 1'b0;
            irq_q     <= 1'b0;
        end else begin
            pslverr_q <= setup_ph & bad_req;
            if (setup_ph & ~PWRITE)
                prdata_q <= addr_ok ? rdata_mux : 16'h0000;

            if (wr_ctrl) begin
                en_q      <= PWDATA[0];
                oneshot_q <= PWDATA[1];
                ie_q      <= PWDATA[2];
            end else if (wrap_evt && oneshot_q) begin
                en_q <= 1'b0;
            end

            if (wr_load)     load_q    <= PWDATA[15:0];
            if (wr_prescale) psc_cfg_q <= PWDATA[7:0];

            if (reload_now) begin
                psc_cnt_q <= psc_cfg_q;
                cnt_q     <= load_q;
            end else if (en_q) begin
                if (psc_cnt_q == 8'd0) begin
                    psc_cnt_q <= psc_cfg_q;
                    if (cnt_q == 16'd0)
                        cnt_q <= load_q;
                    else
                        cnt_q <= cnt_q - 16'd1;
                end else begin
                    psc_cnt_q <= psc_cnt_q - 8'd1;
                end
            end

            if (wrap_evt)
                wrap_q <= 1'b1;
            else if (wr_status && PWDATA[0])
                wrap_q <= 1'b0;

            irq_q <= wrap_q & ie_q;
        end
    end

    wire unused_ok = &{1'b0, PWDATA[31:16]};

    assign PREADY  = 1'b1;
    assign PRDATA  = {16'h0000, prdata_q};
    assign PSLVERR = pslverr_q;
    assign irq     = irq_q;

endmodule

`default_nettype wire
