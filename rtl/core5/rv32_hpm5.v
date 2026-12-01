`timescale 1ns/1ps
`default_nettype none
// rv32_hpm5 - hardware performance counters of rv32_core5 (R04 H11), used when ENABLE_HPM = 1.
// rv32_csr (ENABLE_HPM = 1) holds mcountinhibit and makes the HPM addresses legal. This block
// holds the counters and sees the same CSR write port, so its copy of mcountinhibit[6:3] always
// equals the one in rv32_csr. rv32_csr reads 0 for the HPM addresses, the core ORs rdata_o in.
//   mhpmcounter3 (0xB03/0xB83): cycles stalled on memory (ev_mem_i)
//   mhpmcounter4 (0xB04/0xB84): ex_redirect, once per instruction (ev_redirect_i)
//   mhpmcounter5 (0xB05/0xB85): cycles stalled on MUL/DIV or a load-use hazard (ev_md_i)
//   mhpmcounter6 (0xB06/0xB86): cycles asleep in WFI (ev_sleep_i)
// The core makes HPM3, 5 and 6 exclusive in the order WFI, memory, MUL/DIV/hazard.
// hpmcounter3-6 (0xC03..0xC86) read the same values. mhpmevent3-6 (0x323..0x326) read 3..6 and
// ignore writes. A write to either half of a counter replaces its increment in that cycle,
// like mcycle in rv32_csr. Every flop has an asynchronous reset to 0.
`include "rv32_defs.vh"

module rv32_hpm5 (
    input  wire        clk,
    input  wire        rst_n,
    // CSR write port, same signals as rv32_csr (WB)
    input  wire [11:0] addr_i,
    input  wire [1:0]  op_i,
    input  wire [31:0] wdata_i,
    input  wire        wr_en_i,
    output reg  [31:0] rdata_o,         // 0 when addr_i is not an HPM counter or event
    // Events, one bit per cycle
    input  wire        ev_mem_i,
    input  wire        ev_redirect_i,
    input  wire        ev_md_i,
    input  wire        ev_sleep_i
);

    localparam [11:0] CSR_MCOUNTINHIBIT = 12'h320;

    reg  [6:3]  minh_q;
    wire [3:0]  ev = {ev_sleep_i, ev_md_i, ev_redirect_i, ev_mem_i};   // HPM6..HPM3
    wire [31:0] lo [3:6];
    wire [31:0] hi [3:6];

    // ---- Read --------------------------------------------------------------------------
    wire       a_cnt = (addr_i[11:8] == 4'hB || addr_i[11:8] == 4'hC) && (addr_i[6:3] == 4'b0000) &&
                       (addr_i[2:0] >= 3'd3) && (addr_i[2:0] <= 3'd6);
    wire       a_evt = (addr_i[11:3] == 9'b0011_0010_0) && (addr_i[2:0] >= 3'd3) && (addr_i[2:0] <= 3'd6);
    wire [2:0] a_n   = addr_i[2:0];

    always @(*) begin
        rdata_o = 32'h0;
        if (a_cnt) begin
            case (a_n)
                3'd3:    rdata_o = addr_i[7] ? hi[3] : lo[3];
                3'd4:    rdata_o = addr_i[7] ? hi[4] : lo[4];
                3'd5:    rdata_o = addr_i[7] ? hi[5] : lo[5];
                default: rdata_o = addr_i[7] ? hi[6] : lo[6];
            endcase
        end else if (a_evt) begin
            rdata_o = {29'h0, a_n};
        end
    end

    // ---- Write value (RW / RS / RC on the old value) ----------------------------------
    reg [31:0] wval;
    always @(*) begin
        case (op_i)
            `RV_CSR_RS: wval = rdata_o | wdata_i;
            `RV_CSR_RC: wval = rdata_o & ~wdata_i;
            default:    wval = wdata_i;
        endcase
    end

    // ---- mcountinhibit[6:3] copy ----------------------------------------------------------
    wire wr_minh = wr_en_i & (addr_i == CSR_MCOUNTINHIBIT);
    wire [31:0] minh_wval = (op_i == `RV_CSR_RS) ? ({25'h0, minh_q, 3'b000} | wdata_i) :
                            (op_i == `RV_CSR_RC) ? ({25'h0, minh_q, 3'b000} & ~wdata_i) : wdata_i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            minh_q <= 4'h0;
        else if (wr_minh)
            minh_q <= minh_wval[6:3];
    end

    // ---- Counters (only mhpmcounter addresses are written, hpmcounter are read only) ------
    genvar g;
    generate
        for (g = 3; g <= 6; g = g + 1) begin : g_cnt
            reg  [31:0] lo_q, hi_q;
            wire        wr_lo = wr_en_i & (addr_i == (12'hB00 | g));
            wire        wr_hi = wr_en_i & (addr_i == (12'hB80 | g));
            wire        inc   = ev[g-3] & ~minh_q[g];

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n)
                    lo_q <= 32'h0;
                else if (wr_lo)
                    lo_q <= wval;
                else if (inc & ~wr_hi)
                    lo_q <= lo_q + 32'd1;
            end

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n)
                    hi_q <= 32'h0;
                else if (wr_hi)
                    hi_q <= wval;
                else if (inc & ~wr_lo & (&lo_q))
                    hi_q <= hi_q + 32'd1;
            end

            assign lo[g] = lo_q;
            assign hi[g] = hi_q;
        end
    endgenerate

    wire unused_ok = &{1'b0, minh_wval[31:7], minh_wval[2:0]};

endmodule

`default_nettype wire
