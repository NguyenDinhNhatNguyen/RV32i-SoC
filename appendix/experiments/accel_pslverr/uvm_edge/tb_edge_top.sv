`timescale 1ns/1ps
// Top of the edge-case tests for accel_apb.
module tb_edge_top;
    import uvm_pkg::*;
    import accel_uvm_pkg::*;
    import accel_edge_pkg::*;

    logic clk = 1'b0;
    logic por_n = 1'b0;
    wire  rst_n;
    always #5 clk = ~clk;
    initial begin
        repeat (5) @(posedge clk);
        por_n <= 1'b1;
    end

    rst_if rif (clk);
    assign rst_n = por_n & ~rif.req;
    apb_if apb (clk, rst_n);

    accel_apb dut (
        .pclk (clk), .presetn (rst_n),
        .psel (apb.psel), .penable (apb.penable), .pwrite (apb.pwrite), .paddr (apb.paddr),
        .pwdata (apb.pwdata), .prdata (apb.prdata), .pready (apb.pready),
        .pslverr (apb.pslverr), .irq (apb.irq)
    );

    bind accel_wrapper accel_wrapper_sva u_sva (.*);
    bind accel_apb accel_apb_sva u_sva (
        .pclk, .presetn, .psel, .penable, .pready, .pslverr, .s_valid(u_wrap.s_valid),
        .done(u_wrap.done), .irq_en(u_wrap.irq_en), .busy(u_wrap.busy),
        .abuf(u_wrap.abuf), .bbuf(u_wrap.bbuf)
    );

    initial begin
        if ($test$plusargs("VCD")) begin
            $dumpfile("wave.vcd");
            $dumpvars(1, dut);
            $dumpvars(1, dut.u_wrap);
        end
        uvm_config_db#(virtual apb_if)::set(null, "*", "vif", apb);
        uvm_config_db#(virtual rst_if)::set(null, "*", "rif", rif);
        run_test();
    end
endmodule
