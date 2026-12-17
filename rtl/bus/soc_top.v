`timescale 1ns/1ps
`default_nettype none
// soc_top - RV32I SoC (RTL-09): reset synchronizer, core, bus, memories, peripherals, accelerator.
// Spec: docs/spec/soc_spec.md. Bus and memories: docs/design/bus_and_memory.md. Wiring: docs/design/soc_top_integration.md.
//
//   rv32_core ── instruction port ───────► imem_port (IMEM + boot ROM)
//       └─ data port ─► sys_bus ─┬─► imem_port (data port)
//                                ├─► sram_wrap (DMEM)
//                                └─► apb_bridge ─┬─ slot 0 timer_apb
//                                                ├─ slot 1 uart_apb
//                                                ├─ slot 2 gpio_apb
//                                                ├─ slot 3 spi_apb  (ENABLE_SPI = 1)
//                                                ├─ slot 4 i2c_apb  (ENABLE_I2C = 1)
//                                                ├─ slot 5 pwm_apb  (ENABLE_PWM = 1)
//                                                ├─ slot 6 irqc_apb
//                                                ├─ slot 7 accel_apb
//                                                ├─ slot 8 dma_apb (ENABLE_DMA = 1)
//                                                ├─ slot 9 sysctrl_apb (ENABLE_SYSCTRL = 1)
//                                                ├─ slot 10 crc32_apb (ENABLE_CRC = 1)
//                                                ├─ slot 11 smp_apb (ENABLE_CORE1 = 1)
//                                                ├─ slot 12 ipc_fifo_apb (SOC_HAS_IPC_FIFO = 1, EXTRA=1)
//                                                ├─ slot 13 sha256_apb (SOC_HAS_SHA256 = 1, EXTRA=1)
//                                                └─ slot 14 pmu_apb (SOC_HAS_PMU = 1, EXTRA=1)
//   dma_apb ── master port 1 of sys_bus (ENABLE_DMA = 1)
//
// One clock domain. The external reset rst_n goes through reset_sync, and every block
// uses rst_n_sync.
//
// Interrupts: irq_timer and irq_software come from timer_apb (mtime >= mtimecmp, MSIP).
// irq_external comes from the IRQC interrupt controller (RTL-11, slot 6), which gathers the
// UART, accelerator, GPIO, SPI, DMA, watchdog, mailbox 1 and optional ipc_fifo (7) / sha256 (8)
// irq lines (SOC_IRQ_N = 7 by default, 9 with EXTRA=1; bit map SOC_IRQ_* in soc_map.vh).
// ENABLE_IO_IRQ = 0 removes the GPIO and SPI interrupts (V2-22).
//
// ENABLE_DMA = 1 (RTL-15, tier 2, default since 07/11) adds the DMA: sys_bus gets a second
// master with round-robin arbitration, the DMA config registers sit in APB slot 8 and its
// irq goes to IRQC bit 4.
// With ENABLE_DMA = 0 the bus has one master and slot 8 returns err.
//
// SPI (RTL-13, slot 3) and PWM (RTL-13, slot 5) are on by default. With ENABLE_SPI = 0 or
// ENABLE_PWM = 0 the slot gets APB_EN = 0 (apb_bridge returns err) and its pins idle.
// I2C (RTL-14, slot 4, tier 2) is on by default, ENABLE_I2C = 0 works the same way as SPI.
// Its pins are open drain: the pad pulls SCL or SDA low while i2c_*_oe = 1 and releases
// the line otherwise (external pull-up). There is no clock stretching and no interrupt.
// To add a block: connect the slot's PSEL/PRDATA/PREADY/PSLVERR and set its APB_EN bit.
//
// ENABLE_SYSCTRL = 1 (V2-06, tier S2, default 1) adds SYSCTRL in slot 9: SOC_ID, RESET_CAUSE,
// BOOT_LOCK, watchdog, CORE1_CTRL. The watchdog reset (wdt_rst_n, from a flop) is ANDed with
// rst_n at the input of u_rst, so every block still uses rst_n_sync. A second reset_sync
// (u_rst_por) gives SYSCTRL a pin-only reset for RESET_CAUSE and the reset pulse. BOOT_LOCK = 1
// masks req_we of the IMEM data port, so writes to IMEM are dropped (no bus error: the IMEM
// slave has no error response). With ENABLE_SYSCTRL = 0, wdt_rst_n = 1 and boot_lock = 0, the
// same logic as before.
//
// ENABLE_CORE1 = 1 (V2-26, tier S3, default SOC_ENABLE_CORE1_DEFAULT = 0) adds a second core of
// the same type as the first (rv32_core, or rv32_core5 with CORE5) and its IMEM u_core1_imem
// (1 macro at SOC_IMEM1_BASE, 9 macros in all). sys_bus then has 4 masters: 0 core 0, 1 DMA,
// 2 core 1, 3 unused, and IMEM1 as an extra slave, so core 0 or the DMA loads its program over
// the bus. Core 1 starts at RESET_PC = SOC_IMEM1_BASE and stays in reset until SYSCTRL
// CORE1_CTRL.RUN = 1 (needs ENABLE_SYSCTRL = 1). Its reset comes from a flop, so the release
// is synchronous and timed like the other reset paths. BOOT_LOCK also drops writes to IMEM1.
// Core 1 gets its own timer and software interrupts (mtimecmp1, msip1 of timer_apb, V2-28), its
// external interrupt from mailbox 0 of smp_apb (slot 11, spinlocks and mailboxes). It reads
// mhartid = 0 like core 0, software tells the cores apart by RESET_PC. Mailbox 1 interrupts
// core 0 through IRQC bit 6 (SOC_IRQ_MBOX).
`include "soc_map.vh"

module soc_top #(
    parameter ENABLE_M         = 1,     // RV32M passes rv32um (RTL-12)
    parameter ENABLE_WFI_SLEEP = 1,
    parameter ENABLE_DMA       = 1,     // RTL-15, tier 2, settled on 07/11
    parameter ENABLE_SPI       = 1,     // RTL-13, tier 1
    parameter ENABLE_PWM       = 1,     // RTL-13, tier 1
    parameter ENABLE_I2C       = 1,     // RTL-14, tier 2
    parameter GPIO_W           = 32,    // gpio_apb is lint clean only with W = 32
    parameter ENABLE_CRC       = 1,     // CRC-32 unit, slot 10 (V2-22)
    parameter ENABLE_IO_IRQ    = 1,     // GPIO and SPI interrupts, IRQC bits 2 and 3 (V2-22)
    parameter ENABLE_SYSCTRL   = 1,     // SYSCTRL, slot 9 (V2-06, tier S2)
    parameter ENABLE_CORE1     = `SOC_ENABLE_CORE1_DEFAULT  // Second core, tier S3 (V2-26)
`ifdef SOC_HAS_IPC_FIFO
    , parameter ENABLE_IPC_FIFO  = 1                        // 4x32 message FIFO, slot 12
`endif
`ifdef SOC_HAS_SHA256
    , parameter ENABLE_SHA256    = 1                        // SHA-256 accelerator, slot 13
    , parameter SHA_ROUND_CYCLES = `SOC_SHA_ROUND_CYCLES_DEFAULT
`endif
`ifdef SOC_HAS_PMU
    , parameter ENABLE_PMU       = 1                        // Enable-flop PMU, slot 14
`endif
) (
    input  wire              clk,
    input  wire              rst_n,     // External reset, asynchronous, active low

    input  wire [GPIO_W-1:0] gpio_i,
    output wire [GPIO_W-1:0] gpio_o,
    output wire [GPIO_W-1:0] gpio_oe,   // 1 = the pin is an output, pads are added at chip level

    input  wire              uart_rx,   // UART 8N1, 115200 baud at 50 MHz by default
    output wire              uart_tx,

    output wire              spi_sclk,  // SPI master, mode set by CPOL/CPHA in SPI CTRL
    output wire              spi_mosi,
    input  wire              spi_miso,
    output wire              spi_cs_n,  // Driven by SPI CTRL bit 0, idles high

    output wire              pwm_o,

    input  wire              i2c_scl_i, // I2C master, open drain: line level from the pad
    output wire              i2c_scl_oe,// 1 = pull the line low, 0 = release (pull-up)
    input  wire              i2c_sda_i,
    output wire              i2c_sda_oe
);

    localparam NS = `SOC_APB_N;
    localparam [NS-1:0] S1 = 1;         // One slot bit, shifted to the slot index
    localparam [NS-1:0] APB_EN = (S1 << `SOC_APB_TIMER) |
                                 (S1 << `SOC_APB_UART)  |
                                 (S1 << `SOC_APB_GPIO)  |
                                 (S1 << `SOC_APB_IRQC)  |
                                 (S1 << `SOC_APB_ACCEL) |
                                 ((ENABLE_SPI != 0) ? (S1 << `SOC_APB_SPI) : {NS{1'b0}}) |
                                 ((ENABLE_PWM != 0) ? (S1 << `SOC_APB_PWM) : {NS{1'b0}}) |
                                 ((ENABLE_I2C != 0) ? (S1 << `SOC_APB_I2C) : {NS{1'b0}}) |
                                 ((ENABLE_DMA != 0) ? (S1 << `SOC_APB_DMA) : {NS{1'b0}}) |
                                 ((ENABLE_CRC != 0) ? (S1 << `SOC_APB_CRC) : {NS{1'b0}}) |
                                 ((ENABLE_SYSCTRL != 0) ? (S1 << `SOC_APB_SYSCTRL) : {NS{1'b0}}) |
                                 ((ENABLE_CORE1 != 0) ? (S1 << `SOC_APB_SMP) : {NS{1'b0}})
`ifdef SOC_HAS_IPC_FIFO
                                 | ((ENABLE_IPC_FIFO != 0) ? (S1 << `SOC_APB_IPC_FIFO) : {NS{1'b0}})
`endif
`ifdef SOC_HAS_SHA256
                                 | ((ENABLE_SHA256 != 0) ? (S1 << `SOC_APB_SHA256) : {NS{1'b0}})
`endif
`ifdef SOC_HAS_PMU
                                 | ((ENABLE_PMU != 0) ? (S1 << `SOC_APB_PMU) : {NS{1'b0}})
`endif
                                 ;
    // sys_bus masters: 0 core, 1 DMA, and with ENABLE_CORE1 2 core 1 and 3 unused
    localparam NM = (ENABLE_CORE1 != 0) ? 4 : ((ENABLE_DMA != 0) ? 2 : 1);

    // Reset. wdt_rst_n comes from a flop in sysctrl_apb, 1 when ENABLE_SYSCTRL = 0
    wire rst_n_sync;
    wire wdt_rst_n;
    wire boot_lock;             // SYSCTRL BOOT_LOCK, 0 when ENABLE_SYSCTRL = 0
    wire core1_run;             // SYSCTRL CORE1_CTRL.RUN, 0 when ENABLE_SYSCTRL = 0

    reset_sync u_rst (
        .clk     (clk),
        .rst_n_i (rst_n & wdt_rst_n),
        .rst_n_o (rst_n_sync)
    );

    // Core
    wire        if_req, if_gnt, if_err;
    wire [31:0] if_addr, if_rdata;
    wire        d_req_valid, d_req_ready, d_we;
    wire [31:0] d_addr, d_wdata;
    wire [3:0]  d_be;
    wire        d_rsp_valid, d_rsp_err;
    wire [31:0] d_rsp_rdata;
    wire        irq_timer, irq_software;
    wire        irq_external;           // From IRQC (slot 6)
    wire [63:0] mtime;
    wire        core_sleep;

`ifdef CORE5
    rv32_core5 #(          // 5-stage core in rtl/core5 (make ... CORE5=1)
`else
    rv32_core #(
`endif
        .ENABLE_M         (ENABLE_M),
        .ENABLE_WFI_SLEEP (ENABLE_WFI_SLEEP)
    ) u_core (
        .clk            (clk),
        .rst_n          (rst_n_sync),
        .if_req_o       (if_req),
        .if_addr_o      (if_addr),
        .if_gnt_i       (if_gnt),
        .if_rdata_i     (if_rdata),
        .if_err_i       (if_err),
        .d_req_valid_o  (d_req_valid),
        .d_req_ready_i  (d_req_ready),
        .d_addr_o       (d_addr),
        .d_we_o         (d_we),
        .d_be_o         (d_be),
        .d_wdata_o      (d_wdata),
        .d_rsp_valid_i  (d_rsp_valid),
        .d_rsp_rdata_i  (d_rsp_rdata),
        .d_rsp_err_i    (d_rsp_err),
        .irq_software_i (irq_software),
        .irq_timer_i    (irq_timer),
        .irq_external_i (irq_external),
        .mtime_i        (mtime),
        .core_sleep_o   (core_sleep)
    );

    // Bus masters, flattened: master 0 is the core data port, master 1 the DMA, master 2 core 1
    wire [NM-1:0]    m_req_valid, m_req_ready, m_we, m_rsp_valid, m_rsp_err;
    wire [NM*32-1:0] m_addr, m_wdata;
    wire [NM*4-1:0]  m_be;
    wire [31:0]      m_rsp_rdata;

    assign m_req_valid[0]  = d_req_valid;
    assign m_addr[31:0]    = d_addr;
    assign m_we[0]         = d_we;
    assign m_be[3:0]       = d_be;
    assign m_wdata[31:0]   = d_wdata;
    assign d_req_ready     = m_req_ready[0];
    assign d_rsp_valid     = m_rsp_valid[0];
    assign d_rsp_rdata     = m_rsp_rdata;
    assign d_rsp_err       = m_rsp_err[0];

    // Bus
    wire [31:0] s_addr, s_wdata;
    wire        s_we;
    wire [3:0]  s_be;
    wire        imem_v, imem_r, imem_rv;
    wire        dmem_v, dmem_r, dmem_rv;
    wire        apb_v, apb_r, apb_rv, apb_e;
    wire [31:0] imem_rd, dmem_rd, apb_rd;

    wire        imem1_v, imem1_r, imem1_rv;
    wire [31:0] imem1_rd;

    sys_bus #(
        .N_MASTER     (NM),
        .IMEM_BANK_W  (`SOC_IMEM_BANK_W),
        .DMEM_BANK_W  (`SOC_DMEM_BANK_W),
        .ENABLE_IMEM1 (ENABLE_CORE1),
        .IMEM1_BANK_W (`SOC_IMEM1_BANK_W),
        .IMEM1_BASE   (`SOC_IMEM1_BASE)
    ) u_bus (
        .clk            (clk),
        .rst_n          (rst_n_sync),
        .m_req_valid    (m_req_valid),
        .m_req_ready    (m_req_ready),
        .m_addr         (m_addr),
        .m_we           (m_we),
        .m_be           (m_be),
        .m_wdata        (m_wdata),
        .m_rsp_valid    (m_rsp_valid),
        .m_rsp_rdata    (m_rsp_rdata),
        .m_rsp_err      (m_rsp_err),
        .s_addr         (s_addr),
        .s_we           (s_we),
        .s_be           (s_be),
        .s_wdata        (s_wdata),
        .imem_req_valid (imem_v),
        .imem_req_ready (imem_r),
        .imem_rsp_valid (imem_rv),
        .imem_rsp_rdata (imem_rd),
        .dmem_req_valid (dmem_v),
        .dmem_req_ready (dmem_r),
        .dmem_rsp_valid (dmem_rv),
        .dmem_rsp_rdata (dmem_rd),
        .apb_req_valid  (apb_v),
        .apb_req_ready  (apb_r),
        .apb_rsp_valid  (apb_rv),
        .apb_rsp_rdata  (apb_rd),
        .apb_rsp_err    (apb_e),
        // IMEM of the second core (V2-26), used only with ENABLE_CORE1
        .imem1_req_valid (imem1_v),
        .imem1_req_ready (imem1_r),
        .imem1_rsp_valid (imem1_rv),
        .imem1_rsp_rdata (imem1_rd)
    );

    // Memories
    imem_port #(.BANK_W(`SOC_IMEM_BANK_W)) u_imem (
        .clk       (clk),
        .rst_n     (rst_n_sync),
        .if_req    (if_req),
        .if_addr   (if_addr),
        .if_gnt    (if_gnt),
        .if_rdata  (if_rdata),
        .if_err    (if_err),
        .req_valid (imem_v),
        .req_ready (imem_r),
        .req_addr  (s_addr),
        .req_we    (s_we & ~boot_lock),    // BOOT_LOCK drops writes to IMEM
        .req_be    (s_be),
        .req_wdata (s_wdata),
        .rsp_valid (imem_rv),
        .rsp_rdata (imem_rd)
    );

    wire        unused_dmem_f_gnt;
    wire [31:0] unused_dmem_f_rdata;

    sram_wrap #(.BANK_W(`SOC_DMEM_BANK_W)) u_dmem (
        .clk       (clk),
        .rst_n     (rst_n_sync),
        .req_valid (dmem_v),
        .req_ready (dmem_r),
        .req_addr  (s_addr),
        .req_we    (s_we),
        .req_be    (s_be),
        .req_wdata (s_wdata),
        .rsp_valid (dmem_rv),
        .rsp_rdata (dmem_rd),
        .f_req     (1'b0),              // DMEM has no fetch port
        .f_gnt     (unused_dmem_f_gnt),
        .f_addr    ({(10 + `SOC_DMEM_BANK_W){1'b0}}),
        .f_rdata   (unused_dmem_f_rdata)
    );

    // APB bridge
    wire [NS-1:0]    psel;
    wire             penable, pwrite;
    wire [11:0]      paddr;
    wire [31:0]      pwdata;
    wire [NS*32-1:0] prdata;
    wire [NS-1:0]    pready, pslverr;

    apb_bridge #(.APB_EN(APB_EN)) u_apb (
        .clk       (clk),
        .rst_n     (rst_n_sync),
        .req_valid (apb_v),
        .req_ready (apb_r),
        .req_addr  (s_addr),
        .req_we    (s_we),
        .req_be    (s_be),
        .req_wdata (s_wdata),
        .rsp_valid (apb_rv),
        .rsp_rdata (apb_rd),
        .rsp_err   (apb_e),
        .psel      (psel),
        .penable   (penable),
        .pwrite    (pwrite),
        .paddr     (paddr),
        .pwdata    (pwdata),
        .prdata    (prdata),
        .pready    (pready),
        .pslverr   (pslverr)
    );

    // Slot 0: CLINT-style timer (RTL-04). With the second core it also holds mtimecmp1 and msip1
    wire irq_timer1, irq_software1;     // Hart 1, 0 without ENABLE_CORE1
    wire mbox_irq0;                     // Mailbox 0 full, external interrupt of core 1

    timer_apb #(.N_HART((ENABLE_CORE1 != 0) ? 2 : 1)) u_timer (
        .PCLK         (clk),
        .PRESETn      (rst_n_sync),
        .PSEL         (psel[`SOC_APB_TIMER]),
        .PENABLE      (penable),
        .PWRITE       (pwrite),
        .PADDR        (paddr),
        .PWDATA       (pwdata),
        .PRDATA       (prdata[`SOC_APB_TIMER*32 +: 32]),
        .PREADY       (pready[`SOC_APB_TIMER]),
        .PSLVERR      (pslverr[`SOC_APB_TIMER]),
        .irq_timer    (irq_timer),
        .irq_software (irq_software),
        .mtime_o      (mtime),
        .irq_timer1    (irq_timer1),
        .irq_software1 (irq_software1)
    );

    // Slot 1: UART 8N1 (RTL-10)
    wire uart_irq;

    uart_apb u_uart (
        .PCLK     (clk),
        .PRESETn  (rst_n_sync),
        .PSEL     (psel[`SOC_APB_UART]),
        .PENABLE  (penable),
        .PWRITE   (pwrite),
        .PADDR    (paddr),
        .PWDATA   (pwdata),
        .PRDATA   (prdata[`SOC_APB_UART*32 +: 32]),
        .PREADY   (pready[`SOC_APB_UART]),
        .PSLVERR  (pslverr[`SOC_APB_UART]),
        .uart_txd (uart_tx),
        .uart_rxd (uart_rx),
        .irq      (uart_irq)
    );

    // Slot 2: GPIO (RTL-04)
    wire gpio_irq, spi_irq;

    gpio_apb #(.W(GPIO_W), .ENABLE_IRQ(ENABLE_IO_IRQ)) u_gpio (
        .PCLK    (clk),
        .PRESETn (rst_n_sync),
        .PSEL    (psel[`SOC_APB_GPIO]),
        .PENABLE (penable),
        .PWRITE  (pwrite),
        .PADDR   (paddr),
        .PWDATA  (pwdata),
        .PRDATA  (prdata[`SOC_APB_GPIO*32 +: 32]),
        .PREADY  (pready[`SOC_APB_GPIO]),
        .PSLVERR (pslverr[`SOC_APB_GPIO]),
        .gpio_i  (gpio_i),
        .gpio_o  (gpio_o),
        .gpio_oe (gpio_oe),
        .irq     (gpio_irq)
    );

    // Slot 7: Lab 2 accelerator behind its APB shell (RTL-05)
    wire accel_irq;

    accel_apb u_accel (
        .pclk    (clk),
        .presetn (rst_n_sync),
        .psel    (psel[`SOC_APB_ACCEL]),
        .penable (penable),
        .pwrite  (pwrite),
        .paddr   (paddr),
        .pwdata  (pwdata),
        .prdata  (prdata[`SOC_APB_ACCEL*32 +: 32]),
        .pready  (pready[`SOC_APB_ACCEL]),
        .pslverr (pslverr[`SOC_APB_ACCEL]),
        .irq     (accel_irq)
    );

    // Slot 6: interrupt controller (RTL-11, SOC_IRQ_N = 7 by default, 9 with EXTRA=1). Disabled optional sources are tied to 0.
    wire [`SOC_IRQ_N-1:0] irq_src;

    assign irq_src[`SOC_IRQ_UART]  = uart_irq;
    assign irq_src[`SOC_IRQ_ACCEL] = accel_irq;
    assign irq_src[`SOC_IRQ_GPIO]  = gpio_irq;
    assign irq_src[`SOC_IRQ_SPI]   = spi_irq;

    irqc_apb #(.N(`SOC_IRQ_N)) u_irqc (
        .PCLK    (clk),
        .PRESETn (rst_n_sync),
        .PSEL    (psel[`SOC_APB_IRQC]),
        .PENABLE (penable),
        .PWRITE  (pwrite),
        .PADDR   (paddr),
        .PWDATA  (pwdata),
        .PRDATA  (prdata[`SOC_APB_IRQC*32 +: 32]),
        .PREADY  (pready[`SOC_APB_IRQC]),
        .PSLVERR (pslverr[`SOC_APB_IRQC]),
        .irq_src (irq_src),
        .irq     (irq_external)
    );

    // Slot 8 and master port 1: DMA (RTL-15), only with ENABLE_DMA = 1
    generate
        if (ENABLE_DMA != 0) begin : g_dma
            wire dma_irq;

            dma_apb u_dma (
                .PCLK        (clk),
                .PRESETn     (rst_n_sync),
                .PSEL        (psel[`SOC_APB_DMA]),
                .PENABLE     (penable),
                .PWRITE      (pwrite),
                .PADDR       (paddr),
                .PWDATA      (pwdata),
                .PRDATA      (prdata[`SOC_APB_DMA*32 +: 32]),
                .PREADY      (pready[`SOC_APB_DMA]),
                .PSLVERR     (pslverr[`SOC_APB_DMA]),
                .m_req_valid (m_req_valid[1]),
                .m_req_ready (m_req_ready[1]),
                .m_addr      (m_addr[63:32]),
                .m_we        (m_we[1]),
                .m_be        (m_be[7:4]),
                .m_wdata     (m_wdata[63:32]),
                .m_rsp_valid (m_rsp_valid[1]),
                .m_rsp_rdata (m_rsp_rdata),
                .m_rsp_err   (m_rsp_err[1]),
                .irq         (dma_irq)
            );

            assign irq_src[`SOC_IRQ_DMA] = dma_irq;
        end else begin : g_no_dma
            // Never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_DMA*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_DMA]          = 1'b1;
            assign pslverr[`SOC_APB_DMA]          = 1'b0;
            assign irq_src[`SOC_IRQ_DMA]          = 1'b0;
            wire unused_dma = psel[`SOC_APB_DMA];
            // With ENABLE_CORE1 the bus keeps 4 masters, master 1 then never requests
            if (NM > 1) begin : g_no_dma_master
                assign m_req_valid[1]  = 1'b0;
                assign m_addr[63:32]   = 32'h0;
                assign m_we[1]         = 1'b0;
                assign m_be[7:4]       = 4'h0;
                assign m_wdata[63:32]  = 32'h0;
                wire unused_dma_master = &{1'b0, m_req_ready[1], m_rsp_valid[1], m_rsp_err[1]};
            end
        end
    endgenerate

    // Slot 3: SPI master (RTL-13), only with ENABLE_SPI = 1
    generate
        if (ENABLE_SPI != 0) begin : g_spi
            spi_apb #(.ENABLE_IRQ(ENABLE_IO_IRQ)) u_spi (
                .PCLK    (clk),
                .PRESETn (rst_n_sync),
                .PSEL    (psel[`SOC_APB_SPI]),
                .PENABLE (penable),
                .PWRITE  (pwrite),
                .PADDR   (paddr),
                .PWDATA  (pwdata),
                .PRDATA  (prdata[`SOC_APB_SPI*32 +: 32]),
                .PREADY  (pready[`SOC_APB_SPI]),
                .PSLVERR (pslverr[`SOC_APB_SPI]),
                .sclk    (spi_sclk),
                .mosi    (spi_mosi),
                .miso    (spi_miso),
                .cs_n    (spi_cs_n),
                .irq     (spi_irq)
            );
        end else begin : g_no_spi
            // Never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_SPI*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_SPI]          = 1'b1;
            assign pslverr[`SOC_APB_SPI]          = 1'b0;
            assign spi_sclk = 1'b0;
            assign spi_mosi = 1'b0;
            assign spi_cs_n = 1'b1;
            assign spi_irq  = 1'b0;
            wire unused_spi = &{1'b0, psel[`SOC_APB_SPI], spi_miso};
        end
    endgenerate

    // Slot 5: PWM (RTL-13), only with ENABLE_PWM = 1
    generate
        if (ENABLE_PWM != 0) begin : g_pwm
            pwm_apb u_pwm (
                .PCLK    (clk),
                .PRESETn (rst_n_sync),
                .PSEL    (psel[`SOC_APB_PWM]),
                .PENABLE (penable),
                .PWRITE  (pwrite),
                .PADDR   (paddr),
                .PWDATA  (pwdata),
                .PRDATA  (prdata[`SOC_APB_PWM*32 +: 32]),
                .PREADY  (pready[`SOC_APB_PWM]),
                .PSLVERR (pslverr[`SOC_APB_PWM]),
                .pwm_out (pwm_o)
            );
        end else begin : g_no_pwm
            // Never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_PWM*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_PWM]          = 1'b1;
            assign pslverr[`SOC_APB_PWM]          = 1'b0;
            assign pwm_o = 1'b0;
            wire unused_pwm = psel[`SOC_APB_PWM];
        end
    endgenerate

    // Slot 4: I2C master (RTL-14), only with ENABLE_I2C = 1
    generate
        if (ENABLE_I2C != 0) begin : g_i2c
            wire scl_o, sda_o;          // Always 0 in i2c_apb (open drain), the pad drives 0
            i2c_apb u_i2c (
                .PCLK    (clk),
                .PRESETn (rst_n_sync),
                .PSEL    (psel[`SOC_APB_I2C]),
                .PENABLE (penable),
                .PWRITE  (pwrite),
                .PADDR   (paddr),
                .PWDATA  (pwdata),
                .PRDATA  (prdata[`SOC_APB_I2C*32 +: 32]),
                .PREADY  (pready[`SOC_APB_I2C]),
                .PSLVERR (pslverr[`SOC_APB_I2C]),
                .scl_i   (i2c_scl_i),
                .scl_o   (scl_o),
                .scl_oe  (i2c_scl_oe),
                .sda_i   (i2c_sda_i),
                .sda_o   (sda_o),
                .sda_oe  (i2c_sda_oe)
            );
            wire unused_i2c = &{1'b0, scl_o, sda_o};
        end else begin : g_no_i2c
            // Never selected (APB_EN = 0), tied to idle values, both lines released
            assign prdata [`SOC_APB_I2C*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_I2C]          = 1'b1;
            assign pslverr[`SOC_APB_I2C]          = 1'b0;
            assign i2c_scl_oe = 1'b0;
            assign i2c_sda_oe = 1'b0;
            wire unused_i2c = &{1'b0, psel[`SOC_APB_I2C], i2c_scl_i, i2c_sda_i};
        end
    endgenerate

    // Slot 10: CRC-32 (V2-22), only with ENABLE_CRC = 1
    generate
        if (ENABLE_CRC != 0) begin : g_crc
            crc32_apb u_crc (
                .PCLK    (clk),
                .PRESETn (rst_n_sync),
                .PSEL    (psel[`SOC_APB_CRC]),
                .PENABLE (penable),
                .PWRITE  (pwrite),
                .PADDR   (paddr),
                .PWDATA  (pwdata),
                .PRDATA  (prdata[`SOC_APB_CRC*32 +: 32]),
                .PREADY  (pready[`SOC_APB_CRC]),
                .PSLVERR (pslverr[`SOC_APB_CRC])
            );
        end else begin : g_no_crc
            // Never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_CRC*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_CRC]          = 1'b1;
            assign pslverr[`SOC_APB_CRC]          = 1'b0;
            wire unused_crc = psel[`SOC_APB_CRC];
        end
    endgenerate

    // Slot 9: SYSCTRL (V2-06), only with ENABLE_SYSCTRL = 1
    generate
        if (ENABLE_SYSCTRL != 0) begin : g_sysctrl
            wire por_rst_n;             // Pin reset only, not cleared by the watchdog
            wire wdt_irq;               // Watchdog first stage, IRQC bit 5

            reset_sync u_rst_por (
                .clk     (clk),
                .rst_n_i (rst_n),
                .rst_n_o (por_rst_n)
            );

            sysctrl_apb u_sysctrl (
                .PCLK       (clk),
                .PRESETn    (rst_n_sync),
                .POR_RESETn (por_rst_n),
                .PSEL       (psel[`SOC_APB_SYSCTRL]),
                .PENABLE    (penable),
                .PWRITE     (pwrite),
                .PADDR      (paddr),
                .PWDATA     (pwdata),
                .PRDATA     (prdata[`SOC_APB_SYSCTRL*32 +: 32]),
                .PREADY     (pready[`SOC_APB_SYSCTRL]),
                .PSLVERR    (pslverr[`SOC_APB_SYSCTRL]),
                .irq        (wdt_irq),
                .wdt_rst_n  (wdt_rst_n),
                .boot_lock  (boot_lock),
                .core1_run  (core1_run)
            );
            assign irq_src[`SOC_IRQ_WDT] = wdt_irq;
        end else begin : g_no_sysctrl
            // Never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_SYSCTRL*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_SYSCTRL]          = 1'b1;
            assign pslverr[`SOC_APB_SYSCTRL]          = 1'b0;
            assign wdt_rst_n = 1'b1;
            assign boot_lock = 1'b0;
            assign core1_run = 1'b0;
            assign irq_src[`SOC_IRQ_WDT] = 1'b0;
            wire unused_sysctrl = psel[`SOC_APB_SYSCTRL];
        end
    endgenerate

    // Second core and its IMEM (V2-26, tier S3), only with ENABLE_CORE1 = 1
    generate
        if (ENABLE_CORE1 != 0) begin : g_core1
            wire        c1_if_req, c1_if_gnt, c1_if_err;
            wire [31:0] c1_if_addr, c1_if_rdata;
            wire        c1_sleep;
            reg         c1_rst_n_q;     // Core 1 reset from a flop: 0 until CORE1_CTRL.RUN = 1

            always @(posedge clk or negedge rst_n_sync) begin
                if (!rst_n_sync)
                    c1_rst_n_q <= 1'b0;
                else
                    c1_rst_n_q <= core1_run;
            end

`ifdef CORE5
            rv32_core5 #(
`else
            rv32_core #(
`endif
                .ENABLE_M         (ENABLE_M),
                .ENABLE_WFI_SLEEP (ENABLE_WFI_SLEEP),
                .RESET_PC         (`SOC_IMEM1_BASE)
            ) u_core1 (
                .clk            (clk),
                .rst_n          (c1_rst_n_q),
                .if_req_o       (c1_if_req),
                .if_addr_o      (c1_if_addr),
                .if_gnt_i       (c1_if_gnt),
                .if_rdata_i     (c1_if_rdata),
                .if_err_i       (c1_if_err),
                .d_req_valid_o  (m_req_valid[2]),
                .d_req_ready_i  (m_req_ready[2]),
                .d_addr_o       (m_addr[95:64]),
                .d_we_o         (m_we[2]),
                .d_be_o         (m_be[11:8]),
                .d_wdata_o      (m_wdata[95:64]),
                .d_rsp_valid_i  (m_rsp_valid[2]),
                .d_rsp_rdata_i  (m_rsp_rdata),
                .d_rsp_err_i    (m_rsp_err[2]),
                .irq_software_i (irq_software1),    // MSIP1 of the timer
                .irq_timer_i    (irq_timer1),       // mtime >= mtimecmp1
                .irq_external_i (mbox_irq0),        // Mailbox 0 (smp_apb), V2-28
                .mtime_i        (mtime),
                .core_sleep_o   (c1_sleep)
            );

            imem_port #(
                .BANK_W  (`SOC_IMEM1_BANK_W),
                .BASE    (`SOC_IMEM1_BASE),
                .BOOT_EN (0)
            ) u_core1_imem (
                .clk       (clk),
                .rst_n     (rst_n_sync),
                .if_req    (c1_if_req),
                .if_addr   (c1_if_addr),
                .if_gnt    (c1_if_gnt),
                .if_rdata  (c1_if_rdata),
                .if_err    (c1_if_err),
                .req_valid (imem1_v),
                .req_ready (imem1_r),
                .req_addr  (s_addr),
                .req_we    (s_we & ~boot_lock),    // BOOT_LOCK also drops writes to IMEM1
                .req_be    (s_be),
                .req_wdata (s_wdata),
                .rsp_valid (imem1_rv),
                .rsp_rdata (imem1_rd)
            );

            // Slot 11: spinlocks and mailboxes (V2-28)
            wire mbox_irq1;

            smp_apb u_smp (
                .PCLK    (clk),
                .PRESETn (rst_n_sync),
                .PSEL    (psel[`SOC_APB_SMP]),
                .PENABLE (penable),
                .PWRITE  (pwrite),
                .PADDR   (paddr),
                .PWDATA  (pwdata),
                .PRDATA  (prdata[`SOC_APB_SMP*32 +: 32]),
                .PREADY  (pready[`SOC_APB_SMP]),
                .PSLVERR (pslverr[`SOC_APB_SMP]),
                .irq0    (mbox_irq0),
                .irq1    (mbox_irq1)
            );

            assign irq_src[`SOC_IRQ_MBOX] = mbox_irq1;

            // Master 3 is not used
            assign m_req_valid[3]  = 1'b0;
            assign m_addr[127:96]  = 32'h0;
            assign m_we[3]         = 1'b0;
            assign m_be[15:12]     = 4'h0;
            assign m_wdata[127:96] = 32'h0;
            wire unused_core1 = &{1'b0, c1_sleep, m_req_ready[3], m_rsp_valid[3], m_rsp_err[3]};
        end else begin : g_no_core1
            assign imem1_r  = 1'b0;
            assign imem1_rv = 1'b0;
            assign imem1_rd = 32'h0;
            // Slot 11 never selected (APB_EN = 0), tied to idle values
            assign prdata [`SOC_APB_SMP*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_SMP]          = 1'b1;
            assign pslverr[`SOC_APB_SMP]          = 1'b0;
            assign mbox_irq0                      = 1'b0;
            assign irq_src[`SOC_IRQ_MBOX]         = 1'b0;
            wire unused_smp = psel[`SOC_APB_SMP];
            wire unused_core1 = &{1'b0, imem1_v, core1_run, irq_timer1, irq_software1, mbox_irq0};
        end
    endgenerate

    wire pmu_en_ipc;
    wire pmu_en_sha;
    wire ipc_fifo_active;
    wire sha256_busy;

`ifdef SOC_HAS_IPC_FIFO
    // Slot 12: 4x32 message FIFO with watermark interrupt
    generate
        if (ENABLE_IPC_FIFO != 0) begin : g_ipc_fifo
            wire ipc_fifo_irq;
            ipc_fifo_apb u_ipc_fifo (
                .PCLK     (clk),
                .PRESETn  (rst_n_sync),
                .pmu_en_i (pmu_en_ipc),
                .PSEL     (psel[`SOC_APB_IPC_FIFO]),
                .PENABLE  (penable),
                .PWRITE   (pwrite),
                .PADDR    (paddr),
                .PWDATA   (pwdata),
                .PRDATA   (prdata[`SOC_APB_IPC_FIFO*32 +: 32]),
                .PREADY   (pready[`SOC_APB_IPC_FIFO]),
                .PSLVERR  (pslverr[`SOC_APB_IPC_FIFO]),
                .active_o (ipc_fifo_active),
                .irq      (ipc_fifo_irq)
            );
            assign irq_src[`SOC_IRQ_IPC_FIFO] = ipc_fifo_irq;
        end else begin : g_no_ipc_fifo
            assign prdata [`SOC_APB_IPC_FIFO*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_IPC_FIFO]          = 1'b1;
            assign pslverr[`SOC_APB_IPC_FIFO]          = 1'b0;
            assign irq_src[`SOC_IRQ_IPC_FIFO]          = 1'b0;
            assign ipc_fifo_active                     = 1'b0;
            wire unused_ipc_fifo = &{1'b0, psel[`SOC_APB_IPC_FIFO], pmu_en_ipc};
        end
    endgenerate
`else
    assign ipc_fifo_active = 1'b0;
    wire unused_pmu_en_ipc = pmu_en_ipc;
    generate
        if (NS > `SOC_APB_IPC_FIFO) begin : g_tie_ipc_slot
            assign prdata [`SOC_APB_IPC_FIFO*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_IPC_FIFO]          = 1'b1;
            assign pslverr[`SOC_APB_IPC_FIFO]          = 1'b0;
            wire unused_psel_ipc = psel[`SOC_APB_IPC_FIFO];
        end
        if (`SOC_IRQ_N > `SOC_IRQ_IPC_FIFO) begin : g_tie_ipc_irq
            assign irq_src[`SOC_IRQ_IPC_FIFO] = 1'b0;
        end
    endgenerate
`endif

`ifdef SOC_HAS_SHA256
    // Slot 13: SHA-256 1-round/cycle hardware accelerator
    generate
        if (ENABLE_SHA256 != 0) begin : g_sha256
            wire sha256_irq;
            sha256_apb #(.SHA_ROUND_CYCLES(SHA_ROUND_CYCLES)) u_sha256 (
                .PCLK     (clk),
                .PRESETn  (rst_n_sync),
                .pmu_en_i (pmu_en_sha),
                .PSEL     (psel[`SOC_APB_SHA256]),
                .PENABLE  (penable),
                .PWRITE   (pwrite),
                .PADDR    (paddr),
                .PWDATA   (pwdata),
                .PRDATA   (prdata[`SOC_APB_SHA256*32 +: 32]),
                .PREADY   (pready[`SOC_APB_SHA256]),
                .PSLVERR  (pslverr[`SOC_APB_SHA256]),
                .busy_o   (sha256_busy),
                .irq      (sha256_irq)
            );
            assign irq_src[`SOC_IRQ_SHA256] = sha256_irq;
        end else begin : g_no_sha256
            assign prdata [`SOC_APB_SHA256*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_SHA256]          = 1'b1;
            assign pslverr[`SOC_APB_SHA256]          = 1'b0;
            assign irq_src[`SOC_IRQ_SHA256]          = 1'b0;
            assign sha256_busy                         = 1'b0;
            wire unused_sha256 = &{1'b0, psel[`SOC_APB_SHA256], pmu_en_sha};
        end
    endgenerate
`else
    assign sha256_busy = 1'b0;
    wire unused_pmu_en_sha = pmu_en_sha;
    generate
        if (NS > `SOC_APB_SHA256) begin : g_tie_sha_slot
            assign prdata [`SOC_APB_SHA256*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_SHA256]          = 1'b1;
            assign pslverr[`SOC_APB_SHA256]          = 1'b0;
            wire unused_psel_sha = psel[`SOC_APB_SHA256];
        end
    endgenerate
`endif

`ifdef SOC_HAS_PMU
    // Slot 14: Enable-flop Power Management Unit and WFI sleep counter
    generate
        if (ENABLE_PMU != 0) begin : g_pmu
            pmu_apb u_pmu (
                .PCLK         (clk),
                .PRESETn      (rst_n_sync),
                .PSEL         (psel[`SOC_APB_PMU]),
                .PENABLE      (penable),
                .PWRITE       (pwrite),
                .PADDR        (paddr),
                .PWDATA       (pwdata),
                .PRDATA       (prdata[`SOC_APB_PMU*32 +: 32]),
                .PREADY       (pready[`SOC_APB_PMU]),
                .PSLVERR      (pslverr[`SOC_APB_PMU]),
                .en_ipc_o     (pmu_en_ipc),
                .en_sha_o     (pmu_en_sha),
                .ipc_active_i (ipc_fifo_active),
                .sha_busy_i   (sha256_busy),
                .core_sleep_i (core_sleep)
            );
        end else begin : g_no_pmu
            assign prdata [`SOC_APB_PMU*32 +: 32] = 32'h0;
            assign pready [`SOC_APB_PMU]          = 1'b1;
            assign pslverr[`SOC_APB_PMU]          = 1'b0;
            assign pmu_en_ipc                     = 1'b1;
            assign pmu_en_sha                     = 1'b1;
            wire unused_pmu = &{1'b0, psel[`SOC_APB_PMU], ipc_fifo_active, sha256_busy, core_sleep};
        end
    endgenerate
`else
    assign pmu_en_ipc = 1'b1;
    assign pmu_en_sha = 1'b1;
    wire unused_ok = &{1'b0, ipc_fifo_active, sha256_busy, core_sleep};
`endif

endmodule

`default_nettype wire
