`timescale 1ns/1ps
`default_nettype none
// sha256_apb.v - Compact FIPS 180-4 SHA-256 hardware accelerator, APB3 slave (extra-features).
// Base: 0x2000_B000 (APB slot 13, 4 KB window), gated by SOC_HAS_SHA256 / ENABLE_SHA256.
// Word access only; unmapped offsets, writes to DIGEST, or accesses with pmu_en_i=0 -> PSLVERR.
//
//   0x000 CTRL    RW    [0] INIT  (W: shifts FIPS 180-4 IV into [a..h] in 8 cycles when !BUSY),
//                       [1] START (W: runs 64 rounds at SHA_ROUND_CYCLES cycles/round when !BUSY),
//                       [2] IRQ_EN (RW: enables level irq while DONE=1).
//   0x004 STATUS  R/W1C [0] BUSY (RO), [1] DONE (R/W1C).
//   0x010 DIN_BE  W     Shift one big-endian 32-bit message word into W[0..15]; reads 0.
//   0x014 DIN_LE  W     Shift one little-endian 32-bit word (byte-swapped) into W[0..15]; reads 0.
//   0x018 STATE   W     Shift one 32-bit chaining word into [a..h] (write H7..H0) when !BUSY; reads 0.
//   0x020 DIGEST  RO    Streaming read of hw_q: 8 reads return H7, H6, ..., H0 and circularly
//                       restore [a..h]. Write -> PSLVERR.

module sha256_apb #(
    parameter SHA_ROUND_CYCLES = 1          // 1 (default): 64 cyc/block; 2: split T1 with flop (128 cyc)
) (
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire        pmu_en_i,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,
    output wire        busy_o,
    output wire        irq
);

    function [31:0] iv_rom(input [2:0] idx);
        begin
            case (idx)
                3'd0: iv_rom = 32'h5be0cd19;
                3'd1: iv_rom = 32'h1f83d9ab;
                3'd2: iv_rom = 32'h9b05688c;
                3'd3: iv_rom = 32'h510e527f;
                3'd4: iv_rom = 32'ha54ff53a;
                3'd5: iv_rom = 32'h3c6ef372;
                3'd6: iv_rom = 32'hbb67ae85;
                default: iv_rom = 32'h6a09e667;
            endcase
        end
    endfunction

    function [31:0] k_rom(input [5:0] r);
        begin
            case (r)
                6'd0:  k_rom = 32'h428a2f98; 6'd1:  k_rom = 32'h71374491;
                6'd2:  k_rom = 32'hb5c0fbcf; 6'd3:  k_rom = 32'he9b5dba5;
                6'd4:  k_rom = 32'h3956c25b; 6'd5:  k_rom = 32'h59f111f1;
                6'd6:  k_rom = 32'h923f82a4; 6'd7:  k_rom = 32'hab1c5ed5;
                6'd8:  k_rom = 32'hd807aa98; 6'd9:  k_rom = 32'h12835b01;
                6'd10: k_rom = 32'h243185be; 6'd11: k_rom = 32'h550c7dc3;
                6'd12: k_rom = 32'h72be5d74; 6'd13: k_rom = 32'h80deb1fe;
                6'd14: k_rom = 32'h9bdc06a7; 6'd15: k_rom = 32'hc19bf174;
                6'd16: k_rom = 32'he49b69c1; 6'd17: k_rom = 32'hefbe4786;
                6'd18: k_rom = 32'h0fc19dc6; 6'd19: k_rom = 32'h240ca1cc;
                6'd20: k_rom = 32'h2de92c6f; 6'd21: k_rom = 32'h4a7484aa;
                6'd22: k_rom = 32'h5cb0a9dc; 6'd23: k_rom = 32'h76f988da;
                6'd24: k_rom = 32'h983e5152; 6'd25: k_rom = 32'ha831c66d;
                6'd26: k_rom = 32'hb00327c8; 6'd27: k_rom = 32'hbf597fc7;
                6'd28: k_rom = 32'hc6e00bf3; 6'd29: k_rom = 32'hd5a79147;
                6'd30: k_rom = 32'h06ca6351; 6'd31: k_rom = 32'h14292967;
                6'd32: k_rom = 32'h27b70a85; 6'd33: k_rom = 32'h2e1b2138;
                6'd34: k_rom = 32'h4d2c6dfc; 6'd35: k_rom = 32'h53380d13;
                6'd36: k_rom = 32'h650a7354; 6'd37: k_rom = 32'h766a0abb;
                6'd38: k_rom = 32'h81c2c92e; 6'd39: k_rom = 32'h92722c85;
                6'd40: k_rom = 32'ha2bfe8a1; 6'd41: k_rom = 32'ha81a664b;
                6'd42: k_rom = 32'hc24b8b70; 6'd43: k_rom = 32'hc76c51a3;
                6'd44: k_rom = 32'hd192e819; 6'd45: k_rom = 32'hd6990624;
                6'd46: k_rom = 32'hf40e3585; 6'd47: k_rom = 32'h106aa070;
                6'd48: k_rom = 32'h19a4c116; 6'd49: k_rom = 32'h1e376c08;
                6'd50: k_rom = 32'h2748774c; 6'd51: k_rom = 32'h34b0bcb5;
                6'd52: k_rom = 32'h391c0cb3; 6'd53: k_rom = 32'h4ed8aa4a;
                6'd54: k_rom = 32'h5b9cca4f; 6'd55: k_rom = 32'h682e6ff3;
                6'd56: k_rom = 32'h748f82ee; 6'd57: k_rom = 32'h78a5636f;
                6'd58: k_rom = 32'h84c87814; 6'd59: k_rom = 32'h8cc70208;
                6'd60: k_rom = 32'h90befffa; 6'd61: k_rom = 32'ha4506ceb;
                6'd62: k_rom = 32'hbef9a3f7; default: k_rom = 32'hc67178f2;
            endcase
        end
    endfunction

    function [63:0] csa(input [31:0] x, input [31:0] y, input [31:0] z);
        reg [31:0] xoy;
        begin
            xoy = x ^ y;
            csa = {((x & y) | (xoy & z)) << 1, xoy ^ z};
        end
    endfunction

    function [31:0] rca32(input [31:0] x, input [31:0] y);
        integer b;
        reg c, xoy;
        begin
            c = 1'b0;
            for (b = 0; b < 32; b = b + 1) begin
                xoy = x[b] ^ y[b];
                rca32[b] = xoy ^ c;
                c = (x[b] & y[b]) | (xoy & c);
            end
        end
    endfunction

    wire [9:0] widx      = PADDR[11:2];
    wire       aligned   = (PADDR[1:0] == 2'b00);
    wire       is_ctrl   = (widx == 10'd0);
    wire       is_status = (widx == 10'd1);
    wire       is_din_be = (widx == 10'd4);
    wire       is_din_le = (widx == 10'd5);
    wire       is_state  = (widx == 10'd6);
    wire       is_digest = (widx == 10'd8);
    wire       addr_ok   = aligned && (is_ctrl || is_status || is_din_be || is_din_le || is_state || is_digest);
    wire       bad_req   = ~pmu_en_i | ~addr_ok | (PWRITE & is_digest);

    wire       setup     = PSEL & ~PENABLE;
    reg        init_q;
    wire       pready_o  = ~init_q | (rnd_q[2:0] == 3'd7);
    wire       wr_fire   = PSEL & PENABLE & pready_o & PWRITE & ~bad_req;

    reg        running_q;
    reg [5:0]  rnd_q;
    reg        done_q;
    reg        irq_en_q;
    reg        irq_q;
    reg [31:0] prdata_q;
    reg        pslverr_q;

    reg [31:0] w0_q,  w1_q,  w2_q,  w3_q,  w4_q,  w5_q,  w6_q,  w7_q;
    reg [31:0] w8_q,  w9_q,  w10_q, w11_q, w12_q, w13_q, w14_q, w15_q;
    reg [31:0] a_q, b_q, c_q, d_q, e_q, f_q, g_q, hw_q;

    wire rd_dig = PSEL & PENABLE & ~PWRITE & ~bad_req & is_digest & ~running_q;
    wire wr_st  = wr_fire & is_state & ~running_q;
    wire init_start = setup & PWRITE & ~bad_req & is_ctrl & PWDATA[0] & ~running_q & ~init_q;
    wire wr_din = wr_fire & (is_din_be | is_din_le) & ~running_q;

    wire [31:0] s0_a = {a_q[1:0], a_q[31:2]} ^ {a_q[12:0], a_q[31:13]} ^ {a_q[21:0], a_q[31:22]};
    wire [31:0] s1_e = {e_q[5:0], e_q[31:6]} ^ {e_q[10:0], e_q[31:11]} ^ {e_q[24:0], e_q[31:25]};
    wire [31:0] ch   = (e_q & f_q) | (~e_q & g_q);
    wire [31:0] maj  = (a_q & b_q) | ((a_q | b_q) & c_q);

    wire [63:0] u0     = csa(s1_e, ch, k_rom(rnd_q));
    wire [63:0] u1     = csa(hw_q, w0_q, u0[31:0]);
    wire [63:0] u2     = csa(u1[31:0], u1[63:32], u0[63:32]);
    wire [31:0] t1_cmb = rca32(u2[31:0], u2[63:32]);

    wire [31:0] t1;
    wire        round_step;
    generate
        if (SHA_ROUND_CYCLES == 2) begin : g_rc2
            reg        ph_q;
            reg [31:0] t1_q;
            always @(posedge PCLK or negedge PRESETn) begin
                if (!PRESETn) begin
                    ph_q <= 1'b0;
                    t1_q <= 32'd0;
                end else if (pmu_en_i) begin
                    if (!running_q) begin
                        ph_q <= 1'b0;
                    end else begin
                        ph_q <= ~ph_q;
                        if (!ph_q)
                            t1_q <= t1_cmb;
                    end
                end
            end
            assign t1         = t1_q;
            assign round_step = running_q & ph_q;
        end else begin : g_rc1
            assign t1         = t1_cmb;
            assign round_step = running_q;
        end
    endgenerate

    wire [63:0] ua     = csa(t1, s0_a, maj);
    wire [31:0] a_rnd  = rca32(ua[31:0], ua[63:32]);
    wire [31:0] e_rnd  = rca32(d_q, t1);

    wire [31:0] g0    = {w1_q[6:0], w1_q[31:7]}     ^ {w1_q[17:0], w1_q[31:18]}   ^ (w1_q >> 3);
    wire [31:0] g1    = {w14_q[16:0], w14_q[31:17]} ^ {w14_q[18:0], w14_q[31:19]} ^ (w14_q >> 10);
    wire [63:0] uw0   = csa(w0_q, g0, w9_q);
    wire [63:0] uw1   = csa(uw0[31:0], uw0[63:32], g1);
    wire [31:0] w_nx  = rca32(uw1[31:0], uw1[63:32]);

    wire [31:0] bswap_w = {PWDATA[7:0], PWDATA[15:8], PWDATA[23:16], PWDATA[31:24]};
    wire        w_sh_en = round_step | wr_din;
    wire [31:0] w_in    = running_q ? w_nx : (is_din_le ? bswap_w : PWDATA);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            w0_q  <= 32'd0; w1_q  <= 32'd0; w2_q  <= 32'd0; w3_q  <= 32'd0;
            w4_q  <= 32'd0; w5_q  <= 32'd0; w6_q  <= 32'd0; w7_q  <= 32'd0;
            w8_q  <= 32'd0; w9_q  <= 32'd0; w10_q <= 32'd0; w11_q <= 32'd0;
            w12_q <= 32'd0; w13_q <= 32'd0; w14_q <= 32'd0; w15_q <= 32'd0;
        end else if (pmu_en_i && w_sh_en) begin
            w0_q  <= w1_q;  w1_q  <= w2_q;  w2_q  <= w3_q;  w3_q  <= w4_q;
            w4_q  <= w5_q;  w5_q  <= w6_q;  w6_q  <= w7_q;  w7_q  <= w8_q;
            w8_q  <= w9_q;  w9_q  <= w10_q; w10_q <= w11_q; w11_q <= w12_q;
            w12_q <= w13_q; w13_q <= w14_q; w14_q <= w15_q; w15_q <= w_in;
        end
    end

    wire        work_sh_en = init_q | round_step | wr_st | rd_dig;
    wire [31:0] a_in       = init_q ? iv_rom(rnd_q[2:0]) : (running_q ? a_rnd : (wr_st ? PWDATA : hw_q));

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            a_q <= 32'd0; b_q <= 32'd0; c_q <= 32'd0; d_q  <= 32'd0;
            e_q <= 32'd0; f_q <= 32'd0; g_q <= 32'd0; hw_q <= 32'd0;
        end else if (pmu_en_i && work_sh_en) begin
            a_q  <= a_in;
            b_q  <= a_q;
            c_q  <= b_q;
            d_q  <= c_q;
            e_q  <= running_q ? e_rnd : d_q;
            f_q  <= e_q;
            g_q  <= f_q;
            hw_q <= g_q;
        end
    end

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            init_q    <= 1'b0;
            running_q <= 1'b0;
            rnd_q     <= 6'd0;
            done_q    <= 1'b0;
            irq_en_q  <= 1'b0;
        end else if (pmu_en_i) begin
            if (wr_fire && is_ctrl)
                irq_en_q <= PWDATA[2];
            if (init_q) begin
                if (rnd_q[2:0] == 3'd7) begin
                    init_q <= 1'b0;
                    rnd_q  <= 6'd0;
                    if (PWRITE && is_ctrl && PWDATA[1]) begin
                        running_q <= 1'b1;
                        done_q    <= 1'b0;
                    end
                end else begin
                    rnd_q <= rnd_q + 6'd1;
                end
            end else if (!running_q) begin
                if (init_start) begin
                    init_q <= 1'b1;
                    rnd_q  <= 6'd0;
                end else if (wr_fire && is_ctrl && PWDATA[1]) begin
                    running_q <= 1'b1;
                    rnd_q     <= 6'd0;
                    done_q    <= 1'b0;
                end else if (wr_fire && is_status && PWDATA[1]) begin
                    done_q <= 1'b0;
                end
            end else if (round_step) begin
                if (rnd_q == 6'd63) begin
                    running_q <= 1'b0;
                    done_q    <= 1'b1;
                end else begin
                    rnd_q <= rnd_q + 6'd1;
                end
            end
        end
    end

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            prdata_q  <= 32'd0;
            pslverr_q <= 1'b0;
            irq_q     <= 1'b0;
        end else begin
            if (setup) begin
                pslverr_q <= bad_req;
                prdata_q  <= ({32{~PWRITE & ~bad_req & is_digest}} & hw_q)
                           | {29'd0, ~PWRITE & ~bad_req & is_ctrl & irq_en_q,
                              ~PWRITE & ~bad_req & is_status & done_q,
                              ~PWRITE & ~bad_req & is_status & running_q};
            end else if (!PSEL) begin
                pslverr_q <= 1'b0;
            end
            irq_q <= pmu_en_i & done_q & irq_en_q;
        end
    end

    assign PREADY  = ~pmu_en_i | pready_o;
    assign PRDATA  = prdata_q;
    assign PSLVERR = pslverr_q;
    assign busy_o  = pmu_en_i & running_q;
    assign irq     = irq_q;

endmodule

`default_nettype wire
