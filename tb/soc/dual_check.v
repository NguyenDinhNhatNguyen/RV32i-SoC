`timescale 1ns/1ps
// dual_check.v - scoreboard of the two-core soc_top, a second simulation root next to tb_soc.v
// (iverilog -s tb_soc -s dual_check, only with CORE1=1). It reads soc_top by hierarchical
// reference and keeps its own record of every bus request, so it does not trust the state of
// sys_bus. A broken rule prints "FAIL: dual_check <rule>", which fails the run (soc_run.sh).
// Docs: docs/dual_core.md section 4.
//
// Rules:
//   grant      at most one master gets ready, and only a master with valid = 1
//   pending    at most one request waits on the bus, a new one enters in the response cycle
//   owner      a response needs a waiting request and goes to the master that was accepted
//   stable     a master in a wait state keeps its request (a reset of core 1 may drop it)
//   c1_reset   core 1 asks for nothing while CORE1_CTRL.RUN = 0 holds it in reset
//   orphan     no request of the previous run of core 1 waits when core 1 leaves reset
//   fair       a waiting master sees at most 2 requests of the other masters accepted first
//   mutex      the lock bits of smp_apb follow a separate model, a read of 0 takes a free lock
//   macro      the fetch port never gets a grant in a cycle in which the bus uses that macro
//   bound      every accepted request is answered within 200 cycles
//
// At $finish one "DUAL" line gives the counters: requests and longest wait (cycles until the
// request is accepted) of each master, cycles with two fetches at once, requests of core 1 that
// were still waiting when RUN went to 0, and the state of core 1 in cycles.
//
// Plusargs for the negative tests (make neg-dual), each one must make the run fail:
//   +neg=hold    core 1 stays in reset although RUN = 1
//   +neg=mbox    bit 0 of mailbox 0 is stuck at 0
//   +neg=owner   sys_bus forgets the owner of a request and answers core 0 instead
module dual_check;
    localparam NM = 4;

    wire          clk    = tb_soc.clk;
    wire          rst_n  = tb_soc.dut.rst_n_sync;
    wire          c1_rst = tb_soc.dut.g_core1.c1_rst_n_q;
    wire [NM-1:0] v      = tb_soc.dut.m_req_valid;
    wire [NM-1:0] r      = tb_soc.dut.m_req_ready;
    wire [NM-1:0] we     = tb_soc.dut.m_we;
    wire [NM-1:0] rv     = tb_soc.dut.m_rsp_valid;
    wire [NM*32-1:0] addr  = tb_soc.dut.m_addr;
    wire [NM*32-1:0] wdata = tb_soc.dut.m_wdata;
    wire [NM*4-1:0]  be    = tb_soc.dut.m_be;
    wire [NM-1:0] acc = v & r;

    integer n_fail = 0;
    task bad(input [8*48-1:0] why);
        begin
            n_fail = n_fail + 1;
            if (n_fail <= 10)
                $display("\nFAIL: dual_check %0s at %0t ns", why, $time);
        end
    endtask

    // ---------------------------------------------------------- bus
    reg           busy = 1'b0;
    reg  [1:0]    own  = 2'd0;
    integer       age  = 0;
    reg           c1_rst_d = 1'b0;
    reg  [NM-1:0] stall_d = {NM{1'b0}};
    reg  [NM*69-1:0] pay_d;
    reg  [NM*69-1:0] pay;
    integer n_acc [0:NM-1];
    integer wait_c [0:NM-1];            // Cycles the current request has waited
    integer wait_o [0:NM-1];            // Requests of other masters accepted meanwhile
    integer max_w [0:NM-1];
    integer max_o [0:NM-1];
    integer n_drain = 0;
    integer n_start = 0;
    integer n_par = 0;
    integer n_c1_rst = 0, n_c1_slp = 0, n_c1_run = 0, n_both = 0;
    integer ir0 = 0, ir1 = 0;
    integer i, n_a;

    initial for (i = 0; i < NM; i = i + 1) begin
        n_acc[i] = 0; wait_c[i] = 0; wait_o[i] = 0; max_w[i] = 0; max_o[i] = 0;
    end

    always @(*)
        for (i = 0; i < NM; i = i + 1)
            pay[i*69 +: 69] = {we[i], be[i*4 +: 4], addr[i*32 +: 32],
                               we[i] ? wdata[i*32 +: 32] : 32'h0};

    integer m;
    always @(posedge clk) begin
        if (!rst_n) begin
            busy     <= 1'b0;
            age      <= 0;
            c1_rst_d <= 1'b0;
            stall_d  <= {NM{1'b0}};
            for (m = 0; m < NM; m = m + 1) begin
                wait_c[m] = 0;
                wait_o[m] = 0;
            end
        end else if (tb_soc.running) begin
            n_a = 0;
            for (m = 0; m < NM; m = m + 1) n_a = n_a + acc[m];
            if (n_a > 1 || (r & ~v) != 0) bad("grant");
            if ((^v) === 1'bx || (^r) === 1'bx || (^rv) === 1'bx) bad("grant: X on the bus");
            if (n_a != 0 && busy && rv == 0) bad("pending");
            if (rv != 0 && (!busy || rv != (4'b0001 << own))) bad("owner");
            if (busy && rv == 0 && age > 200) bad("bound");
            if (!c1_rst && v[2]) bad("c1_reset");
            if (c1_rst && !c1_rst_d) begin
                n_start = n_start + 1;
                if (busy && own == 2'd2) bad("orphan");
            end
            if (!c1_rst && c1_rst_d && busy && own == 2'd2) n_drain = n_drain + 1;

            for (m = 0; m < NM; m = m + 1) begin
                if (stall_d[m] && !(m == 2 && !c1_rst) &&
                    (!v[m] || pay[m*69 +: 69] !== pay_d[m*69 +: 69])) bad("stable");
                if (acc[m]) begin
                    n_acc[m] = n_acc[m] + 1;
                    if (wait_c[m] > max_w[m]) max_w[m] = wait_c[m];
                    if (wait_o[m] > max_o[m]) max_o[m] = wait_o[m];
                    if (wait_o[m] > 2) bad("fair");
                    wait_c[m] = 0;
                    wait_o[m] = 0;
                end else if (v[m]) begin
                    wait_c[m] = wait_c[m] + 1;
                    if (n_a != 0) wait_o[m] = wait_o[m] + 1;
                end else begin
                    wait_c[m] = 0;
                    wait_o[m] = 0;
                end
            end

            busy     <= (n_a != 0) | (busy & (rv == 0));
            age      <= (n_a != 0) ? 0 : age + 1;
            if (acc[0]) own <= 2'd0;
            if (acc[1]) own <= 2'd1;
            if (acc[2]) own <= 2'd2;
            if (acc[3]) own <= 2'd3;
            c1_rst_d <= c1_rst;
            stall_d  <= v & ~r;
            pay_d    <= pay;

            // Activity of core 1 and instructions of both cores (the same window as tb_soc)
            if (!c1_rst) n_c1_rst = n_c1_rst + 1;
            else if (tb_soc.dut.g_core1.c1_sleep) n_c1_slp = n_c1_slp + 1;
            else n_c1_run = n_c1_run + 1;
            if (c1_rst && !tb_soc.dut.g_core1.c1_sleep && !tb_soc.dut.core_sleep)
                n_both = n_both + 1;
            if (tb_soc.dut.u_core.wb_retire && !tb_soc.dut.u_core.wb_trap) ir0 = ir0 + 1;
            if (c1_rst && tb_soc.dut.g_core1.u_core1.wb_retire &&
                !tb_soc.dut.g_core1.u_core1.wb_trap) ir1 = ir1 + 1;
        end
    end

    // ---------------------------------------------------------- macros
    wire f0 = tb_soc.dut.if_req & tb_soc.dut.if_gnt & tb_soc.dut.u_imem.f_imem;
    wire f1 = tb_soc.dut.g_core1.c1_if_req & tb_soc.dut.g_core1.c1_if_gnt &
              tb_soc.dut.g_core1.u_core1_imem.f_imem;
    always @(posedge clk)
        if (rst_n && tb_soc.running) begin
            if (f0 && tb_soc.dut.imem_v) bad("macro: IMEM0");
            if (f1 && tb_soc.dut.imem1_v) bad("macro: IMEM1");
            if (f0 && f1) n_par = n_par + 1;
        end

    // ---------------------------------------------------------- spinlocks
    wire        s_acc = tb_soc.dut.g_core1.u_smp.PSEL & tb_soc.dut.g_core1.u_smp.PENABLE;
    wire        s_wr  = tb_soc.dut.g_core1.u_smp.PWRITE;
    wire [11:0] s_ad  = tb_soc.dut.g_core1.u_smp.PADDR;
    wire [31:0] s_wd  = tb_soc.dut.g_core1.u_smp.PWDATA;
    wire [31:0] s_rd  = tb_soc.dut.g_core1.u_smp.PRDATA;
    reg  [7:0]  lock_m = 8'h00;
    integer     n_lock = 0, n_busy = 0;
    always @(posedge clk)
        if (!rst_n)
            lock_m <= 8'h00;
        else if (tb_soc.running && s_acc && s_ad < 12'h020 && s_ad[1:0] == 2'b00) begin
            if (s_wr)
                lock_m[s_ad[4:2]] <= s_wd[0];
            else begin
                if (s_rd !== {31'd0, lock_m[s_ad[4:2]]}) bad("mutex");
                if (lock_m[s_ad[4:2]]) n_busy = n_busy + 1;
                else n_lock = n_lock + 1;
                lock_m[s_ad[4:2]] <= 1'b1;
            end
        end

    // ---------------------------------------------------------- negative tests
    reg [8*8-1:0] neg;
    initial if ($value$plusargs("neg=%s", neg)) begin
        $display("NOTE: dual_check injects the fault %0s, this run must fail", neg);
        if (neg == "hold")
            force tb_soc.dut.g_core1.c1_rst_n_q = 1'b0;
        else if (neg == "mbox")
            force tb_soc.dut.g_core1.u_smp.mbox0_q[0] = 1'b0;
        else if (neg == "owner")
            force tb_soc.dut.u_bus.pend_mst_q = 2'd0;
        else begin
            $display("ERROR: unknown +neg=%0s", neg);
            $finish;
        end
    end

    final
        $display({"DUAL: req %0d %0d %0d, max wait %0d %0d %0d cycles, max others %0d %0d %0d, ",
                  "parallel fetch %0d, core1 starts %0d drained %0d, core1 reset %0d sleep %0d ",
                  "run %0d, both run %0d, locks %0d busy reads %0d, instret %0d %0d"},
                 n_acc[0], n_acc[1], n_acc[2], max_w[0], max_w[1], max_w[2],
                 max_o[0], max_o[1], max_o[2], n_par, n_start, n_drain,
                 n_c1_rst, n_c1_slp, n_c1_run, n_both, n_lock, n_busy, ir0, ir1);
endmodule
