// APB3 interface between the UVM agent and accel_apb.
interface apb_if (input logic clk, input logic rst_n);
    logic        psel, penable, pwrite;
    logic [11:0] paddr;
    logic [31:0] pwdata, prdata;
    logic        pready, pslverr, irq;
endinterface
