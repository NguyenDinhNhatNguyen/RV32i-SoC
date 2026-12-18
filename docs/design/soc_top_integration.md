# soc_top, reset synchronizer, DMA and SDC

SoC specification in `docs/spec/soc_spec.md`. Bus and memory in `docs/design/bus_and_memory.md`.

## 1. Files

| File | Content |
| --- | --- |
| `rtl/bus/soc_top.v` | SoC top: core, bus, memory, Timer, UART, GPIO, SPI, I2C, PWM, IRQC, accelerator, DMA |
| `rtl/bus/reset_sync.v` | 2-flop reset synchronizer |
| `rtl/periph/sysctrl_apb.v` | SYSCTRL in slot 9: `SOC_ID`, `RESET_CAUSE`, `BOOT_LOCK`, watchdog, `CORE1_CTRL`. Registers in `docs/spec/periph.md` section 12 |
| `fw/tests/soc/sysctrl.S` | SYSCTRL test inside the SoC, including a real watchdog reset |
| `rtl/bus/dma_apb.v` | Word-copy DMA, APB configuration port in slot 8 and master port 1 of `sys_bus` |
| `tb/unit/tb_dma_apb.v` | DMA unit test, runs in `make unit-bus` |
| `tb/soc/tb_soc.v` | SoC-level testbench, connects only the chip pins |
| `fw/tests/soc/soc.S` | Test of Timer, interrupts, WFI, UART, GPIO, accelerator, IRQC, wrong accesses |
| `fw/tests/soc/dma.S` | DMA test in the SoC (runs only with `ENABLE_DMA = 1`) |
| `fw/tests/soc/spi_pwm.S` | SPI and PWM test in the SoC |
| `fw/tests/soc/i2c.S` | I2C test in the SoC through a simulated slave |
| `tb/models/i2c_slave_model.v` | Simulated I2C slave at address 0x50, used by `tb_soc` and `tb_i2c_apb` |
| `scripts/soc_run.sh` | Runs one test on `tb_soc`, called from `make fw-soc` |
| `syn/constraints/soc.sdc` | SDC v1 of `soc_top`, shared by Genus, Innovus, Tempus and OpenSTA |

## 2. Chip pins

| Pin | Direction | Meaning |
| --- | --- | --- |
| `clk` | in | Single clock, fixed at 100 MHz (18 Nov), the course requirements ask for at least 50 MHz |
| `rst_n` | in | External reset, active low, asynchronous |
| `gpio_i[31:0]`, `gpio_o[31:0]`, `gpio_oe[31:0]` | in, out, out | GPIO. `gpio_oe = 1` is output, the tri-state pad is connected at chip level |
| `uart_rx`, `uart_tx` | in, out | UART 8N1, `BAUDDIV = 27` after reset: 115200 baud at 50 MHz, 230,400 baud at 100 MHz |
| `spi_sclk`, `spi_mosi`, `spi_cs_n`, `spi_miso` | out, out, out, in | SPI master, `spi_cs_n` defaults to 1 |
| `pwm_o` | out | PWM |
| `i2c_scl_i`, `i2c_scl_oe`, `i2c_sda_i`, `i2c_sda_oe` | in, out, in, out | I2C master, open drain. `*_oe = 1` makes the pad pull the line to 0, `*_oe = 0` releases it to the pull-up resistor. `*_i` is the real level on the line |

109 signal pins in total (5 SPI and PWM pins added on 07 Nov and 4 I2C pins on 10 Nov). This is the list for the pin plan.

## 3. Connection diagram

```text
 rst_n ─► reset_sync ─► rst_n_sync (every block)

 rv32_core ── instruction port ───────► imem_port (IMEM 4 macros + boot ROM)
     └─ data port ─► sys_bus ─┬─► imem_port (data port)
                              ├─► sram_wrap (DMEM 4 macros)
                              └─► apb_bridge ─┬─ slot 0 timer_apb ── irq_timer, irq_software, mtime ─► core
                                              ├─ slot 1 uart_apb ─── uart_rx/tx, irq ─► IRQC bit 0
                                              ├─ slot 2 gpio_apb ─── gpio_i/o/oe, irq ─► IRQC bit 2 (ENABLE_IO_IRQ = 1)
                                              ├─ slot 3 spi_apb ──── spi_sclk/mosi/miso/cs_n, irq ─► IRQC bit 3 (ENABLE_SPI = 1)
                                              ├─ slot 4 i2c_apb ──── i2c_scl_i/oe, i2c_sda_i/oe (ENABLE_I2C = 1)
                                              ├─ slot 5 pwm_apb ──── pwm_o (ENABLE_PWM = 1)
                                              ├─ slot 6 irqc_apb ─── irq ─► irq_external of the core
                                              ├─ slot 7 accel_apb ── irq ─► IRQC bit 1
                                              ├─ slot 8 dma_apb ──── irq ─► IRQC bit 4 (ENABLE_DMA = 1)
                                              ├─ slot 9 sysctrl_apb ── wdt_rst_n ─► u_rst, boot_lock ─► imem_port (ENABLE_SYSCTRL = 1)
                                              └─ slot 10 crc32_apb (ENABLE_CRC = 1)
 dma_apb ── master port ─► sys_bus master 1 (ENABLE_DMA = 1, round-robin arbiter)
```

## 4. Design points

### 4.1 Reset

- `reset_sync` has 2 flops. Asynchronous assert: when `rst_n` falls to 0, `rst_n_sync` falls to 0 immediately. Synchronous deassert: `rst_n_sync` rises to 1 on the second rising edge after `rst_n` rises to 1.
- Every block uses `rst_n_sync`, no block connects `rst_n` directly.
- The two flops are two separate registers, not merged into a vector. Merged, Verilator reports `SYNCASYNCNET`, because bit 0 acts as data while bit 1 acts as the asynchronous reset.
- SDC (section 4.7): only a false path from the `rst_n` pin into `u_rst`. The path from `u_rst/sync_q` to the reset pins of the other flops is checked for recovery/removal.
- Watchdog (`ENABLE_SYSCTRL = 1`): the input of `u_rst` is `rst_n & wdt_rst_n`. `wdt_rst_n` comes from a flop in `sysctrl_apb` and falls to 0 for 8 cycles on a watchdog reset. Every block still uses `rst_n_sync`. The path from that flop to the two flops of `u_rst` is checked by STA as a normal recovery/removal path. A second synchronizer `u_rst_por` (from the `rst_n` pin only, inside the existing `-from rst_n` false path) supplies reset to `RESET_CAUSE` and the pulse generator, so a watchdog reset does not clear them. With `ENABLE_SYSCTRL = 0`, `wdt_rst_n = 1` and the logic is the same as the earlier version.

### 4.2 Interrupts and timer

| Core port | Connected to |
| --- | --- |
| `irq_timer_i` | `timer_apb.irq_timer` (mtime ≥ mtimecmp) |
| `irq_software_i` | `timer_apb.irq_software` (MSIP) |
| `irq_external_i` | `irqc_apb.irq`. IRQC gathers the `irq` of UART (bit 0), accelerator (bit 1), GPIO (bit 2), SPI (bit 3), DMA (bit 4, when `ENABLE_DMA = 1`), the SYSCTRL watchdog (bit 5, when `ENABLE_SYSCTRL = 1`, connected 04 Dec) and mailbox 1 of `smp_apb` (bit 6, when `ENABLE_CORE1 = 1`). Bits 2 and 3 are 0 when `ENABLE_IO_IRQ = 0` |
| `mtime_i` | `timer_apb.mtime_o`, so the CSRs `time`, `timeh` read the correct mtime |

### 4.3 APB slots

| Slot | Block | Status |
| --- | --- | --- |
| 0 | Timer | Connected |
| 1 | UART | Connected |
| 2 | GPIO | Connected, `W = 32` |
| 3 | SPI | Connected when `ENABLE_SPI = 1` (default). Interrupt goes to IRQC bit 3 |
| 4 | I2C | Connected when `ENABLE_I2C = 1` (Tier 2, default since 10 Nov). No interrupt, no clock stretching |
| 5 | PWM | Connected when `ENABLE_PWM = 1` (default) |
| 6 | IRQC | Connected |
| 7 | Accelerator | Connected through `accel_apb` |
| 8 | DMA | Connected when `ENABLE_DMA = 1`. With `ENABLE_DMA = 0` the slot returns err |
| 9 | SYSCTRL (`0x2000_7000`) | Connected when `ENABLE_SYSCTRL = 1` (default). With `BOOT_LOCK = 1`, `req_we` of the IMEM data port is blocked, IMEM writes are dropped, with no bus error reported. Watchdog interrupt goes to IRQC bit 5 (04 Dec) |
| 10 | CRC32 (`0x2000_8000`) | Connected when `ENABLE_CRC = 1` (default) |
| 11 | Spinlock, mailbox (`0x2000_9000`) | Connected when `ENABLE_CORE1 = 1` (04 Dec). Mailbox 0 interrupts core 2, mailbox 1 goes to IRQC bit 6 |

A slot with no RTL or one disabled by a parameter has its `APB_EN` bit at 0, so `apb_bridge` returns err without creating an APB transaction. When SPI, PWM or I2C is disabled, `soc_top` does not instantiate the block but ties the slot to idle and keeps the output pins at their rest level (`spi_cs_n = 1`, I2C releases both lines, other pins 0), the same as for DMA.

Since 10 Nov all of the first 9 slots have a block. Later versions add slot 9 (SYSCTRL), 10 (CRC32) and 11 (spinlock, mailbox), for 12 slots in total (`SOC_APB_N`). To add a new block, a slot must be added in `soc_map.vh` and `apb_bridge`, then done the same way SPI, PWM, I2C were connected:

1. Instantiate the block, connect `psel[SOC_APB_<slot>]`, `penable`, `pwrite`, `paddr`, `pwdata`.
2. Connect `prdata`, `pready`, `pslverr` of the slot.
3. Add the slot bit to `APB_EN`, wrapped by a parameter `ENABLE_<block>`.
4. If the block has an interrupt: connect it to `irq_src` (a bit must be added in `soc_map.vh`).
5. Add the new pins to `soc.sdc` (IO delay) and update the pin plan.

### 4.4 Parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `ENABLE_M` | 1 | RV32M (rv32um passes) |
| `ENABLE_WFI_SLEEP` | 1 | WFI really puts the core to sleep |
| `ENABLE_DMA` | 1 | DMA and the second master of `sys_bus` (Tier 2). Enabled by default since 07 Nov |
| `ENABLE_SPI` | 1 | SPI master in slot 3 (Tier 1) |
| `ENABLE_PWM` | 1 | PWM in slot 5 (Tier 1) |
| `ENABLE_I2C` | 1 | I2C master in slot 4 (Tier 2). Enabled by default since 10 Nov |
| `GPIO_W` | 32 | Number of GPIO pins. `gpio_apb` lints clean only with 32 |
| `ENABLE_SYSCTRL` | 1 | SYSCTRL in slot 9 (level S2) |
| `ENABLE_CORE1` | `SOC_ENABLE_CORE1_DEFAULT` (0) | Second core and IMEM1 (level S3). `sys_bus` has 4 masters (0 core 1, 1 DMA, 2 core 2, 3 unused), 9 macros. Core 2 waits for `CORE1_CTRL.RUN`, and needs `ENABLE_SYSCTRL = 1`. Core 2 gets its own timer and software interrupts (`MTIMECMP1`, `MSIP1` of the Timer), and an external interrupt from mailbox 0 of `smp_apb`. Core 2 reads `mhartid = 0` like core 1, software tells the two cores apart by `RESET_PC`. Enable with `make ... CORE1=1` (`docs/spec/v2_map.md` section 7.1) |
| `ENABLE_CRC` | 1 | CRC32 in slot 10 |
| `ENABLE_IO_IRQ` | 1 | GPIO and SPI interrupts into IRQC bits 2, 3 |

IMEM and DMEM sizes come from `SOC_IMEM_BANK_W`, `SOC_DMEM_BANK_W` in `rtl/bus/soc_map.vh`.

### 4.5 DMA

- Registers in `docs/spec/periph.md` section 7. The DMA copies `LEN` words from `SRC` to `DST`, the address increases by 4 after each word, and it copies forward word by word so overlapping regions still give a defined result.
- Each word is one read then one write on `sys_bus`, full 4 bytes (`be = 4'b1111`). So the DMA can copy between DMEM, IMEM (through the data port) and APB regions accessed by word, such as the accelerator buffers.
- The next request is issued in the same cycle as a response (rule 3), so when only the DMA uses the bus, each word takes 2 cycles (`tb_dma_apb` checks this number).
- The core and the DMA share the bus through the round-robin arbiter of `sys_bus`. The whole bus has only 1 request waiting for a response, so when the CPU polls `STATUS` continuously, the DMA slows down. In `dma.S`, copying 64 words DMEM to DMEM takes 268 cycles when the CPU polls `STATUS`, while the CPU `lw`/`sw` loop takes 448 cycles. Waiting by interrupt (IRQC bit 4) instead of polling `STATUS` lets the DMA run at nearly 2 cycles per word.
- A bus error (unmapped address, `PSLVERR`) stops the DMA with `ERR = 1` and `DONE = 1`.

### 4.6 Edits to files of other blocks

| File | Edit | Reason |
| --- | --- | --- |
| `rtl/periph/timer_apb.v` | Add port `mtime_o = {mtime_hi, mtime_lo}` | The core needs `mtime_i` for the CSR `time`. Old behavior unchanged, `tb_timer_apb` still PASSES |
| `rtl/periph/gpio_apb.v` | Add a blank line at the end of the file | Verilator reports `EOFNEWLINE`, lint of `soc_top` FAILS |
| `rtl/periph/uart_apb.v`, `uart_fifo.v` | Add `` `timescale 1ns/1ps `` | Verilator reports `TIMESCALEMOD` because the other files all have it, lint of `soc_top` FAILS. `tb_uart_apb` still PASSES |

On 10 Nov, when I2C was integrated, further edits were made to the SPI and I2C files:

| File | Edit | Reason |
| --- | --- | --- |
| `rtl/periph/spi_apb.v` | Add back the `unused_ok` wire for `PWDATA[31:16]` | This wire was lost during the merge of main (13c3ea2), `lint-soc` FAILED in all 8 configurations |
| `rtl/periph/spi_apb.v` | MOSI comes from the flop `mosi_reg`. CPHA = 1: change the bit at the leading edge. CPHA = 0: as before | Before, MOSI changed exactly at the sampling edge when CPHA = 1 (mode 1, 3), violating hold on a real slave. Loopback does not reveal this bug |
| `rtl/periph/i2c_apb.v` | START releases SDA, raises SCL, and only then pulls SDA low | The old version pulled SDA low while SCL was low, so a repeated START after an ACK was not valid |
| `rtl/periph/i2c_apb.v` | Add `default` to `case (state)`, `unused_ok` wire for `PWDATA[31:16]`, `scl_i` | 3 lint warnings |
| `tb/unit/tb_spi_apb.v` | The edge monitor runs in all 4 modes: MOSI must not change at the same time as the sampling edge | The old version checked only mode 0. Replacing `mosi_reg` with the old MOSI makes the test FAIL in modes 1 and 3 |
| `tb/unit/tb_i2c_apb.v` | Rewritten with `tb/models/i2c_slave_model.v`: checks real bytes on the bus, ACK, NACK, repeated START, wrong address | The old version only counted SCL edges. With the old RTL the new test FAILS at the repeated START |
| `tb/unit/tb_pwm_apb.v` | Translate comments to English | Repo convention |
| `rtl/periph/i2c_apb.v` (12 Nov) | Move the FSM state `localparam`s out of `generate` | Genus reads Verilog-2001, so it reports `VLOGPT-9` and produces no netlist (`synth-soc`, `synth-block B=i2c_apb`). Verilator and iverilog accept it, so it is not seen in-house |
| `rtl/periph/spi_apb.v` (11 Nov) | `PRDATA` becomes a `wire`, assigned with `assign` in both `generate` branches | The `ENABLE_SPI = 0` branch used `always @(*)` with no trigger signal, giving X in simulation. The netlist is unchanged |

IRQC (`rtl/periph/irqc_apb.v`, `tb/unit/tb_irqc_apb.v`) follows the `gpio_apb` template and the registers fixed in `soc_spec.md` section 5. Bits are assigned by the `SOC_IRQ_*` macros added to `soc_map.vh`. `tb_irqc_apb` runs in `make unit-periph` together with the Timer, GPIO, UART testbenches (since 27 Oct).

### 4.7 Timing constraints (SDC v1)

File `syn/constraints/soc.sdc`. Each constraint has a comment giving the reason inside the file.

| Constraint | Value | Note |
| --- | --- | --- |
| Clock `clk` | Period 20 ns (50 MHz) in the file, duty 50% | One clock domain. The period is the variable `SOC_PERIOD`, and changing it changes the input and output max delay with it. The official netlist is synthesized with `PERIOD=9`, Tempus signoff uses `SOC_PERIOD` 10 ns (`docs/implementation/timing_results.md` section 5) |
| Uncertainty | Setup 0.15 ns, hold 0.08 ns | Same as Lab 01 and `accel.sdc` |
| Clock transition | 0.08 ns | Used only before CTS, after CTS the tool uses the real clock |
| Input delay | Max 4.8 ns, min 0.3 ns for `gpio_i[*]`, `uart_rx`, `spi_miso`, `i2c_scl_i`, `i2c_sda_i` | Max equals 24% of the period as in the Lab |
| False path on input pins (19 Nov) | `set_false_path -from` for `gpio_i[*]`, `uart_rx`, `i2c_scl_i`. `set_false_path -hold -from` for `spi_miso`, `i2c_sda_i` | `gpio_i`, `uart_rx` are asynchronous and go straight into a 2-flop synchronizer, so checking setup and hold at the first flop is meaningless. `i2c_scl_i` is read by nothing. `spi_miso`, `i2c_sda_i` are still checked for setup, but they change only at least 1 clock cycle after the sampling edge (MISO changes at the opposite SCLK edge, SDA changes only while SCL is low), so the hold check is dropped. Added after the cross-corner check reported 50 false hold violations in the slow corner |
| Output delay | Max 4.0 ns, min 0.2 ns for `gpio_o[*]`, `gpio_oe[*]`, `uart_tx`, the SPI pins, `pwm_o`, `i2c_scl_oe`, `i2c_sda_oe` | Max equals 20% of the period. Every output comes from a flop (`i2c_*_oe` through 1 inverter gate) |
| Input slew, output load | `set_input_transition 0.1`, `set_load -pin_load 0.05` | No library cell name is given, so it runs on both GPDK45 and Nangate45 |
| Reset | `set_false_path -from rst_n`, with input delay 0 | `rst_n` goes only into the reset synchronizers: `u_rst` (through an AND gate with `wdt_rst_n` of SYSCTRL) and `u_rst_por`. The path from the `wdt_rst_n` flop into `u_rst` is a normal path, checked for recovery and removal. The deassert path from `u_rst` to the flop reset pins is a normal path, the tool checks recovery and removal |
| Design rules | `set_max_transition 0.5`, `set_max_fanout 32` for the whole design | Added 30 Oct so Genus buffers nets with large fanout. The reset network also needs `ideal_seq_async_pins false` in `synth_soc.tcl` (31 Oct), see the note below this section |

Differences from `accel.sdc`:
- `remove_from_collection` is not used, because OpenSTA does not have this command. Ports are listed by name.
- `set_driving_cell -lib_cell INVX2` is not used, because `INVX2` is a GPDK45 cell name and does not exist in Nangate45.

To see recovery and removal:
- Tempus, Innovus: `report_timing -check_type recovery` and `-check_type removal`.
- OpenSTA: `report_checks -path_group asynchronous` (OpenSTA 3.1 enables this check by default).

SDC check results (OpenSTA in-house 26 Oct, Genus and Tempus at the university 29-31 Oct) are in `docs/implementation/timing_results.md`. Summary: 0 unconstrained endpoints. The reset network `rst_n_sync` (fanout about 3500) is buffered by Genus only when `set_max_fanout` is in the SDC and `ideal_seq_async_pins false` is in `synth_soc.tcl` (31 Oct). The latest pre-layout numbers are in `docs/implementation/timing_results.md` section 1, post-layout in section 6.

## 5. In-house verification

```sh
scripts/eda.sh run "make lint-soc"   # Verilator -Wall, 8 configurations ENABLE_M x ENABLE_WFI_SLEEP x ENABLE_DMA and 1 configuration with SPI, PWM, I2C, DMA disabled
scripts/eda.sh run "make fw-soc"     # smoke, hazard, soc.S, bus.S, dma.S, spi_pwm.S, i2c.S, riscv-tests on soc_top
```

Results on 10 Nov (DMA and I2C enabled by default). `fw-soc` builds M0W0 with `ENABLE_DMA = 0` and M1W1 with `ENABLE_DMA = 1`, so both ways are run:

| Command | Result |
| --- | --- |
| `make lint-soc` | 0 warnings in all 9 configurations (8 combinations of `ENABLE_M` x `ENABLE_WFI_SLEEP` x `ENABLE_DMA` and 1 configuration with SPI, PWM, I2C, DMA disabled) |
| `make fw-soc` | 131/131 PASS: `smoke`, `hazard`, `soc`, `bus`, `spi_pwm`, `i2c`, rv32ui, rv32mi (M0W0 and M1W1), rv32um and `dma` (M1W1) |
| `make unit-bus` | 11/11 PASS, including `tb_dma_apb` and the round-robin check of `tb_sys_bus`. Since 01 Dec there is also `tb_sys_bus` with 4 masters (two-core bus). Since 02 Dec the round-robin order is checked with both 2 and 4 masters (the winner must be the first waiting master after the one accepted last time), and a fixed-priority arbiter FAILS. Since 02 Dec there is also `tb_imem_port` in the IMEM1 configuration. Since 03 Dec there is also `tb_sys_bus` with 4 masters and the IMEM1 slave (`ENABLE_IMEM1 = 1`) |
| `make sim-boot` | PASS, `tb_boot` uses the `soc_top` defaults so it includes the DMA |
| `make sta-soc-nangate` | Yosys no latches, all 8 macros present, 0 unconstrained. Nangate45 area 61,561 µm² with I2C (earlier runs in `docs/implementation/timing_results.md` section 2) |
| Other tests | `fw-bus` 124/124, `lint-all`, `eda.sh check` still PASS |

`tb_soc` checks the reset synchronizer before running the program: releasing reset mid-cycle makes `rst_n_sync` rise to 1 exactly on the second edge, and pulling reset low mid-cycle makes `rst_n_sync` fall to 0 immediately.

`tb_soc` loops `uart_tx` back to `uart_rx`. The 8N1 decoder of the tb reads `uart_tx` at the current `BAUDDIV`, prints the characters to the log and reports FAIL if a start bit or stop bit is wrong.

`soc.S` checks:

- Timer: mtime runs, the CSRs `time`/`timeh` match mtime after writing `MTIME_LO`/`MTIME_HI`.
- A timer interrupt wakes WFI: with `ENABLE_WFI_SLEEP = 1` the core sleeps 286 cycles.
- Software interrupt through MSIP, the handler clears the interrupt source at the peripheral.
- UART: `CTRL`, `BAUDDIV` after reset, sends "soc ok" through TX and receives it fully at RX, with no OVR, FE, TXOVF flags. The log prints "soc ok".
- GPIO: `DIR`, `DATA_OUT`, `DATA_IN` read back through the tb pad, writing `DATA_IN` gives a store access fault.
- Accelerator: 4x4 matrix multiplication gives the precomputed result.
- IRQC: reset values, `ENABLE` keeps only `SOC_IRQ_N` = 7 bits by default (6 bits before the mailbox source, 5 bits before 04 Dec), `PENDING` shows the accelerator source even when `ENABLE` is off and there is no interrupt, turning `ENABLE` on gives an external interrupt (`mcause = 0x8000000B`). External interrupt from the UART on byte reception (`RXIE`), the handler reads `DATA` to clear it. The handler is entered exactly once each time.
- `sb` to the UART, writing `PENDING` of IRQC, unknown offsets of Timer, UART, IRQC give an access fault.

`dma.S` checks: reset values, `LEN = 0`, DMEM to DMEM copy compared with the CPU loop (cycle counts printed to the UART), DMEM to the accelerator A/B buffers and then the C_BUF result back to DMEM, DMA writing to IMEM, CPU reading and writing DMEM while the DMA runs, writing `SRC` while busy is ignored, DMA interrupt through IRQC, bus error and unknown offsets.

`tb_dma_apb` checks the DMA alone with a slave model that has wait states and random delay: 200 random copies (with overlap), bus rules 1 and 3 at the master port, bus error on read and on write, `LEN = 0`, write while busy, write 1 to clear, `irq`, 2 cycles per word.

15 bugs were injected into the DMA and the DMA connection (issue a request before ready, issue a request while a response is pending, wrong word count, no address increment, ignore a read error, allow a write while busy, START does not clear ERR, `LEN = 0` still runs, `irq` ignores `IRQ_EN`, `be` missing bytes, `wdata` not held, write 1 to clear the wrong bit, disable the DMA slot, DMA interrupt left open, DMA master `err` left open). All 15 were caught.

4 bugs were injected into the I2C connection (10 Nov): swap `i2c_scl_oe` and `i2c_sda_oe`, `i2c_sda_i` stuck at 1, `i2c_scl_oe` left open, disable the I2C slot. `i2c.S` caught all 4.

22 bugs were injected into copies of `soc_top`, `reset_sync` and `irqc_apb`: mtime tied to 0, `irq_timer` left open, `irq_software` left open, disable the GPIO slot, `gpio_i` left open, Timer takes the PSEL of GPIO by mistake, disable the accelerator slot, disable the UART slot, `uart_rx` left open, `uart_tx` left open, UART takes the PSEL of GPIO by mistake, reset with only 1 flop, reset assert made synchronous, core uses an unsynchronized reset, disable the IRQC slot, `irq_external` left open, accelerator bit left open, UART bit left open, swap the UART and accelerator bits, IRQC ignores `ENABLE`, allow a write to `PENDING`, `ENABLE` resets to 1. `tb_soc` caught all 22.

## 6. Remaining items

- GPIO has no interrupt output yet, bit 2 of IRQC is tied to 0 (completed 30 Nov: GPIO and SPI interrupts go into IRQC bits 2, 3).
- I2C has no clock stretching (`i2c_scl_i` is unused) and no interrupt. A slave that stretches SCL will cause errors.
- Removal slack of the reset network is small: 28 ps before layout (12 Nov, `docs/implementation/timing_results.md` section 1) and 29 ps after the trial route (`docs/implementation/place_and_route.md` section 4), 33 ps on the trial layout with a 420 µm core (`docs/implementation/timing_results.md` section 6), 23 ps after route and 19 ps after CTS on the official `_p9` layout (19 Nov). Removal is positive in all 4 views, but the margin is still thin, so it stays under watch.
- GLS with the real `sram_2k_macro.v` (completed 19 Nov): Xcelium was run on the official netlist, 71/71 PASS (`docs/implementation/gate_level_simulation.md`).
