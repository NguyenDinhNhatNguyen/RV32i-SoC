// soc_sva.sv - assertions on soc_top, attached with bind, so no RTL file changes.
// Built into tb_soc by scripts/soc_cov.sh (make cov-soc). Docs: docs/verification/regression.md.
//
// Six checkers: sys_bus (protocol rules of docs/spec/core.md section 5.1), apb_bridge (APB3),
// rv32_core, dma_apb, sysctrl_apb and uart_fifo. A violation prints a line "FAIL: SVA <name>",
// which fails the run. The message starts with a newline because the UART monitor of tb_soc
// may have left a partial line. Each c_* cover counts how often the situation that its
// assertion checks really happened, so an assertion that never triggered is visible in the
// summary.
`timescale 1ns/1ps
`default_nettype none

`define SOC_SVA(NAME, PROP) \
    a_``NAME: assert property (@(posedge clk) disable iff (!rst_n) PROP) \
        else $display("\nFAIL: SVA %m at %0t", $time);
`define SOC_COV(NAME, EXPR) \
    c_``NAME: cover property (@(posedge clk) disable iff (!rst_n) EXPR);

// ------------------------------------------------------------------ sys_bus
// The checker keeps its own record of the waiting request, it does not read pend_q.
module sva_sys_bus #(parameter N = 1) (
    input wire            clk, rst_n,
    input wire [N-1:0]    m_req_valid, m_req_ready, m_we, m_rsp_valid, m_rsp_err,
    input wire [N*32-1:0] m_addr, m_wdata,
    input wire [N*4-1:0]  m_be,
    input wire [31:0]     m_rsp_rdata,
    input wire [3:0]      slv_valid,
    input wire [68:0]     slv_req       // Address, we, be and wdata on the slave side
);
    wire [N-1:0] acc = m_req_valid & m_req_ready;
    wire         rsp = |m_rsp_valid;
    reg          busy;                  // One request accepted, no response yet
    reg  [N-1:0] owner;                 // Master of that request
    reg  [7:0]   age;                   // Cycles it has waited

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy  <= 1'b0;
            owner <= {N{1'b0}};
            age   <= 8'd0;
        end else begin
            busy <= (|acc) | (busy & ~rsp);
            if (|acc) owner <= acc;
            age  <= (|acc) ? 8'd0 : (busy && age != 8'hFF) ? age + 8'd1 : age;
        end
    end

    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_m
            // Rule 1: a request in a wait state stays and does not change
            `SOC_SVA(req_stable, m_req_valid[i] && !m_req_ready[i] |=>
                m_req_valid[i] && $stable(m_addr[i*32 +: 32]) && $stable(m_we[i]) &&
                $stable(m_be[i*4 +: 4]) && (!m_we[i] || $stable(m_wdata[i*32 +: 32])))
            `SOC_COV(req_stable, m_req_valid[i] && !m_req_ready[i])
        end
    endgenerate

    // At most one master is accepted, one slave selected, one master answered
    `SOC_SVA(onehot, $onehot0(m_req_ready & m_req_valid) && $onehot0(slv_valid) &&
                     $onehot0(m_rsp_valid))
    `SOC_COV(onehot, $countones(m_req_valid) > 1)
    // A slave in a wait state keeps seeing the same request, even with two masters
    `SOC_SVA(slave_stable, (|slv_valid) && acc == 0 |=> $stable(slv_valid) && $stable(slv_req))
    `SOC_COV(slave_stable, (|slv_valid) && acc == 0)
    // Rule 2: a response needs a waiting request and goes to the master that asked
    `SOC_SVA(rsp_owner, rsp |-> busy && m_rsp_valid == owner)
    `SOC_COV(rsp_owner, rsp)
    // Rule 3: a new request is accepted only when nothing waits or in the response cycle
    `SOC_SVA(one_pending, (|acc) && busy |-> rsp)
    `SOC_COV(one_pending, (|acc) && busy)
    // Rule 4: err only with rsp_valid, and then rdata = 0
    `SOC_SVA(err_rdata, (m_rsp_err & ~m_rsp_valid) == 0 && (!(|m_rsp_err) || m_rsp_rdata == 0))
    `SOC_COV(err_rdata, |m_rsp_err)
    // Every accepted request is answered (no slave of this SoC needs 200 cycles)
    `SOC_SVA(rsp_bound, busy |-> age < 8'd200)
    `SOC_COV(rsp_bound, busy && age > 8'd1)
endmodule

bind sys_bus sva_sys_bus #(.N(N_MASTER)) u_sva (
    .clk(clk), .rst_n(rst_n),
    .m_req_valid(m_req_valid), .m_req_ready(m_req_ready), .m_we(m_we),
    .m_rsp_valid(m_rsp_valid), .m_rsp_err(m_rsp_err), .m_addr(m_addr), .m_wdata(m_wdata),
    .m_be(m_be), .m_rsp_rdata(m_rsp_rdata),
    .slv_valid({imem1_req_valid, apb_req_valid, dmem_req_valid, imem_req_valid}),
    .slv_req({s_addr, s_we, s_be, s_wdata})
);

// ------------------------------------------------------------------ apb_bridge (APB3)
module sva_apb #(parameter NS = 1, parameter [NS-1:0] EN = {NS{1'b1}}) (
    input wire          clk, rst_n,
    input wire [NS-1:0] psel, pready,
    input wire          penable, pwrite,
    input wire [11:0]   paddr,
    input wire [31:0]   pwdata,
    input wire          rsp_valid
);
    wire setup  = (|psel) & ~penable;
    wire access = (|psel) & penable;
    wire ready  = |(psel & pready);

    `SOC_SVA(psel_legal, $onehot0(psel) && (psel & ~EN) == 0 && (!penable || |psel))
    `SOC_COV(psel_legal, |psel)
    // SETUP lasts one cycle, then ACCESS with the same transfer
    `SOC_SVA(setup_access, setup |=> penable && $stable(psel) && $stable(paddr) &&
                           $stable(pwrite) && $stable(pwdata))
    `SOC_COV(setup_access, setup)
    // Wait state: everything is held
    `SOC_SVA(wait_stable, access && !ready |=> penable && $stable(psel) && $stable(paddr) &&
                          $stable(pwrite) && $stable(pwdata))
    `SOC_COV(wait_stable, access && !ready)
    // The transfer ends with PREADY and gives one response
    `SOC_SVA(access_end, access && ready |=> !penable && psel == 0 && rsp_valid)
    `SOC_COV(access_end, access && ready)
endmodule

bind apb_bridge sva_apb #(.NS($bits(psel)), .EN(APB_EN)) u_sva (
    .clk(clk), .rst_n(rst_n), .psel(psel), .pready(pready), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .rsp_valid(rsp_valid)
);

// ------------------------------------------------------------------ rv32_core
module sva_core (
    input wire        clk, rst_n,
    input wire        if_req, if_gnt,
    input wire [31:0] if_addr,
    input wire        d_valid,
    input wire [31:0] d_addr,
    input wire [3:0]  d_be,
    input wire        rf_we,
    input wire [4:0]  rd,
    input wire        redirect,
    input wire [31:0] target
);
    `SOC_SVA(fetch_aligned, if_req |-> if_addr[1:0] == 2'b00)
    `SOC_COV(fetch_aligned, if_req)
    // Byte enables match the address: sb/lb, sh/lh on 2 bytes, sw/lw on 4 bytes
    `SOC_SVA(data_be, d_valid |-> (d_be == 4'hF && d_addr[1:0] == 2'b00) ||
                                  (d_be == 4'h3 << d_addr[1:0] && !d_addr[0]) ||
                                  (d_be == 4'h1 << d_addr[1:0]))
    `SOC_COV(data_be, d_valid && d_be != 4'hF)
    `SOC_SVA(no_write_x0, rf_we |-> rd != 5'd0)
    `SOC_COV(no_write_x0, rf_we)
    // After a trap, MRET, FENCE.I or WFI the next fetch address is the target
    `SOC_SVA(redirect_pc, redirect |=> if_addr == $past(target))
    `SOC_COV(redirect_pc, redirect)
endmodule

bind rv32_core sva_core u_sva (
    .clk(clk), .rst_n(rst_n), .if_req(if_req_o), .if_gnt(if_gnt_i), .if_addr(if_addr_o),
    .d_valid(d_req_valid_o), .d_addr(d_addr_o), .d_be(d_be_o), .rf_we(wb_rf_we),
    .rd(wb_rd_q), .redirect(wb_redirect), .target(wb_target)
);

// ------------------------------------------------------------------ dma_apb
module sva_dma (
    input wire        clk, rst_n,
    input wire        busy, done, err,
    input wire        rsp_valid, rsp_err,
    input wire [29:0] src, dst,
    input wire [15:0] len
);
    // A bus error stops the transfer and sets DONE and ERR
    `SOC_SVA(err_stops, busy && rsp_valid && rsp_err |=> !busy && done && err)
    `SOC_COV(err_stops, busy && rsp_valid && rsp_err)
    // SRC, DST and LEN do not change while the DMA runs
    `SOC_SVA(cfg_locked, busy |=> $stable(src) && $stable(dst) && $stable(len))
    `SOC_COV(cfg_locked, busy)
    // A transfer that ends always reports DONE
    `SOC_SVA(end_done, $fell(busy) |-> done)
    `SOC_COV(end_done, $fell(busy))
endmodule

bind dma_apb sva_dma u_sva (
    .clk(PCLK), .rst_n(PRESETn), .busy(busy), .done(done), .err(err),
    .rsp_valid(m_rsp_valid), .rsp_err(m_rsp_err), .src(src), .dst(dst), .len(len)
);

// ------------------------------------------------------------------ sysctrl_apb
module sva_sysctrl (
    input wire clk, rst_n, por_rst_n,
    input wire lock, timeout, rst_en, fire, wdt_rst_n
);
    // BOOT_LOCK stays set until reset
    `SOC_SVA(lock_sticky, lock |=> lock)
    `SOC_COV(lock_sticky, lock)
    // The watchdog resets only on the second expiry and only with RST_EN
    `SOC_SVA(fire_cause, $rose(fire) |-> $past(timeout) && $past(rst_en))
    `SOC_COV(fire_cause, $rose(fire))
    // The reset request comes one cycle after fire. Pin reset domain, because PRESETn itself
    // falls during the watchdog reset.
    a_fire_reset: assert property (@(posedge clk) disable iff (!por_rst_n) fire |=> !wdt_rst_n)
        else $display("\nFAIL: SVA %m at %0t", $time);
    c_fire_reset: cover property (@(posedge clk) disable iff (!por_rst_n) fire);
endmodule

bind sysctrl_apb sva_sysctrl u_sva (
    .clk(PCLK), .rst_n(PRESETn), .por_rst_n(POR_RESETn), .lock(lock_q), .timeout(timeout_q),
    .rst_en(rst_en_q), .fire(fire_q), .wdt_rst_n(wdt_rst_n)
);

// ------------------------------------------------------------------ uart_fifo
module sva_fifo #(parameter AW = 3) (
    input wire        clk, rst_n, push, pop, full, empty,
    input wire [AW:0] wptr, rptr
);
    wire [AW:0] level = wptr - rptr;

    `SOC_SVA(level, level <= (1 << AW) && full == (level == (1 << AW)) && empty == (level == 0))
    `SOC_COV(level, full)
    // A push when full and a pop when empty are ignored
    `SOC_SVA(no_overflow, push && full |=> $stable(wptr))
    `SOC_COV(no_overflow, push && full)
    `SOC_SVA(no_underflow, pop && empty |=> $stable(rptr))
    `SOC_COV(no_underflow, pop && empty)
endmodule

bind uart_fifo sva_fifo #(.AW(AW)) u_sva (
    .clk(clk), .rst_n(rst_n), .push(push), .pop(pop), .full(full), .empty(empty),
    .wptr(wptr), .rptr(rptr)
);

`undef SOC_SVA
`undef SOC_COV
`default_nettype wire
