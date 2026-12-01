// crc32_apb.v - CRC-32 unit, APB3 slave (V2-22). Same CRC as zlib and the bootloader
// (reflected polynomial 0xEDB88320, start value 0xFFFFFFFF, result inverted).
// Base: 0x2000_8000 (4 KB window). Word access only, other addresses -> PSLVERR.
//   0x00 CTRL    WO  bit0 = 1 restarts the CRC
//   0x04 DATA_W  WO  adds 4 bytes, byte [7:0] first
//   0x08 DATA_B  WO  adds byte [7:0]
//   0x0C RESULT  RO  CRC of the bytes added since the last restart, a write -> PSLVERR
// Write only registers read 0. Each write is done in one cycle.
`timescale 1ns/1ps
module crc32_apb (
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR
);
    // 8 bit-serial steps, unrolled by synthesis into an XOR tree
    function [31:0] add_byte(input [31:0] c, input [7:0] b);
        reg [31:0] r;
        integer i;
        begin
            r = c ^ {24'd0, b};
            for (i = 0; i < 8; i = i + 1)
                r = (r >> 1) ^ (32'hEDB88320 & {32{r[0]}});
            add_byte = r;
        end
    endfunction

    reg [31:0] state;

    wire [9:0] widx    = PADDR[11:2];
    wire       addr_ok = (PADDR[1:0] == 2'b00) && (widx <= 10'd3);
    wire       access  = PSEL & PENABLE;
    wire       ro_wr   = access & PWRITE & (widx == 10'd3);
    wire       wr_ok   = access & PWRITE & addr_ok & ~ro_wr;

    assign PREADY  = 1'b1;
    assign PSLVERR = access & (~addr_ok | ro_wr);

    wire [31:0] byte0 = add_byte(state, PWDATA[7:0]);
    wire [31:0] word  = add_byte(add_byte(add_byte(byte0, PWDATA[15:8]), PWDATA[23:16]),
                                 PWDATA[31:24]);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn)                          state <= 32'hFFFF_FFFF;
        else if (wr_ok && widx == 10'd0) begin
            if (PWDATA[0])                     state <= 32'hFFFF_FFFF;
        end
        else if (wr_ok && widx == 10'd1)       state <= word;
        else if (wr_ok && widx == 10'd2)       state <= byte0;
    end

    assign PRDATA = (addr_ok && widx == 10'd3) ? ~state : 32'd0;
endmodule
