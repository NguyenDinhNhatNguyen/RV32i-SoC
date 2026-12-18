`timescale 1ns/1ps
// Assertions on the inside of the accelerator, bound without changing the RTL.
module accel_wrapper_sva (
    input logic         clk, rst_n, start, busy, done, irq_en, irq, keep_q, wr_status, core_busy,
    input logic [1:0]   state,
    input logic [31:0]  s_wdata,
    input logic [127:0] abuf, bbuf
);
    default clocking cb @(posedge clk); endclocking
    default disable iff (!rst_n);

    // 1 CLR and 10 RUN cycles, then DONE
    a_busy_length:   assert property (start |=> busy [*11] ##1 (!busy && done));
    a_busy_by_start: assert property ($rose(busy) |-> $past(start));
    a_core_busy:     assert property (core_busy == (state == 2'd2));
    a_irq_value:     assert property (irq == (done && irq_en));
    a_no_irq_busy:   assert property (busy |-> !irq && !done);
    a_buf_locked:    assert property (busy |=> $stable(abuf) && $stable(bbuf));
    a_ctrl_locked:   assert property (busy |=> $stable(irq_en) && $stable(keep_q));
    a_done_set:      assert property ($rose(done) |-> $past(busy));
    a_done_clear:    assert property (wr_status && s_wdata[1] && !busy |=> !done);
    c_irq:           cover property ($rose(irq));
    c_keep_run:      cover property (busy && keep_q);
endmodule

module accel_apb_sva (
    input logic        pclk, presetn, psel, penable, pready, pslverr, s_valid,
    input logic        done, irq_en, busy,
    input logic [127:0] abuf, bbuf
);
    default clocking cb @(posedge pclk); endclocking
    default disable iff (!presetn);

    // A transfer that returns an error never reaches the wrapper
    a_err_blocked:   assert property (pslverr |-> !s_valid);
    a_err_no_effect: assert property (pslverr && !busy |=> $stable(abuf) && $stable(bbuf)
                                      && $stable(done) && $stable(irq_en) && !busy);
    a_no_wait:       assert property (psel && penable |-> pready);
    c_err_busy:      cover property (pslverr && busy);
endmodule
