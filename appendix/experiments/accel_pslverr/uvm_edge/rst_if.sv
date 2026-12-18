`timescale 1ns/1ps
// Reset request from a sequence. The top ANDs it with the power-on reset.
interface rst_if (input logic clk);
    logic req = 1'b0;

    // Asynchronous reset, k cycles after the current clock edge
    task pulse(input int k);
        repeat (k) @(posedge clk);
        #3 req = 1'b1;
        repeat (2) @(posedge clk);
        #3 req = 1'b0;
        @(posedge clk);
    endtask
endinterface
