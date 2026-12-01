`timescale 1ns/1ps
`default_nettype none
// rv32_ras5 - return address stack of rv32_core5 (ENABLE_RAS = 1), two copies.
//   A (architectural): changed by the real action of the instruction that resolves in EX
//     (ex_resolve), so wrong-path instructions never touch it.
//   S (speculative): changed in IF when a used grant is predicted taken by a BTB entry of kind
//     push or pop. IF predicts a return with the top of S.
//   restore_i (ex_redirect): S takes A after the action of the instruction in EX, entries
//     included, so entries overwritten on the wrong path come back.
//   clear_i (wb_redirect: trap, IRQ, MRET, FENCE.I, WFI with sleep): both copies become empty.
// Each copy is a circular stack of DEPTH entries [31:2]. A push on a full stack overwrites the
// oldest entry and the count saturates at DEPTH. A pop on an empty stack does nothing.
// Push and pop together (jalr x1, 0(x5)) replace the top, or push when the stack is empty.
// Return table (RT): RT_ENTRIES fully associative entries {valid, push, pc[31:2]} of return
// instructions (JALR that pops, imm = 0). IF predicts a return when if_pc hits the RT and S is
// not empty. Returns are kept out of the direct-mapped BTB, where they would evict branches.
// An entry is written when a return that missed the RT at fetch resolves in EX (round robin).
// rt_flush_i (FENCE.I) clears it. The push bit marks a pop-then-push (jalr x1, 0(x5)).
// The prediction never decides correctness: EX checks the target of every predicted return.
// Every flop has an asynchronous reset to 0 so gate-level simulation has no X.

module rv32_ras5 #(
    parameter DEPTH      = 4,           // Power of 2, at least 2
    parameter RT_ENTRIES = 4            // Power of 2, at least 2
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clear_i,
    // Architectural copy, instruction resolving in EX
    input  wire        a_upd_i,
    input  wire        a_push_i,
    input  wire        a_pop_i,
    input  wire [29:0] a_data_i,        // (pc + 4)[31:2]
    input  wire        restore_i,
    // Speculative copy, used grant in IF
    input  wire        s_upd_i,
    input  wire        s_push_i,
    input  wire        s_pop_i,
    input  wire [29:0] s_data_i,        // (pc + 4)[31:2]
    output wire [29:0] s_top_o,
    output wire        s_nz_o,          // S is not empty
    // Return table
    input  wire [29:0] rt_pc_i,         // IF pc[31:2]
    output wire        rt_hit_o,
    output wire        rt_push_o,       // The hit entry also pushes
    input  wire        rt_alloc_i,
    input  wire [29:0] rt_alloc_pc_i,   // EX pc[31:2]
    input  wire        rt_alloc_push_i,
    input  wire        rt_flush_i
);

    localparam SP_W  = $clog2(DEPTH);
    localparam CNT_W = SP_W + 1;
    localparam [SP_W-1:0]  SP_ONE  = 1;
    localparam [CNT_W-1:0] CNT_ONE = 1;

    reg  [SP_W-1:0]  a_sp_q, s_sp_q;    // Next entry to write
    reg  [CNT_W-1:0] a_cnt_q, s_cnt_q;  // Number of valid entries, 0..DEPTH (MSB set = full)
    wire [29:0]      a_e_n [0:DEPTH-1];
    wire [29:0]      s_e [0:DEPTH-1];

    // ---- Architectural copy: next state ---------------------------------------------
    wire             a_pop_do  = a_upd_i & a_pop_i & (a_cnt_q != {CNT_W{1'b0}});
    wire             a_push_do = a_upd_i & a_push_i;
    wire [SP_W-1:0]  a_sp_m1   = a_sp_q - SP_ONE;
    wire [SP_W-1:0]  a_widx    = a_pop_do ? a_sp_m1 : a_sp_q;
    wire [SP_W-1:0]  a_sp_n    = a_push_do ? (a_pop_do ? a_sp_q : a_sp_q + SP_ONE) :
                                 (a_pop_do ? a_sp_m1 : a_sp_q);
    wire [CNT_W-1:0] a_cnt_n   = a_push_do ? ((a_pop_do | a_cnt_q[CNT_W-1]) ? a_cnt_q :
                                              a_cnt_q + CNT_ONE) :
                                 (a_pop_do ? a_cnt_q - CNT_ONE : a_cnt_q);

    // ---- Speculative copy: next state -----------------------------------------------
    wire             s_pop_do  = s_upd_i & s_pop_i & (s_cnt_q != {CNT_W{1'b0}});
    wire             s_push_do = s_upd_i & s_push_i;
    wire [SP_W-1:0]  s_sp_m1   = s_sp_q - SP_ONE;
    wire [SP_W-1:0]  s_widx    = s_pop_do ? s_sp_m1 : s_sp_q;
    wire [SP_W-1:0]  s_sp_n    = s_push_do ? (s_pop_do ? s_sp_q : s_sp_q + SP_ONE) :
                                 (s_pop_do ? s_sp_m1 : s_sp_q);
    wire [CNT_W-1:0] s_cnt_n   = s_push_do ? ((s_pop_do | s_cnt_q[CNT_W-1]) ? s_cnt_q :
                                              s_cnt_q + CNT_ONE) :
                                 (s_pop_do ? s_cnt_q - CNT_ONE : s_cnt_q);

    // ---- Pointers -------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_sp_q  <= {SP_W{1'b0}};
            a_cnt_q <= {CNT_W{1'b0}};
            s_sp_q  <= {SP_W{1'b0}};
            s_cnt_q <= {CNT_W{1'b0}};
        end else if (clear_i) begin
            a_sp_q  <= {SP_W{1'b0}};
            a_cnt_q <= {CNT_W{1'b0}};
            s_sp_q  <= {SP_W{1'b0}};
            s_cnt_q <= {CNT_W{1'b0}};
        end else begin
            a_sp_q  <= a_sp_n;
            a_cnt_q <= a_cnt_n;
            if (restore_i) begin
                s_sp_q  <= a_sp_n;
                s_cnt_q <= a_cnt_n;
            end else begin
                s_sp_q  <= s_sp_n;
                s_cnt_q <= s_cnt_n;
            end
        end
    end

    // ---- Entries --------------------------------------------------------------------
    // clear_i only empties the stacks, the entries keep their (unreachable) values.
    genvar g;
    generate
        for (g = 0; g < DEPTH; g = g + 1) begin : g_entry
            reg  [29:0] a_q, s_q;
            wire        a_we = a_push_do & (a_widx == g);
            wire        s_we = s_push_do & (s_widx == g);

            assign a_e_n[g] = a_we ? a_data_i : a_q;

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n)
                    a_q <= 30'h0;
                else if (a_we & ~clear_i)
                    a_q <= a_data_i;
            end

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n)
                    s_q <= 30'h0;
                else if (~clear_i & restore_i)
                    s_q <= a_e_n[g];
                else if (~clear_i & s_we)
                    s_q <= s_data_i;
            end

            assign s_e[g] = s_q;
        end
    endgenerate

    // ---- Return table -----------------------------------------------------------------
    localparam RT_W = $clog2(RT_ENTRIES);
    localparam [RT_W-1:0] RT_ONE = 1;
    reg  [RT_W-1:0]       rt_ptr_q;
    wire [RT_ENTRIES-1:0] rt_m, rt_mp;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rt_ptr_q <= {RT_W{1'b0}};
        else if (rt_alloc_i & ~rt_flush_i)
            rt_ptr_q <= rt_ptr_q + RT_ONE;
    end

    generate
        for (g = 0; g < RT_ENTRIES; g = g + 1) begin : g_rt
            reg        v_q, p_q;
            reg [29:0] pc_q;
            wire       we = rt_alloc_i & (rt_ptr_q == g);

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n)
                    v_q <= 1'b0;
                else if (rt_flush_i)
                    v_q <= 1'b0;
                else if (we)
                    v_q <= 1'b1;
            end

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    p_q  <= 1'b0;
                    pc_q <= 30'h0;
                end else if (we & ~rt_flush_i) begin
                    p_q  <= rt_alloc_push_i;
                    pc_q <= rt_alloc_pc_i;
                end
            end

            assign rt_m[g]  = v_q & (pc_q == rt_pc_i);
            assign rt_mp[g] = rt_m[g] & p_q;
        end
    endgenerate

    assign rt_hit_o  = |rt_m;
    assign rt_push_o = |rt_mp;

    assign s_top_o = s_e[s_sp_m1];
    assign s_nz_o  = (s_cnt_q != {CNT_W{1'b0}});

endmodule

`default_nettype wire
