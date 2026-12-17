// sysctrl_apb.v - System control block, APB3 slave (V2-06, tier S2)
// Base: 0x2000_7000 (APB slot 9, 4 KB window). Word access only, other addresses -> PSLVERR.
//
//   0x00 SOC_ID       RO     SOC_ID parameter. A write -> PSLVERR
//   0x04 RESET_CAUSE  R/W1C  bit0 PIN (last reset came from the rst_n pin),
//                            bit1 WDT (last reset came from the watchdog).
//                            Reset value 0x1. Only the rst_n pin clears it (POR_RESETn)
//   0x08 BOOT_LOCK    R/W1S  bit0 LOCK. Write 1 to set, a 0 is ignored, stays set until the
//                            next reset. While set, data bus writes to IMEM are dropped
//                            (soc_top masks req_we of imem_port). Reset 0, so riscv-tests
//                            (tohost, fence_i), the bootloader and DMA to IMEM are not affected
//                            unless firmware sets it
//   0x0C WDT_CTRL     RW     bit0 EN, bit1 IRQ_EN, bit2 RST_EN. Reset 0.
//                            Setting EN from 0 to 1 loads WDT_COUNT from WDT_LOAD
//   0x10 WDT_LOAD     RW     Reload value. Reset 0xFFFF_FFFF
//   0x14 WDT_KICK     W      Writing WDT_KEY (0x5A5A_A5A5) loads WDT_COUNT from WDT_LOAD,
//                            any other value is ignored. Reads 0
//   0x18 WDT_COUNT    RO     Counter, counts down by 1 each cycle while EN = 1. A write -> PSLVERR
//   0x1C WDT_STATUS   R/W1C  bit0 TIMEOUT
//   0x20 CORE1_CTRL   RW     bit0 RUN, releases the second core (tier S3). Reset 0
//
// Watchdog, two stages. Each time WDT_COUNT reaches 0 it reloads from WDT_LOAD and:
//   - TIMEOUT = 0: set TIMEOUT. irq = TIMEOUT & IRQ_EN (level)
//   - TIMEOUT = 1 (not cleared since the first stage) and RST_EN = 1: watchdog reset
//
// Watchdog reset (docs/design/soc_top_integration.md): wdt_rst_n goes low for RST_CYCLES cycles. soc_top ANDs it
// with the rst_n pin at the input of reset_sync, so every block still gets rst_n_sync (async
// assert, sync deassert) as in V1. The flops that drive wdt_rst_n and RESET_CAUSE are reset
// only by POR_RESETn (pin reset through its own reset_sync), so the watchdog reset does not
// clear them and the pulse does not cut itself short. Every other flop uses PRESETn
// (rst_n_sync) and is cleared by both reset sources.
`timescale 1ns/1ps
module sysctrl_apb #(
    parameter [31:0] SOC_ID     = 32'h0036_0200,    // Group 36, V2.0
    parameter [31:0] WDT_KEY    = 32'h5A5A_A5A5,
    parameter        RST_CYCLES = 8                 // Watchdog reset pulse width, 2..15
) (
    input  wire        PCLK,
    input  wire        PRESETn,         // System reset (rst_n_sync): pin or watchdog
    input  wire        POR_RESETn,      // Pin reset only (rst_n through its own reset_sync)
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,
    output wire        irq,             // Watchdog first stage, level
    output wire        wdt_rst_n,       // Watchdog reset request, active low, from a flop
    output wire        boot_lock,       // 1 = drop data bus writes to IMEM
    output wire        core1_run        // Tier S3, unused until the second core exists
);

    // Word index
    localparam [9:0] R_ID     = 10'd0,
                     R_CAUSE  = 10'd1,
                     R_LOCK   = 10'd2,
                     R_CTRL   = 10'd3,
                     R_LOAD   = 10'd4,
                     R_KICK   = 10'd5,
                     R_COUNT  = 10'd6,
                     R_STATUS = 10'd7,
                     R_CORE1  = 10'd8;

    wire [9:0] widx    = PADDR[11:2];
    wire       addr_ok = (PADDR[1:0] == 2'b00) && (widx <= R_CORE1);
    wire       access  = PSEL & PENABLE;
    wire       ro_wr   = access & PWRITE & addr_ok & ((widx == R_ID) || (widx == R_COUNT));
    wire       wr_ok   = access & PWRITE & addr_ok & ~ro_wr;

    assign PREADY  = 1'b1;
    assign PSLVERR = access & (~addr_ok | ro_wr);

    wire wr_cause  = wr_ok & (widx == R_CAUSE);
    wire wr_lock   = wr_ok & (widx == R_LOCK);
    wire wr_ctrl   = wr_ok & (widx == R_CTRL);
    wire wr_load   = wr_ok & (widx == R_LOAD);
    wire wr_status = wr_ok & (widx == R_STATUS);
    wire wr_core1  = wr_ok & (widx == R_CORE1);
    wire kick      = wr_ok & (widx == R_KICK) & (PWDATA == WDT_KEY);

    // ---- System domain (PRESETn) ----
    reg        lock_q;
    reg        en_q, irq_en_q, rst_en_q;
    reg [31:0] load_q;
    reg [31:0] cnt_q;
    reg        timeout_q;
    reg        fire_q;          // One-cycle pulse: second stage with RST_EN = 1
    reg        core1_q;

    wire start   = wr_ctrl & PWDATA[0] & ~en_q;     // EN 0 -> 1
    wire at_zero = en_q & (cnt_q == 32'd0);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            lock_q    <= 1'b0;
            en_q      <= 1'b0;
            irq_en_q  <= 1'b0;
            rst_en_q  <= 1'b0;
            load_q    <= 32'hFFFF_FFFF;
            cnt_q     <= 32'hFFFF_FFFF;
            timeout_q <= 1'b0;
            fire_q    <= 1'b0;
            core1_q   <= 1'b0;
        end else begin
            fire_q <= 1'b0;

            if (wr_lock && PWDATA[0]) lock_q <= 1'b1;
            if (wr_core1)             core1_q <= PWDATA[0];
            if (wr_load)              load_q <= PWDATA;
            if (wr_ctrl) begin
                en_q     <= PWDATA[0];
                irq_en_q <= PWDATA[1];
                rst_en_q <= PWDATA[2];
            end

            // Counter. A kick or an EN 0 -> 1 write loads the current WDT_LOAD
            if (start || kick)
                cnt_q <= load_q;
            else if (at_zero)
                cnt_q <= load_q;
            else if (en_q)
                cnt_q <= cnt_q - 32'd1;

            // Stages. Setting TIMEOUT wins over a write-1-to-clear in the same cycle
            if (at_zero && !(start || kick)) begin
                if (!timeout_q)
                    timeout_q <= 1'b1;
                else if (rst_en_q)
                    fire_q <= 1'b1;
            end else if (wr_status && PWDATA[0]) begin
                timeout_q <= 1'b0;
            end
        end
    end

    // ---- Pin reset domain (POR_RESETn): reset pulse and RESET_CAUSE ----
    reg [3:0] pulse_q;
    reg       rst_req_q;        // 1 = hold the SoC in reset. Drives wdt_rst_n from a flop
    reg       cause_pin_q, cause_wdt_q;

    always @(posedge PCLK or negedge POR_RESETn) begin
        if (!POR_RESETn) begin
            pulse_q     <= 4'd0;
            rst_req_q   <= 1'b0;
            cause_pin_q <= 1'b1;
            cause_wdt_q <= 1'b0;
        end else begin
            if (fire_q) begin
                pulse_q     <= RST_CYCLES[3:0];
                rst_req_q   <= 1'b1;
                cause_pin_q <= 1'b0;
                cause_wdt_q <= 1'b1;
            end else begin
                if (pulse_q != 4'd0) begin
                    pulse_q <= pulse_q - 4'd1;
                    if (pulse_q == 4'd1) rst_req_q <= 1'b0;
                end
                if (wr_cause && PWDATA[0]) cause_pin_q <= 1'b0;
                if (wr_cause && PWDATA[1]) cause_wdt_q <= 1'b0;
            end
        end
    end

    assign wdt_rst_n = ~rst_req_q;
    assign irq       = timeout_q & irq_en_q;
    assign boot_lock = lock_q;
    assign core1_run = core1_q;

    always @(*) begin
        case (widx)
            R_ID:     PRDATA = SOC_ID;
            R_CAUSE:  PRDATA = {30'd0, cause_wdt_q, cause_pin_q};
            R_LOCK:   PRDATA = {31'd0, lock_q};
            R_CTRL:   PRDATA = {29'd0, rst_en_q, irq_en_q, en_q};
            R_LOAD:   PRDATA = load_q;
            R_COUNT:  PRDATA = cnt_q;
            R_STATUS: PRDATA = {31'd0, timeout_q};
            R_CORE1:  PRDATA = {31'd0, core1_q};
            default:  PRDATA = 32'd0;       // WDT_KICK and unmapped
        endcase
    end

endmodule
