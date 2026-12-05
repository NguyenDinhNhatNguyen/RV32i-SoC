// soc_map.vh - SoC address map (docs/spec/soc_spec.md section 3).
// Single source for sys_bus, apb_bridge, imem_port and soc_top.
// tb/core/core_tb_map.vh and fw/common/link.ld must match the values here.
// No `timescale or `default_nettype, because this file is included in the middle of .v files.
`ifndef SOC_MAP_VH
`define SOC_MAP_VH

// Region selected by addr[31:28]
`define SOC_RGN_MEM0        4'h0            // IMEM and boot ROM
`define SOC_RGN_DMEM        4'h1
`define SOC_RGN_PERIPH      4'h2            // APB peripherals, block selected by addr[15:12]
`define SOC_RGN_ACCEL       4'h3
`define SOC_RGN_DMA         4'h4

// Memories. Default is option C of SoC spec section 7.2: each region is 16 KB = 4
// sram_2k_macro (1024 x 32 bit = 4 KB). Macro count = 2^BANK_W, size = 4096 << BANK_W bytes.
// To change the option, edit BANK_W and SIZE together (A: 0 and 4096, B: 1 and 8192).
// IMEM is at most 64 KB (BANK_W <= 4) so it does not overlap the boot ROM.
`define SOC_IMEM_BANK_W     2
`define SOC_DMEM_BANK_W     2
`define SOC_IMEM_BASE       32'h0000_0000
`define SOC_IMEM_SIZE       32'd16384
`define SOC_BOOT_BASE       32'h0001_0000   // rv32_core reset vector, fetch port reads only
`define SOC_BOOT_SIZE       32'd1024
`define SOC_DMEM_BASE       32'h1000_0000
`define SOC_DMEM_SIZE       32'd16384

// IMEM of the second core (V2-26, docs/spec/v2_map.md sections 5 to 7): 1 macro at 0x0000_8000,
// fetch port of core 1 and data bus slave of sys_bus (ENABLE_IMEM1). It needs IMEM0 <= 32 KB.
// SOC_DMEM_HALF is the upper half of DMEM, the data and stack of core 1 (fw/common/link_core1.ld).
`define SOC_IMEM1_BASE      32'h0000_8000
`define SOC_IMEM1_BANK_W    0
`define SOC_IMEM1_SIZE      32'd4096
`define SOC_DMEM_HALF       32'h1000_2000

// Second core on or off for every simulation, lint and synthesis run (Makefile and synth_soc.tcl
// set -DSOC_ENABLE_CORE1_DEFAULT=1 when CORE1=1). It is the default of soc_top.ENABLE_CORE1.
`ifndef SOC_ENABLE_CORE1_DEFAULT
`define SOC_ENABLE_CORE1_DEFAULT 0
`endif

// Optional extra-features compile knobs
`ifdef SOC_NO_IPC_FIFO
`define SOC_HAS_IPC_FIFO    0
`else
`ifndef SOC_HAS_IPC_FIFO
`define SOC_HAS_IPC_FIFO    1
`endif
`endif

`ifdef SOC_NO_SHA256
`define SOC_HAS_SHA256      0
`else
`ifndef SOC_HAS_SHA256
`define SOC_HAS_SHA256      1
`endif
`endif

`ifdef SOC_NO_PMU
`define SOC_HAS_PMU         0
`else
`ifndef SOC_HAS_PMU
`define SOC_HAS_PMU         1
`endif
`endif

// Peripherals, 4 KB each
`define SOC_TIMER_BASE      32'h2000_0000
`define SOC_UART_BASE       32'h2000_1000
`define SOC_GPIO_BASE       32'h2000_2000
`define SOC_SPI_BASE        32'h2000_3000
`define SOC_I2C_BASE        32'h2000_4000
`define SOC_PWM_BASE        32'h2000_5000
`define SOC_IRQC_BASE       32'h2000_6000   // Simple interrupt controller (RTL-11)
`define SOC_SYSCTRL_BASE    32'h2000_7000   // System control, watchdog (V2-06)
`define SOC_CRC_BASE        32'h2000_8000   // CRC-32 unit (V2-22)
`define SOC_SMP_BASE        32'h2000_9000   // Spinlocks and mailboxes, two cores only (V2-28)
`define SOC_IPC_FIFO_BASE   32'h2000_A000   // 4x32 message FIFO with watermark irq (extra)
`define SOC_SHA256_BASE     32'h2000_B000   // SHA-256 1-round/cycle accelerator (extra)
`define SOC_PMU_BASE        32'h2000_C000   // Enable-flop PMU and WFI sleep counter (extra)
`define SOC_ACCEL_BASE      32'h3000_0000
`define SOC_DMA_BASE        32'h4000_0000

// APB slot index (bit of PSEL in apb_bridge). Slots 0..6 equal addr[15:12] in region 0x2,
// addr[15:12] = 7..B go to slots 9..13 (docs/spec/v2_map.md).
`define SOC_APB_TIMER       0
`define SOC_APB_UART        1
`define SOC_APB_GPIO        2
`define SOC_APB_SPI         3
`define SOC_APB_I2C         4
`define SOC_APB_PWM         5
`define SOC_APB_IRQC        6
`define SOC_APB_ACCEL       7
`define SOC_APB_DMA         8
`define SOC_APB_SYSCTRL     9               // sysctrl_apb, only with ENABLE_SYSCTRL = 1 (V2-06)
`define SOC_APB_CRC         10
`define SOC_APB_SMP         11              // smp_apb, only with ENABLE_CORE1 = 1 (V2-28)
`ifndef SOC_NO_IPC_FIFO
`define SOC_APB_IPC_FIFO    12              // ipc_fifo_apb, gated by SOC_HAS_IPC_FIFO
`ifndef SOC_NO_SHA256
`define SOC_APB_SHA256      13              // sha256_apb, gated by SOC_HAS_SHA256
`ifndef SOC_NO_PMU
`define SOC_APB_PMU         14              // pmu_apb, gated by SOC_HAS_PMU
`define SOC_APB_N           15
`else
`define SOC_APB_N           14
`endif
`else
`ifndef SOC_NO_PMU
`define SOC_APB_PMU         13
`define SOC_APB_N           14
`else
`define SOC_APB_N           13
`endif
`endif
`else
`ifndef SOC_NO_SHA256
`define SOC_APB_SHA256      12
`ifndef SOC_NO_PMU
`define SOC_APB_PMU         13
`define SOC_APB_N           14
`else
`define SOC_APB_N           13
`endif
`else
`ifndef SOC_NO_PMU
`define SOC_APB_PMU         12
`define SOC_APB_N           13
`else
`define SOC_APB_N           12
`endif
`endif
`endif

// IRQC source bits (PENDING/ENABLE bit, docs/spec/periph.md section 4)
`define SOC_IRQ_UART        0
`define SOC_IRQ_ACCEL       1
`define SOC_IRQ_GPIO        2               // 0 when ENABLE_IO_IRQ = 0
`define SOC_IRQ_SPI         3               // 0 when ENABLE_IO_IRQ = 0 or ENABLE_SPI = 0
`define SOC_IRQ_DMA         4               // dma_apb irq, tied to 0 when ENABLE_DMA = 0
`define SOC_IRQ_WDT         5               // sysctrl_apb watchdog, 0 when ENABLE_SYSCTRL = 0
`define SOC_IRQ_MBOX        6               // smp_apb mailbox 1 full (for core 0), 0 without core 1
`ifndef SOC_NO_IPC_FIFO
`define SOC_IRQ_IPC_FIFO    7               // ipc_fifo_apb watermark / non-empty
`ifndef SOC_NO_SHA256
`define SOC_IRQ_SHA256      8               // sha256_apb block digest done
`define SOC_IRQ_N           9
`else
`define SOC_IRQ_N           8
`endif
`else
`ifndef SOC_NO_SHA256
`define SOC_IRQ_SHA256      7
`define SOC_IRQ_N           8
`else
`define SOC_IRQ_N           7
`endif
`endif

`endif
