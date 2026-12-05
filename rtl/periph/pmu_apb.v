`timescale 1ns/1ps
`default_nettype none
// pmu_apb.v - Lightweight Power Management Unit, APB3 slave (extra-features).
// Base: 0x2000_C000 (APB slot 14, 4 KB window), gated by SOC_HAS_PMU / ENABLE_PMU.
// Uses pure enable-flops (NO manual ICG clock-gating cells) to freeze extra peripherals
// when disabled and count core WFI sleep cycles.
//
//   0x00 PERIPH_EN RW    Reset 0x3: [0] EN_IPC_FIFO, [1] EN_SHA256.
//   0x04 STATUS    RO    [1:0] active enables, [8] ipc_active_i, [9] sha_busy_i. Write -> PSLVERR.
//   0x08 SLEEP_CNT R/W1C [15:0] 16-bit WFI sleep-cycle counter (increments when core_sleep_i=1;
//                        writing bit 0 = 1 clears to 0).
//
// PRDATA and PSLVERR are driven directly from flip-flops (0 wait states).

module pmu_apb (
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
    output wire        en_ipc_o,
    output wire        en_sha_o,
    input  wire        ipc_active_i,
    input  wire        sha_busy_i,
    input  wire        core_sleep_i
);

    wire [9:0] widx      = PADDR[11:2];
    wire       aligned   = (PADDR[1:0] == 2'b00);
    wire       is_en     = (widx == 10'd0);
    wire       is_status = (widx == 10'd1);
    wire       is_sleep  = (widx == 10'd2);
    wire       addr_ok   = aligned && (is_en || is_status || is_sleep);
    wire       bad_req   = ~addr_ok | (PWRITE & is_status);

    wire       setup     = PSEL & ~PENABLE;
    wire       wr_fire   = PSEL & PENABLE & PWRITE & ~bad_req;

    reg        en_ipc_q;
    reg        en_sha_q;
    reg [15:0] sleep_cnt_q;
    reg [15:0] prdata_q;
    reg        pslverr_q;

    wire clr_sleep = wr_fire & is_sleep & PWDATA[0];

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            en_ipc_q    <= 1'b1;
            en_sha_q    <= 1'b1;
            sleep_cnt_q <= 16'd0;
            prdata_q    <= 16'd0;
            pslverr_q   <= 1'b0;
        end else begin
            if (wr_fire && is_en) begin
                en_ipc_q <= PWDATA[0];
                en_sha_q <= PWDATA[1];
            end

            if (clr_sleep)
                sleep_cnt_q <= 16'd0;
            else if (core_sleep_i)
                sleep_cnt_q <= sleep_cnt_q + 16'd1;

            if (setup) begin
                pslverr_q <= bad_req;
                if (!PWRITE && !bad_req) begin
                    if (is_en)          prdata_q <= {14'd0, en_sha_q, en_ipc_q};
                    else if (is_status) prdata_q <= {6'd0, sha_busy_i, ipc_active_i, 6'd0, en_sha_q, en_ipc_q};
                    else                prdata_q <= sleep_cnt_q;
                end else begin
                    prdata_q <= 16'd0;
                end
            end else if (!PSEL) begin
                pslverr_q <= 1'b0;
            end
        end
    end

    assign PREADY   = 1'b1;
    assign PRDATA   = {16'd0, prdata_q};
    assign PSLVERR  = pslverr_q;
    assign en_ipc_o = en_ipc_q;
    assign en_sha_o = en_sha_q;
    wire unused_pwdata = &{1'b0, PWDATA[31:2]};

endmodule

`default_nettype wire
