// gpio_apb.v - GPIO APB3 slave (RTL-04), W <= 32
// Base: 0x2000_2000 (4 KB window). Word access only, other addresses -> PSLVERR.
//   0x00 DATA_OUT  RW  Value driven on the pins, reset 0
//   0x04 DATA_IN   RO  Pin values (through a 2-flop synchronizer), a write -> PSLVERR
//   0x08 DIR       RW  1 = output, 0 = input, reset 0
// With ENABLE_IRQ = 1 only (V2-22), otherwise these offsets -> PSLVERR and irq stays 0:
//   0x0C IRQ_EN     RW    Bit = 1 lets the pin raise irq, reset 0
//   0x10 IRQ_STATUS RW1C  Set by a rising edge of the synchronized pin, write 1 clears
// irq (level) = |(IRQ_STATUS & IRQ_EN). An edge wins over a clear in the same cycle. A pin that
// is already high at reset sets its bit, so software clears IRQ_STATUS before enabling.
// No internal tri-state: gpio_o / gpio_oe / gpio_i are separate, pads are added at top level.
`timescale 1ns/1ps
module gpio_apb #(
    parameter W          = 32,
    parameter ENABLE_IRQ = 0
) (
    input  wire         PCLK,
    input  wire         PRESETn,
    input  wire         PSEL,
    input  wire         PENABLE,
    input  wire         PWRITE,
    input  wire [11:0]  PADDR,
    input  wire [31:0]  PWDATA,
    output reg  [31:0]  PRDATA,
    output wire         PREADY,
    output wire         PSLVERR,
    input  wire [W-1:0] gpio_i,
    output wire [W-1:0] gpio_o,
    output wire [W-1:0] gpio_oe,
    output wire         irq
);
    reg [W-1:0] data_out;
    reg [W-1:0] dir;
    reg [W-1:0] in_s1;
    reg [W-1:0] in_s2;

    wire [31:0] data_out_ext = data_out;
    wire [31:0] dir_ext      = dir;
    wire [31:0] data_in_ext  = in_s2;

    wire [9:0] widx    = PADDR[11:2];
    wire       addr_ok = (PADDR[1:0] == 2'b00) &&
                         (widx <= ((ENABLE_IRQ != 0) ? 10'd4 : 10'd2));
    wire       access  = PSEL & PENABLE;
    wire       ro_wr   = access & PWRITE & (widx == 10'd1);
    wire       wr_ok   = access & PWRITE & addr_ok & ~ro_wr;

    assign PREADY  = 1'b1;
    assign PSLVERR = access & (~addr_ok | ro_wr);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            data_out <= {W{1'b0}};
            dir      <= {W{1'b0}};
            in_s1    <= {W{1'b0}};
            in_s2    <= {W{1'b0}};
        end else begin
            in_s1 <= gpio_i;
            in_s2 <= in_s1;
            if (wr_ok && widx == 10'd0) data_out <= PWDATA[W-1:0];
            if (wr_ok && widx == 10'd2) dir      <= PWDATA[W-1:0];
        end
    end

    assign gpio_o  = data_out;
    assign gpio_oe = dir;

    wire [31:0] irq_en_ext;
    wire [31:0] irq_st_ext;

    generate
        if (ENABLE_IRQ != 0) begin : g_irq
            reg [W-1:0] irq_en;
            reg [W-1:0] irq_st;
            reg [W-1:0] in_s3;
            wire [W-1:0] clr = (wr_ok && widx == 10'd4) ? PWDATA[W-1:0] : {W{1'b0}};

            always @(posedge PCLK or negedge PRESETn) begin
                if (!PRESETn) begin
                    irq_en <= {W{1'b0}};
                    irq_st <= {W{1'b0}};
                    in_s3  <= {W{1'b0}};
                end else begin
                    in_s3  <= in_s2;
                    irq_st <= (irq_st & ~clr) | (in_s2 & ~in_s3);
                    if (wr_ok && widx == 10'd3) irq_en <= PWDATA[W-1:0];
                end
            end

            assign irq        = |(irq_st & irq_en);
            assign irq_en_ext = irq_en;
            assign irq_st_ext = irq_st;
        end else begin : g_no_irq
            assign irq        = 1'b0;
            assign irq_en_ext = 32'd0;
            assign irq_st_ext = 32'd0;
        end
    endgenerate

    always @(*) begin
        case (widx)
            10'd0:   PRDATA = data_out_ext;
            10'd1:   PRDATA = data_in_ext;
            10'd2:   PRDATA = dir_ext;
            10'd3:   PRDATA = irq_en_ext;
            10'd4:   PRDATA = irq_st_ext;
            default: PRDATA = 32'd0;
        endcase
    end
endmodule
