`timescale 1ns/1ps
// Top of the UVM testbench for accel_apb.
module tb_top;
    import uvm_pkg::*;
    import accel_uvm_pkg::*;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    always #5 clk = ~clk;
    initial begin
        repeat (5) @(posedge clk);
        rst_n <= 1'b1;
    end

    apb_if apb (clk, rst_n);

    accel_apb dut (
        .pclk (clk), .presetn (rst_n),
        .psel (apb.psel), .penable (apb.penable), .pwrite (apb.pwrite), .paddr (apb.paddr),
        .pwdata (apb.pwdata), .prdata (apb.prdata), .pready (apb.pready),
        .pslverr (apb.pslverr), .irq (apb.irq)
    );

    // APB3 protocol: the access phase follows a setup phase with stable address and control.
    property p_access_after_setup;
        @(posedge clk) disable iff (!rst_n)
        $rose(apb.penable) |-> apb.psel && $past(apb.psel) && $stable(apb.paddr)
                               && $stable(apb.pwrite);
    endproperty
    a_access_after_setup: assert property (p_access_after_setup);

    // PSLVERR is only allowed in the access phase.
    property p_slverr_in_access;
        @(posedge clk) disable iff (!rst_n) apb.pslverr |-> apb.psel && apb.penable;
    endproperty
    a_slverr_in_access: assert property (p_slverr_in_access);

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "*", "vif", apb);
        run_test();
    end
endmodule
