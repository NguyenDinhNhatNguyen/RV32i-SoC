`timescale 1ns/1ps
`default_nettype none
// rv32_core5 - 5-stage RV32I(M) pipeline IF / ID / EX / MEM / WB, machine mode only.
// Spec: Nhom36_V2_RTL_Nhan_R03 + R04 (R04 wins where they differ).
// Parameters: ENABLE_M (RV32M), ENABLE_WFI_SLEEP, ENABLE_BTB / BTB_ENTRIES (branch
// prediction, rv32_btb5), ENABLE_RAS (4-entry return address stack rv32_ras5, needs the BTB),
// RESET_PC, LOAD_FWD (load data forwarded WB -> EX in the response cycle), ENABLE_HPM
// (mhpmcounter3-6 in rv32_hpm5 and mcountinhibit in rv32_csr, default 0), MEM_OVERLAP (MEM may
// issue in the cycle WB gets its response, default 0 = R04 H3.1).
// Verified with Verilator lint in 6 parameter sets and with isa-core / fw-core on tb_core
// (make ... CORE5=1). Shared blocks come from rtl/core.
//
//   IF : if_pc_q drives the IMEM address from a flop. if_req_o depends on sleep_q only.
//        A BTB hit predicts a branch / JAL with the stored target. A hit in the return table
//        of rv32_ras5 predicts a return with the top of the speculative RAS (no prediction
//        when the RAS is empty).
//        A grant is used only when ID can take the packet (id_go). A grant made while ID
//        is stalled still reads IMEM, but its data is dropped and the same PC is fetched
//        again (R04 H1).
//   ID : the IMEM output is latched with the PC and prediction of its own grant (or taken
//        from the 1-entry hold slot). Decode, register file read with WB->ID bypass,
//        pc + imm for branch/JAL.
//   EX : forward from MEM and WB (youngest producer only), ALU, branch compare, redirect,
//        load/store address and lanes, M-unit. Operands are refreshed into the ID/EX
//        flops while EX waits (R04 H2).
//   MEM: issues the data request from flops, only when WB holds no data transaction
//        (R04 H3). Interrupts are attached here (R04 H4).
//   WB : waits for the response, aligns load data, writes the register file, runs CSRs
//        and handles traps, MRET, FENCE.I and WFI (PC redirect from WB), same as rv32_core.
//
// Ports, parameters and the hierarchical names read by tb_core / tb_soc / tb_boot are
// the same as rv32_core.
`include "rv32_defs.vh"

// BTB size of the 5-stage core. RV_BTB_ENTRIES_DEFAULT (rv32_defs.vh, shared with rv32_core)
// is 8 unless the Makefile sets BTB_N to another value. The 5-stage core uses 16 entries when
// it is 8, and BTB_N otherwise. Run the 5-stage core with 8 entries with
// CORE5_DEFS=RV5_BTB_ENTRIES_DEFAULT=8 (Makefile and synth_soc.tcl).
`ifndef RV5_BTB_ENTRIES_DEFAULT
`define RV5_BTB_ENTRIES_DEFAULT    16
`endif
`ifndef RV5_ENABLE_HPM_DEFAULT
`define RV5_ENABLE_HPM_DEFAULT     0
`endif
`ifndef RV5_MEM_OVERLAP_DEFAULT
`define RV5_MEM_OVERLAP_DEFAULT    0
`endif
`ifndef RV5_ENABLE_RAS_DEFAULT
`define RV5_ENABLE_RAS_DEFAULT     1
`endif
// Knobs that the synthesis script can set with -D after Genus (knob table in docs/spec/core5.md).
// The defaults keep the logic of 15d538c.
`ifndef RV5_ENABLE_BTB_DEFAULT
`define RV5_ENABLE_BTB_DEFAULT     `RV_ENABLE_BTB_DEFAULT
`endif
`ifndef RV5_LOAD_FWD_DEFAULT
`define RV5_LOAD_FWD_DEFAULT       1
`endif

module rv32_core5 #(
    parameter        ENABLE_M         = 0,
    parameter        ENABLE_WFI_SLEEP = 1,
    parameter        ENABLE_BTB       = `RV5_ENABLE_BTB_DEFAULT,  // 0 or 1. 2 is treated as 0
    parameter        BTB_ENTRIES      = (`RV_BTB_ENTRIES_DEFAULT == 8) ? `RV5_BTB_ENTRIES_DEFAULT :
                                                                    `RV_BTB_ENTRIES_DEFAULT,
    parameter        ENABLE_RAS       = `RV5_ENABLE_RAS_DEFAULT,  // 1: return address stack
    parameter [31:0] RESET_PC         = `RV_RESET_PC_DEFAULT,
    parameter        LOAD_FWD         = `RV5_LOAD_FWD_DEFAULT,    // 1: load data WB -> EX early
    parameter        ENABLE_HPM       = `RV5_ENABLE_HPM_DEFAULT,  // 1: performance counters (R04 H11)
    parameter        MEM_OVERLAP      = `RV5_MEM_OVERLAP_DEFAULT  // 1: issue in the response cycle
) (
    input  wire        clk,
    input  wire        rst_n,

    output wire        if_req_o,
    output wire [31:0] if_addr_o,
    input  wire        if_gnt_i,
    input  wire [31:0] if_rdata_i,
    input  wire        if_err_i,

    output wire        d_req_valid_o,
    input  wire        d_req_ready_i,
    output wire [31:0] d_addr_o,
    output wire        d_we_o,
    output wire [3:0]  d_be_o,
    output wire [31:0] d_wdata_o,

    input  wire        d_rsp_valid_i,
    input  wire [31:0] d_rsp_rdata_i,
    input  wire        d_rsp_err_i,

    input  wire        irq_software_i,
    input  wire        irq_timer_i,
    input  wire        irq_external_i,
    input  wire [63:0] mtime_i,
    output wire        core_sleep_o
);

    localparam BTB_ON = (ENABLE_BTB == 1);
    localparam RAS_ON = BTB_ON && (ENABLE_RAS != 0);

    // =====================================================================
    // Pipeline control, declared first because every stage uses it
    // =====================================================================
    wire        wb_redirect;      // Trap, MRET, FENCE.I or WFI leaves WB this cycle
    wire [31:0] wb_target;
    wire        wb_fence_i;
    wire        wb_wait;          // WB holds an accepted request waiting for its response
    wire        ex_redirect;     // EX resolves a jump that was not predicted, or a wrong prediction
    wire [31:0] ex_redirect_pc;
    wire        kill_front = wb_redirect | ex_redirect;   // Kills IF, hold slot and ID

    wire        id_adv;           // ID passes its instruction to EX
    wire        ex_adv;           // EX passes its instruction to MEM
    wire        mem_adv;          // MEM passes its instruction to WB
    reg         sleep_q;

    // =====================================================================
    // IF
    // =====================================================================
    reg  [31:0] if_pc_q;
    reg         f_valid_q;        // The IMEM output this cycle belongs to a used grant
    reg  [31:0] f_pc_q;           // PC of that grant
    reg         f_pred_q;         // IF predicted taken for that grant
    reg         f_rpred_q;        // The prediction used the RAS top (return)
    reg  [29:0] f_ptgt_q;         // RAS top used as the target, [31:2] (meaningful with f_rpred_q)
    reg         f_rhit_q;         // The PC hit the return table
    wire        btb_taken;
    wire [31:0] btb_target;
    wire        btb_call;         // Call bit of the indexed BTB entry, valid with btb_taken
    wire [29:0] ras_top;          // Top of the speculative RAS, [31:2]
    wire        ras_nz;           // The speculative RAS is not empty
    wire        rt_hit;           // if_pc_q is a known return (return table)
    wire        rt_push;          // That return also pushes (jalr x1, 0(x5))

    // The return table compare runs in parallel with the BTB tag compare, and ras_top comes
    // from flops. A return never hits the BTB (JALR is not stored there).
    wire [31:0] if_pc4  = if_pc_q + 32'd4;
    wire        if_rpop = rt_hit & ras_nz;
    wire        if_take = btb_taken | if_rpop;
    wire [31:0] if_tgt  = rt_hit ? {ras_top, 2'b00} : btb_target;
    wire [31:0] if_next = if_take ? if_tgt : if_pc4;

    reg         id_valid_q;
    wire        id_go = ~id_valid_q | id_adv;   // ID can take a packet this cycle

    assign if_req_o     = ~sleep_q;
    assign if_addr_o    = if_pc_q;
    assign core_sleep_o = sleep_q;

    wire if_fire = if_req_o & if_gnt_i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            if_pc_q <= RESET_PC;
        else if (wb_redirect)
            if_pc_q <= wb_target;
        else if (ex_redirect)
            if_pc_q <= ex_redirect_pc;
        else if (if_fire & id_go)
            if_pc_q <= if_next;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            f_valid_q <= 1'b0;
            f_pc_q    <= 32'h0;
            f_pred_q  <= 1'b0;
            f_rpred_q <= 1'b0;
            f_ptgt_q  <= 30'h0;
            f_rhit_q  <= 1'b0;
        end else begin
            f_valid_q <= if_fire & id_go & ~kill_front;
            if (if_fire & id_go) begin
                f_pc_q    <= if_pc_q;
                f_pred_q  <= if_take;
                f_rpred_q <= if_rpop;
                f_ptgt_q  <= ras_top;
                f_rhit_q  <= rt_hit;
            end
        end
    end

    // =====================================================================
    // Hold slot and ID register
    // =====================================================================
    reg         hold_valid_q;
    reg  [31:0] hold_pc_q, hold_instr_q;
    reg         hold_err_q, hold_pred_q, hold_rpred_q, hold_rhit_q;
    reg  [29:0] hold_ptgt_q;

    reg  [31:0] id_pc_q, id_instr_q;
    reg         id_ferr_q, id_pred_q, id_rpred_q, id_rhit_q;
    reg  [29:0] id_ptgt_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_valid_q   <= 1'b0;
            id_pc_q      <= 32'h0;
            id_instr_q   <= `RV_INSTR_NOP;
            id_ferr_q    <= 1'b0;
            id_pred_q    <= 1'b0;
            id_rpred_q   <= 1'b0;
            id_ptgt_q    <= 30'h0;
            id_rhit_q    <= 1'b0;
            hold_valid_q <= 1'b0;
            hold_pc_q    <= 32'h0;
            hold_instr_q <= `RV_INSTR_NOP;
            hold_err_q   <= 1'b0;
            hold_pred_q  <= 1'b0;
            hold_rpred_q <= 1'b0;
            hold_ptgt_q  <= 30'h0;
            hold_rhit_q  <= 1'b0;
        end else if (kill_front) begin
            id_valid_q   <= 1'b0;
            hold_valid_q <= 1'b0;
        end else if (id_go) begin
            if (hold_valid_q) begin
                id_valid_q   <= 1'b1;
                id_pc_q      <= hold_pc_q;
                id_instr_q   <= hold_instr_q;
                id_ferr_q    <= hold_err_q;
                id_pred_q    <= hold_pred_q;
                id_rpred_q   <= hold_rpred_q;
                id_ptgt_q    <= hold_ptgt_q;
                id_rhit_q    <= hold_rhit_q;
                hold_valid_q <= 1'b0;
            end else if (f_valid_q) begin
                id_valid_q   <= 1'b1;
                id_pc_q      <= f_pc_q;
                id_instr_q   <= if_rdata_i;
                id_ferr_q    <= if_err_i;
                id_pred_q    <= f_pred_q;
                id_rpred_q   <= f_rpred_q;
                id_ptgt_q    <= f_ptgt_q;
                id_rhit_q    <= f_rhit_q;
            end else begin
                id_valid_q   <= 1'b0;
            end
        end else if (f_valid_q) begin
            // ID is stalled and holds an instruction: the packet goes to the hold slot.
            // R04 H1.6: the hold slot is always empty here.
            hold_valid_q <= 1'b1;
            hold_pc_q    <= f_pc_q;
            hold_instr_q <= if_rdata_i;
            hold_err_q   <= if_err_i;
            hold_pred_q  <= f_pred_q;
            hold_rpred_q <= f_rpred_q;
            hold_ptgt_q  <= f_ptgt_q;
            hold_rhit_q  <= f_rhit_q;
        end
    end

    // ---- Decode ------------------------------------------------------------------
    wire [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
    wire [2:0]  id_funct3;
    wire [11:0] id_csr_addr;
    wire        id_illegal, id_rd_we;
    wire [2:0]  id_imm_type;
    wire [3:0]  id_alu_op;
    wire [1:0]  id_alu_a_sel;
    wire        id_alu_b_sel;
    wire [1:0]  id_wb_sel;
    wire        id_branch, id_jal, id_jalr, id_load, id_store, id_md;
    wire        id_csr, id_csr_we, id_ecall, id_ebreak, id_mret, id_wfi, id_fence_i;

    rv32_decoder #(
        .ENABLE_M (ENABLE_M)
    ) u_decoder (
        .instr_i     (id_instr_q),
        .rs1_addr_o  (id_rs1_addr),
        .rs2_addr_o  (id_rs2_addr),
        .rd_addr_o   (id_rd_addr),
        .funct3_o    (id_funct3),
        .csr_addr_o  (id_csr_addr),
        .illegal_o   (id_illegal),
        .rd_we_o     (id_rd_we),
        .imm_type_o  (id_imm_type),
        .alu_op_o    (id_alu_op),
        .alu_a_sel_o (id_alu_a_sel),
        .alu_b_sel_o (id_alu_b_sel),
        .wb_sel_o    (id_wb_sel),
        .branch_o    (id_branch),
        .jal_o       (id_jal),
        .jalr_o      (id_jalr),
        .load_o      (id_load),
        .store_o     (id_store),
        .md_o        (id_md),
        .csr_o       (id_csr),
        .csr_we_o    (id_csr_we),
        .ecall_o     (id_ecall),
        .ebreak_o    (id_ebreak),
        .mret_o      (id_mret),
        .wfi_o       (id_wfi),
        .fence_i_o   (id_fence_i)
    );

    wire [31:0] id_imm;

    rv32_imm_gen u_imm_gen (
        .instr_i    (id_instr_q[31:7]),
        .imm_type_i (id_imm_type),
        .imm_o      (id_imm)
    );

    wire [31:0] id_pc_imm = id_pc_q + id_imm;   // Branch / JAL target (R03 2.1, GPT O02)

    // Which sources the instruction really reads from the register file (R04 H2.6), decoded
    // from the opcode, not from the ALU selectors. LUI, AUIPC, JAL, FENCE, FENCE.I, CSR*I
    // (rs1 field is uimm), ECALL/EBREAK/MRET/WFI and illegal instructions read none.
    // FENCE bits 24:20 are pred/succ, not rs2.
    wire [6:0] id_opcode  = id_instr_q[6:0];
    wire id_rs1_use = ~id_illegal & ((id_opcode == `RV_OPC_OP)    | (id_opcode == `RV_OPC_OP_IMM) |
                                     (id_opcode == `RV_OPC_LOAD)  | (id_opcode == `RV_OPC_STORE)  |
                                     (id_opcode == `RV_OPC_BRANCH) | (id_opcode == `RV_OPC_JALR)  |
                                     (id_csr & ~id_funct3[2]));
    wire id_rs2_use = ~id_illegal & ((id_opcode == `RV_OPC_OP)    | (id_opcode == `RV_OPC_STORE) |
                                     (id_opcode == `RV_OPC_BRANCH));

    // ---- Register file with WB -> ID bypass ---------------------------------------
    wire        wb_rf_we;
    reg  [4:0]  wb_rd_q;
    wire [31:0] wb_rd_data;
    wire [31:0] rf_rs1_data, rf_rs2_data;

    rv32_regfile u_regfile (
        .clk        (clk),
        .rst_n      (rst_n),
        .we_i       (wb_rf_we),
        .rd_addr_i  (wb_rd_q),
        .rd_data_i  (wb_rd_data),
        .rs1_addr_i (id_rs1_addr),
        .rs1_data_o (rf_rs1_data),
        .rs2_addr_i (id_rs2_addr),
        .rs2_data_o (rf_rs2_data)
    );

    // An unused source field never selects the bypass (its value is not read)
    wire [31:0] id_rs1_val = (id_rs1_use & wb_rf_we & (wb_rd_q == id_rs1_addr) &
                              (id_rs1_addr != 5'd0)) ? wb_rd_data : rf_rs1_data;
    wire [31:0] id_rs2_val = (id_rs2_use & wb_rf_we & (wb_rd_q == id_rs2_addr) &
                              (id_rs2_addr != 5'd0)) ? wb_rd_data : rf_rs2_data;

    // =====================================================================
    // ID/EX register
    // =====================================================================
    reg         ex_valid_q;
    reg  [31:0] ex_pc_q, ex_instr_q, ex_imm_q, ex_pc_imm_q;
    reg  [4:0]  ex_rs1_addr_q, ex_rs2_addr_q, ex_rd_q;
    reg  [2:0]  ex_funct3_q;
    reg         ex_rd_we_q, ex_illegal_q, ex_ferr_q, ex_pred_q, ex_rpred_q, ex_rhit_q;
    reg  [29:0] ex_ptgt_q;
    reg  [3:0]  ex_alu_op_q;
    reg  [1:0]  ex_alu_a_sel_q, ex_wb_sel_q;
    reg         ex_alu_b_sel_q;
    reg         ex_branch_q, ex_jal_q, ex_jalr_q, ex_load_q, ex_store_q, ex_md_q;
    reg         ex_csr_q, ex_csr_we_q, ex_ecall_q, ex_ebreak_q, ex_mret_q, ex_wfi_q, ex_fence_i_q;
    reg         ex_rs1_use_q, ex_rs2_use_q;
    reg  [31:0] ex_rs1_q, ex_rs2_q;    // Operands, refreshed while EX waits (R04 H2.3)

    // Names read by tb_core
    wire ex_branch = ex_branch_q;
    wire ex_jal    = ex_jal_q;
    wire ex_jalr   = ex_jalr_q;

    // ---- Forward: youngest producer only (R04 H2) ------------------------------------
    reg         mem_valid_q, mem_rd_we_q, mem_load_q, mem_csr_q;
    reg  [4:0]  mem_rd_q;
    reg  [31:0] mem_result_q;
    wire        mem_irq;
    reg         wb_valid_q, wb_rd_we_q, wb_load_q, wb_csr_q, wb_mem_q;
    wire        wb_bus_err;

    // A producer in MEM that takes an interrupt this cycle will not write rd
    wire mem_wr  = mem_valid_q & mem_rd_we_q & ~mem_irq;
    wire wb_wr   = wb_valid_q & wb_rd_we_q;
    // Data of the WB producer is valid unless it is a load still waiting or with a bus error
    wire wb_dv   = ~wb_load_q | (~wb_wait & ~wb_bus_err);

    // Only a used source matches a producer, so an unused field never stalls or refreshes
    wire ex_rs1_live = ex_rs1_use_q & (ex_rs1_addr_q != 5'd0);
    wire ex_rs2_live = ex_rs2_use_q & (ex_rs2_addr_q != 5'd0);
    wire m1 = mem_wr & (mem_rd_q == ex_rs1_addr_q) & ex_rs1_live;
    wire w1 = wb_wr  & (wb_rd_q  == ex_rs1_addr_q) & ex_rs1_live;
    wire m2 = mem_wr & (mem_rd_q == ex_rs2_addr_q) & ex_rs2_live;
    wire w2 = wb_wr  & (wb_rd_q  == ex_rs2_addr_q) & ex_rs2_live;

    // ok   : the youngest producer has its data (used to refresh the operand flops)
    // comb : the data may be used combinationally in EX this cycle
    wire rs1_ok   = m1 ? ~(mem_load_q | mem_csr_q) : (w1 ? wb_dv : 1'b1);
    wire rs2_ok   = m2 ? ~(mem_load_q | mem_csr_q) : (w2 ? wb_dv : 1'b1);
    wire rs1_comb = m1 ? ~(mem_load_q | mem_csr_q) :
                    (w1 ? (wb_dv & (~wb_load_q | (LOAD_FWD != 0))) : 1'b1);
    wire rs2_comb = m2 ? ~(mem_load_q | mem_csr_q) :
                    (w2 ? (wb_dv & (~wb_load_q | (LOAD_FWD != 0))) : 1'b1);

    wire [31:0] rs1_fwd = m1 ? mem_result_q : (w1 ? wb_rd_data : ex_rs1_q);
    wire [31:0] rs2_fwd = m2 ? mem_result_q : (w2 ? wb_rd_data : ex_rs2_q);

    // Value used in EX this cycle. When rsN_comb = 0 the instruction stalls, so the value
    // does not matter, but the flop value keeps X out of the datapath.
    wire [31:0] ex_rs1 = rs1_comb ? rs1_fwd : ex_rs1_q;
    wire [31:0] ex_rs2 = rs2_comb ? rs2_fwd : ex_rs2_q;

    wire ex_hazard = ~rs1_comb | ~rs2_comb;   // rsN_comb = 1 when source N is unused

    // ---- ALU -----------------------------------------------------------------------
    reg  [31:0] ex_alu_a;
    wire [31:0] ex_alu_b = (ex_alu_b_sel_q == `RV_ALU_B_IMM) ? ex_imm_q : ex_rs2;
    wire [31:0] ex_alu_res;

    always @(*) begin
        case (ex_alu_a_sel_q)
            `RV_ALU_A_PC:   ex_alu_a = ex_pc_q;
            `RV_ALU_A_ZERO: ex_alu_a = 32'h0;
            default:        ex_alu_a = ex_rs1;
        endcase
    end

    rv32_alu u_alu (
        .op_i     (ex_alu_op_q),
        .a_i      (ex_alu_a),
        .b_i      (ex_alu_b),
        .result_o (ex_alu_res)
    );

    // ---- Branch / jump (dedicated comparator, D-007) --------------------------------
    wire ex_eq  = (ex_rs1 == ex_rs2);
    wire ex_lt  = ($signed(ex_rs1) < $signed(ex_rs2));
    wire ex_ltu = (ex_rs1 < ex_rs2);
    reg  ex_br_cond;

    always @(*) begin
        case (ex_funct3_q)
            `RV_F3_BEQ:  ex_br_cond = ex_eq;
            `RV_F3_BNE:  ex_br_cond = ~ex_eq;
            `RV_F3_BLT:  ex_br_cond = ex_lt;
            `RV_F3_BGE:  ex_br_cond = ~ex_lt;
            `RV_F3_BLTU: ex_br_cond = ex_ltu;
            `RV_F3_BGEU: ex_br_cond = ~ex_ltu;
            default:     ex_br_cond = 1'b0;
        endcase
    end

    wire        ex_jump   = ex_jal | ex_jalr | (ex_branch & ex_br_cond);
    wire [31:0] ex_target = ex_jalr ? {ex_alu_res[31:1], 1'b0} : ex_pc_imm_q;
    wire [31:0] ex_pc4    = ex_pc_q + 32'd4;

    // ---- Load/store lanes ----------------------------------------------------------
    wire [3:0]  ex_be;
    wire [31:0] ex_wdata;
    wire        ex_mem_misaligned;
    reg  [2:0]  wb_funct3_q;
    reg  [1:0]  wb_addr_lo_q;
    wire [31:0] wb_load_data;

    rv32_lsu_align u_lsu_align (
        .req_size_i       (ex_funct3_q[1:0]),
        .req_addr_lo_i    (ex_alu_res[1:0]),
        .req_wdata_i      (ex_rs2),
        .req_be_o         (ex_be),
        .req_wdata_o      (ex_wdata),
        .req_misaligned_o (ex_mem_misaligned),
        .rsp_funct3_i     (wb_funct3_q),
        .rsp_addr_lo_i    (wb_addr_lo_q),
        .rsp_rdata_i      (d_rsp_rdata_i),
        .rsp_data_o       (wb_load_data)
    );

    // ---- Exceptions detected in EX (priority as rv32_core) ---------------------------
    wire      ex_csr_illegal;
    reg       ex_exc;
    reg [4:0] ex_cause;

    always @(*) begin
        ex_exc   = 1'b1;
        ex_cause = `RV_EXC_ILLEGAL;
        if (ex_ferr_q)
            ex_cause = `RV_EXC_INSTR_ACCESS;
        else if (ex_illegal_q | (ex_csr_q & ex_csr_illegal))
            ex_cause = `RV_EXC_ILLEGAL;
        else if (ex_ebreak_q)
            ex_cause = `RV_EXC_BREAKPOINT;
        else if (ex_ecall_q)
            ex_cause = `RV_EXC_ECALL_M;
        else if (!ex_hazard && ex_jump && ex_target[1])
            ex_cause = `RV_EXC_INSTR_MISALIGNED;
        else if (!ex_hazard && ex_load_q && ex_mem_misaligned)
            ex_cause = `RV_EXC_LOAD_MISALIGNED;
        else if (!ex_hazard && ex_store_q && ex_mem_misaligned)
            ex_cause = `RV_EXC_STORE_MISALIGNED;
        else
            ex_exc = 1'b0;
    end

    // ---- RV32M -----------------------------------------------------------------------
    // req = 0 (killed, trapped, invalid) returns the M-unit to idle. hold = an operand is
    // not ready yet. go = EX passes the instruction to MEM.
    wire        md_req = ex_valid_q & ex_md_q & ~ex_exc & ~wb_redirect;
    wire        md_done;
    wire [31:0] md_result;

    generate
        if (ENABLE_M != 0) begin : g_md
            rv32_muldiv u_muldiv (
                .clk      (clk),
                .rst_n    (rst_n),
                .req_i    (md_req),
                .hold_i   (ex_hazard),
                .go_i     (ex_adv),
                .op_i     (ex_funct3_q),
                .a_i      (ex_rs1),
                .b_i      (ex_rs2),
                .done_o   (md_done),
                .result_o (md_result)
            );
        end else begin : g_no_md
            assign md_done   = 1'b0;
            assign md_result = 32'h0;
        end
    endgenerate

    // ---- EX advance ------------------------------------------------------------------
    wire ex_can_go = ex_exc | (~ex_hazard & (~md_req | md_done));
    assign ex_adv  = ex_valid_q & ex_can_go & (~mem_valid_q | mem_adv) & ~wb_redirect;
    assign id_adv  = id_valid_q & (~ex_valid_q | ex_adv) & ~kill_front;

    // ---- Branch prediction and redirect (R04 H5) -------------------------------------
    wire ex_resolve = ex_adv & ex_valid_q & ~ex_exc & ~wb_redirect;
    // A return predicted from the RAS is right when the target matches. A predicted return has
    // imm = 0 (return table rule below), so the target is rs1 with bit 0 cleared, and bit 1 set traps
    // (ex_exc) before resolve. Comparing ex_rs1 keeps the ALU out of this path.
    wire ex_ret_ok  = ex_jalr_q & (ex_rs1[31:2] == ex_ptgt_q);
    wire ex_pred_ok = ex_rpred_q ? ex_ret_ok : (ex_jal_q | (ex_branch_q & ex_br_cond));
    wire ex_mispred = ex_pred_q ? ~ex_pred_ok : ex_jump;

    // Call / return hints of the RISC-V spec (link register x1 or x5):
    //   push when rd is a link, pop when rs1 is a link and (rd is not a link or rd != rs1).
    wire ex_rd_link  = (ex_rd_q == 5'd1) | (ex_rd_q == 5'd5);
    wire ex_rs1_link = (ex_rs1_addr_q == 5'd1) | (ex_rs1_addr_q == 5'd5);
    wire ex_push     = (ex_jal_q | ex_jalr_q) & ex_rd_link;
    wire ex_pop      = ex_jalr_q & ex_rs1_link & (~ex_rd_link | (ex_rd_q != ex_rs1_addr_q));
    // A return (pop) with imm = 0 that missed the return table at fetch goes into it
    wire ex_rt_alloc = ex_resolve & ex_jalr_q & ex_pop & (ex_imm_q == 32'h0) & ~ex_rhit_q;

    generate
        if (BTB_ON) begin : g_btb
            rv32_btb5 #(
                .ENTRIES (BTB_ENTRIES)
            ) u_btb (
                .clk           (clk),
                .rst_n         (rst_n),
                .if_pc_i       (if_pc_q),
                .pred_taken_o  (btb_taken),
                .pred_target_o (btb_target),
                .pred_call_o   (btb_call),
                .upd_i         (ex_resolve & (ex_branch_q | ex_jal_q)),
                .upd_pc_i      (ex_pc_q),
                .upd_jal_i     (ex_jal_q),
                .upd_taken_i   (ex_jump),
                .upd_target_i  (ex_target),
                .upd_call_i    (RAS_ON & ex_jal_q & ex_push),
                .flush_i       (wb_fence_i)
            );
        end else begin : g_none
            assign btb_taken  = 1'b0;
            assign btb_target = 32'h0;
            assign btb_call   = 1'b0;
        end
    endgenerate

    // ---- Return address stack (rv32_ras5) ----------------------------------------------
    // S changes in IF on a used grant that is not killed, with the predicted action: push for a
    // predicted call (BTB call bit), pop (and push) for a predicted return (return table). A
    // changes with the real action when the instruction resolves in EX. ex_redirect copies A
    // (after that action) into S. wb_redirect empties both, FENCE.I also clears the table.
    generate
        if (RAS_ON) begin : g_ras
            rv32_ras5 #(
                .DEPTH (4)
            ) u_ras (
                .clk       (clk),
                .rst_n     (rst_n),
                .clear_i   (wb_redirect),
                .a_upd_i   (ex_resolve),
                .a_push_i  (ex_push),
                .a_pop_i   (ex_pop),
                .a_data_i  (ex_pc4[31:2]),
                .restore_i (ex_redirect),
                .s_upd_i   (if_fire & id_go & ~kill_front & if_take),
                .s_push_i  (rt_hit ? rt_push : btb_call),
                .s_pop_i   (rt_hit),
                .s_data_i  (if_pc4[31:2]),
                .s_top_o   (ras_top),
                .s_nz_o    (ras_nz),
                .rt_pc_i         (if_pc_q[31:2]),
                .rt_hit_o        (rt_hit),
                .rt_push_o       (rt_push),
                .rt_alloc_i      (ex_rt_alloc),
                .rt_alloc_pc_i   (ex_pc_q[31:2]),
                .rt_alloc_push_i (ex_push),
                .rt_flush_i      (wb_fence_i)
            );
        end else begin : g_no_ras
            assign ras_top = 30'h0;
            assign ras_nz  = 1'b0;
            assign rt_hit  = 1'b0;
            assign rt_push = 1'b0;
        end
    endgenerate

    assign ex_redirect    = ex_resolve & ex_mispred;
    assign ex_redirect_pc = (!BTB_ON) ? ex_target :
                            ex_jump   ? ex_target : ex_pc4;

    // ---- Value carried to MEM (same rules as rv32_core) ------------------------------
    wire [31:0] ex_csr_wdata = ex_funct3_q[2] ? ex_imm_q : ex_rs1;
    wire [31:0] ex_result    = ex_csr_q ? ex_csr_wdata :
                               ex_md_q  ? md_result :
                               (ex_wb_sel_q == `RV_WB_PC4) ?
                                   (ex_exc ? ex_target : ex_pc4) :
                               ex_alu_res;

    // ---- ID/EX update ----------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            ex_valid_q <= 1'b0;
        else if (wb_redirect)
            ex_valid_q <= 1'b0;
        else if (id_adv)
            ex_valid_q <= 1'b1;
        else if (ex_adv)
            ex_valid_q <= 1'b0;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_pc_q        <= 32'h0;
            ex_instr_q     <= `RV_INSTR_NOP;
            ex_imm_q       <= 32'h0;
            ex_pc_imm_q    <= 32'h0;
            ex_rs1_addr_q  <= 5'd0;
            ex_rs2_addr_q  <= 5'd0;
            ex_rd_q        <= 5'd0;
            ex_funct3_q    <= 3'b000;
            ex_rd_we_q     <= 1'b0;
            ex_illegal_q   <= 1'b0;
            ex_ferr_q      <= 1'b0;
            ex_pred_q      <= 1'b0;
            ex_rpred_q     <= 1'b0;
            ex_ptgt_q      <= 30'h0;
            ex_rhit_q      <= 1'b0;
            ex_alu_op_q    <= `RV_ALU_ADD;
            ex_alu_a_sel_q <= `RV_ALU_A_RS1;
            ex_alu_b_sel_q <= `RV_ALU_B_RS2;
            ex_wb_sel_q    <= `RV_WB_ALU;
            ex_branch_q    <= 1'b0;
            ex_jal_q       <= 1'b0;
            ex_jalr_q      <= 1'b0;
            ex_load_q      <= 1'b0;
            ex_store_q     <= 1'b0;
            ex_md_q        <= 1'b0;
            ex_csr_q       <= 1'b0;
            ex_csr_we_q    <= 1'b0;
            ex_ecall_q     <= 1'b0;
            ex_ebreak_q    <= 1'b0;
            ex_mret_q      <= 1'b0;
            ex_wfi_q       <= 1'b0;
            ex_fence_i_q   <= 1'b0;
            ex_rs1_use_q   <= 1'b0;
            ex_rs2_use_q   <= 1'b0;
            ex_rs1_q       <= 32'h0;
            ex_rs2_q       <= 32'h0;
        end else if (id_adv) begin
           // A new instruction enters EX (only loaded with a real instruction: clock gating enable)
            ex_pc_q        <= id_pc_q;
            ex_instr_q     <= id_instr_q;
            ex_imm_q       <= id_imm;
            ex_pc_imm_q    <= id_pc_imm;
            ex_rs1_addr_q  <= id_rs1_addr;
            ex_rs2_addr_q  <= id_rs2_addr;
            ex_rd_q        <= id_rd_addr;
            ex_funct3_q    <= id_funct3;
            ex_rd_we_q     <= id_rd_we;
            ex_illegal_q   <= id_illegal;
            ex_ferr_q      <= id_ferr_q;
            ex_pred_q      <= id_pred_q;
            ex_rpred_q     <= id_rpred_q;
            ex_ptgt_q      <= id_ptgt_q;
            ex_rhit_q      <= id_rhit_q;
            ex_alu_op_q    <= id_alu_op;
            ex_alu_a_sel_q <= id_alu_a_sel;
            ex_alu_b_sel_q <= id_alu_b_sel;
            ex_wb_sel_q    <= id_wb_sel;
            ex_branch_q    <= id_branch;
            ex_jal_q       <= id_jal;
            ex_jalr_q      <= id_jalr;
            ex_load_q      <= id_load;
            ex_store_q     <= id_store;
            ex_md_q        <= id_md;
            ex_csr_q       <= id_csr;
            ex_csr_we_q    <= id_csr_we;
            ex_ecall_q     <= id_ecall;
            ex_ebreak_q    <= id_ebreak;
            ex_mret_q      <= id_mret;
            ex_wfi_q       <= id_wfi;
            ex_fence_i_q   <= id_fence_i;
            ex_rs1_use_q   <= id_rs1_use;
            ex_rs2_use_q   <= id_rs2_use;
            ex_rs1_q       <= id_rs1_val;
            ex_rs2_q       <= id_rs2_val;
        end else if (ex_valid_q & ~ex_adv) begin
            // EX waits: refresh an operand only when its youngest producer has valid data
            // (R04 H2.3). A pending load keeps the old flop value and the stall.
            if (rs1_ok) ex_rs1_q <= rs1_fwd;
            if (rs2_ok) ex_rs2_q <= rs2_fwd;
        end
    end

    // Name read by tb_core: the instruction resolves in EX (once per instruction)
    // ex_resolve, ex_jump, ex_redirect are declared above.

    // =====================================================================
    // EX/MEM register
    // =====================================================================
    reg  [31:0] mem_pc_q, mem_instr_q, mem_wdata_q;
    reg  [3:0]  mem_be_q;
    reg  [2:0]  mem_funct3_q;
    reg         mem_store_q, mem_exc_q;
    reg  [3:0]  mem_cause_q;
    reg         mem_csr_we_q, mem_mret_q, mem_fence_i_q, mem_wfi_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            mem_valid_q <= 1'b0;
        else if (wb_redirect)
            mem_valid_q <= 1'b0;
        else if (ex_adv)
            mem_valid_q <= 1'b1;
        else if (mem_adv)
            mem_valid_q <= 1'b0;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_pc_q      <= 32'h0;
            mem_instr_q   <= `RV_INSTR_NOP;
            mem_rd_q      <= 5'd0;
            mem_rd_we_q   <= 1'b0;
            mem_result_q  <= 32'h0;
            mem_load_q    <= 1'b0;
            mem_store_q   <= 1'b0;
            mem_be_q      <= 4'h0;
            mem_wdata_q   <= 32'h0;
            mem_funct3_q  <= 3'b000;
            mem_exc_q     <= 1'b0;
            mem_cause_q   <= 4'd0;
            mem_csr_q     <= 1'b0;
            mem_csr_we_q  <= 1'b0;
            mem_mret_q    <= 1'b0;
            mem_fence_i_q <= 1'b0;
            mem_wfi_q     <= 1'b0;
        end else if (ex_adv) begin
            mem_pc_q      <= ex_pc_q;
            mem_instr_q   <= ex_instr_q;
            mem_rd_q      <= ex_rd_q;
            mem_rd_we_q   <= ex_rd_we_q & ~ex_exc;
            mem_result_q  <= ex_result;
            mem_load_q    <= ex_load_q;
            mem_store_q   <= ex_store_q;
            mem_be_q      <= ex_be;
            mem_wdata_q   <= ex_wdata;
            mem_funct3_q  <= ex_funct3_q;
            mem_exc_q     <= ex_exc;
            mem_cause_q   <= ex_cause[3:0];
            mem_csr_q     <= ex_csr_q & ~ex_exc;
            mem_csr_we_q  <= ex_csr_we_q;
            mem_mret_q    <= ex_mret_q & ~ex_exc;
            mem_fence_i_q <= ex_fence_i_q & ~ex_exc;
            mem_wfi_q     <= ex_wfi_q & ~ex_exc;
        end
    end

    // ---- Interrupt attached in MEM (R04 H4) --------------------------------------------
    wire       csr_irq_take;
    wire [4:0] csr_irq_cause;
    reg        mem_req_vis_q;    // The request was visible last cycle and not accepted

    assign mem_irq = mem_valid_q & ~mem_exc_q & csr_irq_take & ~mem_req_vis_q & ~wb_redirect;

    // ---- Data request from flops (R04 H3) ---------------------------------------------
    wire mem_needs_req = mem_valid_q & (mem_load_q | mem_store_q) & ~mem_exc_q & ~mem_irq;

    // MEM_OVERLAP = 0 (R04 H3.1): no request while WB holds a data transaction.
    // MEM_OVERLAP = 1: also in the cycle that transaction gets its response. A response with
    // err makes wb_redirect = 1 in the same cycle, so a younger access never reaches the bus
    // after an older bus error. d_rsp_valid_i already reaches d_req_valid_o through
    // wb_redirect (wb_wait, wb_trap), so this adds one AND input, no new kind of path.
    wire wb_holds_txn = wb_valid_q & wb_mem_q & ((MEM_OVERLAP == 0) | ~d_rsp_valid_i);

    assign d_req_valid_o = mem_needs_req & ~wb_holds_txn & ~wb_redirect;
    assign d_addr_o      = mem_result_q;
    assign d_we_o        = mem_store_q;
    assign d_be_o        = mem_be_q;
    assign d_wdata_o     = mem_wdata_q;

    wire d_accept = d_req_valid_o & d_req_ready_i;

    assign mem_adv = mem_valid_q & ~wb_wait & ~wb_redirect & (mem_needs_req ? d_accept : 1'b1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            mem_req_vis_q <= 1'b0;
        else
            mem_req_vis_q <= d_req_valid_o & ~d_req_ready_i;
    end

    // =====================================================================
    // WB (same as rv32_core, fed from MEM)
    // =====================================================================
    reg  [31:0] wb_pc_q;
    reg  [31:0] wb_instr_q;
    reg  [31:0] wb_result_q;      // Result / return address / load-store address
    reg         wb_exc_q;
    reg         wb_int_q;
    reg  [3:0]  wb_cause_q;
    reg         wb_csr_we_q;
    reg         wb_mret_q;
    reg         wb_fence_i_q;
    reg         wb_wfi_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wb_valid_q <= 1'b0;
        else if (!wb_wait)
            wb_valid_q <= mem_adv;   // mem_adv is 0 during wb_redirect
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wb_pc_q      <= 32'h0;
            wb_instr_q   <= `RV_INSTR_NOP;
            wb_rd_q      <= 5'd0;
            wb_rd_we_q   <= 1'b0;
            wb_result_q  <= 32'h0;
            wb_load_q    <= 1'b0;
            wb_mem_q     <= 1'b0;
            wb_funct3_q  <= 3'b000;
            wb_addr_lo_q <= 2'b00;
            wb_exc_q     <= 1'b0;
            wb_int_q     <= 1'b0;
            wb_cause_q   <= 4'd0;
            wb_csr_q     <= 1'b0;
            wb_csr_we_q  <= 1'b0;
            wb_mret_q    <= 1'b0;
            wb_fence_i_q <= 1'b0;
            wb_wfi_q     <= 1'b0;
        end else if (mem_adv) begin
            wb_pc_q      <= mem_pc_q;
            wb_instr_q   <= mem_instr_q;
            wb_rd_q      <= mem_rd_q;
            wb_rd_we_q   <= mem_rd_we_q & ~mem_irq;
            wb_result_q  <= mem_result_q;
            wb_load_q    <= mem_load_q;
            wb_mem_q     <= mem_needs_req;   // mem_adv with a request means it was accepted
            wb_funct3_q  <= mem_funct3_q;
            wb_addr_lo_q <= mem_result_q[1:0];
            wb_exc_q     <= mem_exc_q | mem_irq;
            wb_int_q     <= mem_irq;
            wb_cause_q   <= mem_irq ? csr_irq_cause[3:0] : mem_cause_q;
            wb_csr_q     <= mem_csr_q & ~mem_irq;
            wb_csr_we_q  <= mem_csr_we_q;
            wb_mret_q    <= mem_mret_q & ~mem_irq;
            wb_fence_i_q <= mem_fence_i_q & ~mem_irq;
            wb_wfi_q     <= mem_wfi_q & ~mem_irq;
        end
    end

    assign wb_wait = wb_valid_q & wb_mem_q & ~d_rsp_valid_i;

    // Bit 4 of the cause codes is always 0 (wb_cause_q keeps bits [3:0] only)
    // id_csr_addr: the CSR check reads ex_instr_q[31:20] (same bits) in EX.
    // The RAS hint signals are not read when the BTB or the RAS is off.
    wire unused_ok = &{1'b0, csr_irq_cause[4], ex_cause[4], id_csr_addr, ex_push, ex_pop,
                       ex_rt_alloc, ex_rhit_q, btb_call, rt_push};

    // The instruction leaves WB this cycle, retiring or trapping (tb_core traces from here)
    wire wb_retire = wb_valid_q & ~wb_wait;

    // ---- Trap -----------------------------------------------------------------------
    assign wb_bus_err = wb_mem_q & d_rsp_err_i;
    wire   wb_trap    = wb_retire & (wb_exc_q | wb_bus_err);

    reg  [4:0]  wb_trap_cause;
    reg  [31:0] wb_trap_tval;

    always @(*) begin
        if (wb_exc_q)
            wb_trap_cause = {1'b0, wb_cause_q};
        else
            wb_trap_cause = wb_load_q ? `RV_EXC_LOAD_ACCESS : `RV_EXC_STORE_ACCESS;
    end

    always @(*) begin
        wb_trap_tval = 32'h0;
        if (!wb_int_q) begin
            case (wb_trap_cause)
                `RV_EXC_ILLEGAL:     wb_trap_tval = wb_instr_q;
                `RV_EXC_INSTR_ACCESS, `RV_EXC_BREAKPOINT:
                                     wb_trap_tval = wb_pc_q;
                `RV_EXC_INSTR_MISALIGNED, `RV_EXC_LOAD_MISALIGNED, `RV_EXC_LOAD_ACCESS,
                `RV_EXC_STORE_MISALIGNED, `RV_EXC_STORE_ACCESS:
                                     wb_trap_tval = wb_result_q;
                default:             wb_trap_tval = 32'h0;
            endcase
        end
    end

    // ---- Commit and serializing instructions (R04 H3.5) --------------------------------
    wire wb_commit  = wb_retire & ~wb_trap;
    wire wb_mret    = wb_commit & wb_mret_q;
    assign wb_fence_i = wb_commit & wb_fence_i_q;
    wire wb_wfi     = wb_commit & wb_wfi_q & (ENABLE_WFI_SLEEP != 0);
    wire wb_csr_wr  = wb_commit & wb_csr_q & wb_csr_we_q;
    wire wb_csr_fwd = wb_valid_q & wb_csr_q & wb_csr_we_q;

    wire [31:0] csr_rdata, csr_mtvec, csr_mepc;
    wire        csr_irq_pending;
    wire [11:0] wb_csr_addr = wb_instr_q[31:20];

    assign wb_redirect = wb_trap | wb_mret | wb_fence_i | wb_wfi;
    assign wb_target   = wb_trap ? csr_mtvec :
                         wb_mret ? csr_mepc  : (wb_pc_q + 32'd4);

    rv32_csr #(
        .ENABLE_M   (ENABLE_M),
        .ENABLE_HPM (ENABLE_HPM)
    ) u_csr (
        .clk            (clk),
        .rst_n          (rst_n),
        .chk_addr_i     (ex_instr_q[31:20]),
        .chk_we_i       (ex_csr_we_q),
        .chk_illegal_o  (ex_csr_illegal),
        .addr_i         (wb_csr_addr),
        .op_i           (wb_funct3_q[1:0]),
        .wdata_i        (wb_result_q),
        .wr_en_i        (wb_csr_wr),
        .fwd_i          (wb_csr_fwd),
        .rdata_o        (csr_rdata),
        .trap_i         (wb_trap),
        .trap_pc_i      (wb_pc_q[31:2]),
        .trap_int_i     (wb_int_q),
        .trap_cause_i   (wb_trap_cause),
        .trap_tval_i    (wb_trap_tval),
        .mret_i         (wb_mret),
        .instret_i      (wb_commit),
        .mtvec_o        (csr_mtvec),
        .mepc_o         (csr_mepc),
        .irq_software_i (irq_software_i),
        .irq_timer_i    (irq_timer_i),
        .irq_external_i (irq_external_i),
        .mtime_i        (mtime_i),
        .irq_pending_o  (csr_irq_pending),
        .irq_take_o     (csr_irq_take),
        .irq_cause_o    (csr_irq_cause)
    );

    // ---- Performance counters (R04 H11, ENABLE_HPM = 1) ---------------------------------
    // HPM3, 5, 6 count cycles and exclude each other in the order WFI, memory, MUL/DIV/hazard
    // (hazard = any EX operand wait, load or CSR producer).
    // HPM4 counts ex_redirect (already blocked by wb_redirect through ex_resolve). The events
    // only feed counter enables, nothing on the IF, ALU or SRAM paths. wb_commit is not used.
    wire [31:0] hpm_rdata;

    generate
        if (ENABLE_HPM != 0) begin : g_hpm
            wire ev_sleep = sleep_q;
            // A cycle that flushes MEM/EX (wb_redirect) is not a stall of those instructions
            wire ev_mem   = ~sleep_q & ~wb_redirect & (wb_wait | (mem_needs_req & ~d_accept));
            wire ev_md    = ~sleep_q & ~wb_redirect & ~ev_mem & ex_valid_q & ~ex_exc &
                            (ex_hazard | (md_req & ~md_done));

            rv32_hpm5 u_hpm (
                .clk           (clk),
                .rst_n         (rst_n),
                .addr_i        (wb_csr_addr),
                .op_i          (wb_funct3_q[1:0]),
                .wdata_i       (wb_result_q),
                .wr_en_i       (wb_csr_wr),
                .rdata_o       (hpm_rdata),
                .ev_mem_i      (ev_mem),
                .ev_redirect_i (ex_redirect),
                .ev_md_i       (ev_md),
                .ev_sleep_i    (ev_sleep)
            );
        end else begin : g_no_hpm
            assign hpm_rdata = 32'h0;
        end
    endgenerate

    // ---- WFI sleep (same as rv32_core) ------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            sleep_q <= 1'b0;
        else if (wb_wfi & ~csr_irq_pending)
            sleep_q <= 1'b1;
        else if (csr_irq_pending)
            sleep_q <= 1'b0;
    end

    // ---- Register write ---------------------------------------------------------------
    wire [31:0] wb_nonload_data = wb_csr_q ? (csr_rdata | hpm_rdata) : wb_result_q;
    assign wb_rd_data = wb_load_q ? wb_load_data : wb_nonload_data;
    assign wb_rf_we   = wb_commit & wb_rd_we_q;

endmodule

`default_nettype wire
