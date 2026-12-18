`timescale 1ns/1ps
// Independent oracle for the 4 KiB word-access APB window. The default
// configuration of accel_wrapper is a 4 x 4 array with 8-bit operands.
// Repeat GET/PUT on every aligned word. No change to the existing UVM scoreboard.
module tb_accel_decode;
    logic clk = 0, rst_n = 0, sel = 0, en = 0, wr = 0;
    logic [11:0] addr = 0;
    logic [31:0] data = 0;
    wire [31:0] rd;
    wire ready, err, irq;
    integer read_miss=0, write_miss=0, checked=0, ctrl_errors=0;
    always #5 clk = ~clk;
    accel_apb dut (.pclk(clk), .presetn(rst_n), .psel(sel), .penable(en),
                   .pwrite(wr), .paddr(addr), .pwdata(data), .prdata(rd),
                   .pready(ready), .pslverr(err), .irq(irq));

    function automatic logic allow_word(input logic [11:0] off, input logic is_write);
        // Same INFO access semantics as accel_uvm_pkg. Writes have no effect.
        allow_word = (off == 'h000 || off == 'h004 || off == 'h008 ||
                      (off >= 'h100 && off <= 'h10c) ||
                      (off >= 'h200 && off <= 'h20c) ||
                      (!is_write && off >= 'h300 && off <= 'h33c));
    endfunction
    task automatic check_word(input logic [11:0] off, input logic is_write);
        logic allowed;
        begin
            allowed = allow_word(off, is_write);
            @(negedge clk);
            sel=1; en=0; wr=is_write; addr=off;
            data=(off == 0) ? 0 : (32'had370000 | {20'b0,off});
            #1;
            if (err !== 0 || dut.u_wrap.s_valid !== 0) $fatal(1,"SETUP leak %03h",off);
            @(negedge clk); en=1; #1;
            if (ready !== 1) $fatal(1,"PREADY at %03h",off);
            if (err !== !allowed) begin
                if (is_write) write_miss++; else read_miss++;
                $display("MISMATCH offset=0x%03h wr=%0b expected_err=%0b got=%0b",off,is_write,!allowed,err);
            end
            if (dut.u_wrap.s_valid !== allowed) ctrl_errors++;
            if (!is_write && off == 'h008 && rd !== 32'h0408140a) $fatal(1,"INFO mismatch");
            checked++;
            @(negedge clk); sel=0; en=0; #1;
            if (err !== 0 || dut.u_wrap.s_valid !== 0) $fatal(1,"IDLE leak %03h",off);
        end
    endtask
    initial begin
        repeat (4) @(negedge clk);
        rst_n=1;
        for (int n=0; n<1024; n++) check_word({n[9:0],2'b00},0);
        for (int n=0; n<1024; n++) check_word({n[9:0],2'b00},1);
        $display("RESULT transfers=%0d read_mismatch=%0d write_mismatch=%0d wrapper_valid_mismatch=%0d",
                 checked,read_miss,write_miss,ctrl_errors);
        if (checked!=2048 || read_miss!=0 || write_miss!=0 || ctrl_errors!=0) begin
            $display("FAIL: APB decode");
            $finish;
        end else begin
            $display("PASS: APB decode");
            $finish;
        end
    end
endmodule
