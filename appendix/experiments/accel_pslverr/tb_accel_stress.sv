`timescale 1ns/1ps
// Portable APB stress test, distinct from the Questa UVM regression.
// Keep the clock and accelerator active while checking illegal and legal BUSY writes.
module tb_accel_stress;
    logic clk=0,rst_n=0,sel=0,en=0,wr=0;
    logic [11:0] addr=0;
    logic [31:0] data=0;
    wire [31:0] rd;
    wire ready,err,irq;
    always #5 clk=~clk;
    accel_apb dut (.pclk(clk), .presetn(rst_n), .psel(sel), .penable(en),
                   .pwrite(wr), .paddr(addr), .pwdata(data), .prdata(rd),
                   .pready(ready), .pslverr(err), .irq(irq));

    int signed a[0:15],b[0:15],expected[0:15];
    logic [31:0] rng,initial_seed;
    int starts=0,words=0,with_irq=0,keep_count=0;
    function automatic logic [31:0] next32(input logic [31:0] x);
        x=x^(x<<13); x=x^(x>>17); return x^(x<<5);
    endfunction
    function automatic int signed signed_byte(input logic [7:0] v);
        return $signed({{24{v[7]}},v});
    endfunction
    function automatic int signed bound(input int n);
        case(n)
            0:return -128;
            1:return -1;
            2:return 0;
            3:return 1;
            default:return 127;
        endcase
    endfunction
    task automatic bus(input logic w, input logic [11:0] off, input logic [31:0] v,
                       input logic bad, output logic [31:0] q);
        @(negedge clk); sel=1;en=0;wr=w;addr=off;data=v; #1;
        if (err !== 0) $fatal(1,"error in setup at %h",off);
        @(negedge clk);en=1; #1;
        if(ready !== 1 || err !== bad) $fatal(1,"bus error at %h wr=%b",off,w);
        q=rd;
        @(posedge clk); #1; en=0;sel=0;
    endtask
    task automatic run_matrix(input logic keep, input logic enable_irq);
        logic [31:0] q,av,bv,first_a,first_b;
        int i,j,k;
        for(i=0;i<4;i++) begin
            for(k=0;k<4;k++) begin
                av[8*k+:8]=a[4*i+k][7:0]; bv[8*k+:8]=b[4*i+k][7:0];
            end
            if(i==0) begin first_a=av;first_b=bv; end
            bus(1,12'h100+12'(4*i),av,0,q);
            bus(1,12'h200+12'(4*i),bv,0,q);
        end
        for(i=0;i<4;i++) for(j=0;j<4;j++) begin
            if(!keep) expected[i*4+j]=0;
            for(k=0;k<4;k++) expected[i*4+j]+=a[i*4+k]*b[k*4+j];
        end
        bus(1,0,{29'd0,keep,enable_irq,1'b1},0,q);
        starts++;
        if(enable_irq) with_irq++;
        if(keep) keep_count++;
        bus(0,4,0,0,q);
        if(q[1:0] !== 2'b01 || irq !== 0) $fatal(1,"BUSY/DONE/IRQ");
        bus(1,12'h100,~first_a,0,q);
        bus(1,12'h200,~first_b,0,q);
        bus(1,0,{30'd0,!enable_irq,1'b1},0,q);
        bus(1,12'h110,'1,1,q);
        for(k=0;k<16;k++) begin
            bus(0,4,0,0,q);
            if(q[1:0]===2'b10) break;
        end
        if(k>=16 || irq !== enable_irq) $fatal(1,"IRQ/DONE timeout");
        bus(0,12'h100,0,0,q); if(q!==first_a) $fatal(1,"BUSY A write");
        bus(0,12'h200,0,0,q); if(q!==first_b) $fatal(1,"BUSY B write");
        bus(1,12'h300,'1,1,q);
        for(i=0;i<16;i++) begin
            bus(0,12'h300+12'(4*i),0,0,q);
            if($signed(q)!==expected[i]) $fatal(1,"matrix=%0d i=%0d got=%0d want=%0d",starts,i,$signed(q),expected[i]);
            words++;
        end
        bus(1,4,2,0,q); if(irq!==0) $fatal(1,"IRQ remained high");
        bus(0,4,0,0,q); if(q[1:0]!==0) $fatal(1,"DONE clear");
    endtask
    initial begin
        if (!$value$plusargs("SEED=%d",rng)) rng=36;
        if (rng==0) $fatal(1,"zero PRNG seed");
        initial_seed=rng;
        repeat(4) @(negedge clk);
        rst_n=1;
        for(int n=0;n<25;n++) begin
            for(int i=0;i<16;i++) begin a[i]=bound(n/5); b[i]=bound(n%5); end
            run_matrix(0,n[0]);
        end
        for(int i=0;i<16;i++) begin a[i]=(i%5==0)?1:0; b[i]=i-8; end
        run_matrix(0,1);
        for(int n=0;n<2000;n++) begin
            for(int i=0;i<16;i++) begin
                rng=next32(rng); a[i]=signed_byte(rng[7:0]); b[i]=signed_byte(rng[23:16]);
            end
            run_matrix(0,rng[31]);
        end
        for(int chain=0;chain<200;chain++) begin
            for(int step=0;step<1+chain%7;step++) begin
                for(int i=0;i<16;i++) begin
                    rng=next32(rng);
                    a[i]=signed_byte(rng[15:8]); b[i]=signed_byte(rng[31:24]);
                end
                run_matrix(step!=0,chain[0]);
            end
        end
        // Max positive sum 458752 and negative sum -455168 fit the signed 20-bit accumulator.
        for(int sign_i=0;sign_i<2;sign_i++) begin
            for(int i=0;i<16;i++) begin a[i]=-128; b[i]=(sign_i==0)?-128:127; end
            for(int step=0;step<7;step++) run_matrix(step!=0,step[0]);
        end
        $display("PASS: stress seed=%0d starts=%0d result_words=%0d IRQ_enabled=%0d ACC_KEEP=%0d",initial_seed,starts,words,with_irq,keep_count);
        $finish;
    end
endmodule
