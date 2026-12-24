# Chapter Y. SoC system: bus, memory, `soc_top`, DMA, SDC, synthesis and STA

**Draft (V2-18).** This chapter describes the system around the core: bus, memory, `soc_top`, DMA, timing constraints, Genus synthesis and Tempus STA. Sections Y.1 to Y.13 cover V1, and section Y.14 covers V2. Every number cites its source file in the repo. The official numbers are those run at the university (GPDK45, Genus 21.10, Tempus 23.14). Numbers run at home (Yosys, Nangate45, OpenSTA) only show trends.

Citation conventions:

- "bus_mem section x" is `docs/design/bus_and_memory.md`, "soc_top section x" is `docs/design/soc_top_integration.md`.
- "sta section x" is `docs/implementation/timing_results.md`, "macro section x" is `docs/design/sram_macro_flow.md`.
- The SoC spec is at `docs/spec/soc_spec.md`, and the peripheral registers are at `docs/spec/periph.md`.

V1 is the RTL of tag `v1-signoff`, with the final `route_trim` layout, signed off at 100 MHz (STA-06).

## Y.1 Overview

![Blocks on the layout](../figures/s63eco3_blocks_drawn.png)

*Figure Y.1. Standard cells colored by block on the final `s63eco3` layout. Red is the core, teal is the accelerator, orange is the DMA, green, pink, light yellow and white are peripherals, magenta is the bus and APB, yellow is the boot ROM, gray is buffers. The large boxes are the 8 SRAM macros.*

Connection diagram (soc_top section 3):

![SoC overall architecture](../figures/soc_arch.svg)

*Figure Y.2. Overall architecture of `soc_top`, default single-core configuration of V2. APB slots follow `rtl/bus/soc_map.vh`, and slots 9 and 10 are added in V2. The figure is generated from `docs/figures/soc_arch.py`.*

The chip has one clock domain `clk` and one active-low external reset `rst_n`. There are 109 signal pins in total: 32-bit GPIO (in, out, output enable), UART, SPI, PWM, open-drain I2C (soc_top section 2).

The memory has 8 `sram_2k_macro` macros (4 KB each): 16 KB IMEM and 16 KB DMEM. The 1 KB boot ROM is built from logic.

## Y.2 Address map

![Address map](../figures/addr_map.svg)

*Figure Y.3. Address map of the default single-core V2 configuration, following `rtl/bus/soc_map.vh`. The figure is generated from `docs/figures/addr_map.py`.*

`sys_bus` selects the slave with `addr[31:28]` (bus_mem section 3).

| Region | Slave | Condition, otherwise an error is returned |
| --- | --- | --- |
| 0x0 | IMEM (data port of `imem_port`) | offset < 16 KB |
| 0x1 | DMEM | offset < 16 KB |
| 0x2, 0x3, 0x4 | `apb_bridge` | The bridge decodes the slot itself |
| Others | Error slave | Always an error |

APB slots:

| Address | Slot | Block |
| --- | --- | --- |
| 0x2000_0000 + n × 0x1000, n = 0..6 | 0 to 6 | Timer, UART, GPIO, SPI, I2C, PWM, IRQC |
| 0x3000_0000 | 7 | Accelerator (`accel_apb`) |
| 0x4000_0000 | 8 | DMA (`dma_apb`) |

The boot ROM at 0x0001_0000 is the reset vector of the core. The data bus cannot read the boot ROM, only the instruction port can.

All address constants are in one file, `rtl/bus/soc_map.vh`. The bus, the APB bridge, `soc_top` and the firmware all take them from here, so they cannot disagree.

## Y.3 System bus `sys_bus`

The protocol is the valid/ready protocol of the core (`docs/spec/core.md` section 5.1). The response arrives at least 1 cycle after the request is accepted. The timing diagram is in `docs/timing_bus.md`.

Design points (bus_mem section 4.1):

- **The whole bus has only 1 outstanding request.** A new request is accepted when the bus is idle or in the same cycle as a response. With 1 master no cycle is lost compared with a direct connection, and back-to-back loads still run at 1 instruction per cycle.
- **Round-robin arbiter** between the core (master 0) and the DMA (master 1). When the slave has not yet accepted the request (wait state of SB, SH), the grant is held for that master. This way the slave always sees the request held steady until it accepts.
- **The bus error is per master** and is 0 when there is no response. The core reads the error signal without ANDing it with valid, so the bus must mask it itself.
- **There is no combinational path from slave ready to slave valid.** This avoids combinational loops when many slaves are connected.
- An unmapped address goes to the error slave, which returns an error in the next cycle. The core turns this error into an access fault.

The parameter `N_MASTER` accepts 1, 2 or 4. V1 uses 2. The 4-master version is already available for V2.

## Y.4 APB bridge `apb_bridge`

- Converts a bus request into an APB3 transaction with two phases, SETUP and ACCESS, waits for `PREADY`, and returns `PSLVERR` as a bus error.
- 9 `PSEL` slots. `PADDR` is a 12-bit offset inside the slot.
- The bridge returns an error without creating an APB transaction when: the address belongs to no slot, the slot is disabled by a parameter (`APB_EN = 0`), or the access is not a full word (`be != 4'b1111`).
- APB3 has no `PSTRB`, so firmware accesses peripherals with `lw` and `sw`. For example, `putchar` must write the UART with `sw`.

When a peripheral is disabled by a parameter (`ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C`, `ENABLE_DMA`), `soc_top` does not instantiate that block, ties the slot to the idle state and keeps the output pins at their rest level.

## Y.5 Memory

### SRAM macro

| Parameter | Value |
| --- | --- |
| Name | `sram_2k_macro` |
| Organization | 1024 words × 32 bits = 4 KB, 1 read/write port |
| Size | 80 × 100 µm |
| Pins | `CLK`, `CEN`, `WEN` (active low), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Byte write | Not available |
| `CLK` to `Q` | 1.20 ns |
| Setup, hold | Setup 0.30 to 0.40 ns, hold 0.20 ns |
| Corner of `.lib` | Typical only (1.0 V, 25 °C) |

Source: macro section 1 and section 6.

### Wrapper (bus_mem section 4.2)

- `sram_array` combines 4 macros into 16 KB. The high address bits select the macro. Only the selected macro has `CEN = 0`, and the other macros are off to save power.
- The `Q` select mux uses the select bits **latched in the read cycle**, because `Q` comes out in the next cycle.
- `sram_wrap` is the slave of DMEM. A read and SW take 1 cycle. SB and SH must read, modify and write in 2 cycles because the macro has no byte write.
- A write returns `rsp_rdata = 0`. After the write cycle, `Q` of the real macro keeps the old value and not the data just written, so the wrapper does not use `Q` at that time.
- `imem_port` shares the 4 IMEM macros between the instruction port and the data bus. The bus has priority and the instruction port stalls for 1 cycle. Instruction fetch from the boot ROM is not blocked by the bus.
- The 1 KB boot ROM holds the UART bootloader. If pin `gpio_i[0] = 0` it jumps straight to IMEM, and if it is 1 it loads the program over UART (`docs/design/boot_rom_and_loader.md`).

The macro model at home (`tb/models/sram_2k_macro.v`) has exactly the name and pins of the real macro. It makes `Q` go to X on a write, which is stricter than the real macro. On the server, GLS uses the real model from the PDK.

## Y.6 `soc_top`

### Reset (soc_top section 4.1)

- `reset_sync` has 2 flops. Asserted asynchronously: when `rst_n` goes to 0, `rst_n_sync` goes to 0 immediately. Deasserted synchronously: `rst_n_sync` goes to 1 on the second rising edge.
- Every block uses `rst_n_sync`, and no block is wired directly to `rst_n`.
- The two flops are two separate registers and not merged into a vector, because merging makes Verilator report `SYNCASYNCNET`.
- `tb_soc` checks the synchronizer before running programs: when reset is released in the middle of a cycle, `rst_n_sync` rises exactly on the second edge.

### Interrupts (soc_top section 4.2)

| Core port | Connected to |
| --- | --- |
| `irq_timer_i` | Timer, when mtime ≥ mtimecmp |
| `irq_software_i` | Timer, MSIP register |
| `irq_external_i` | IRQC, which collects UART (bit 0), accelerator (bit 1), DMA (bit 4) |
| `mtime_i` | mtime of the Timer, so that the CSR `time` reads correctly |

IRQC was written by Phát (RTL-11), with registers per `soc_spec.md` section 5.

### Parameters (soc_top section 4.4)

| Parameter | Default | Meaning |
| --- | --- | --- |
| `ENABLE_M` | 1 | RV32M |
| `ENABLE_WFI_SLEEP` | 1 | WFI puts the core to real sleep |
| `ENABLE_DMA` | 1 | DMA and the 2nd master of `sys_bus` |
| `ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C` | 1 | Peripherals in slots 3, 5, 4 |

The IMEM and DMEM sizes come from `soc_map.vh` (0 is 1 macro, 1 is 2 macros, 2 is 4 macros).

## Y.7 DMA (`dma_apb`, RTL-15)

- Copies `LEN` words from `SRC` to `DST`, and the address increases by 4 after each word. The copy goes word by word, so overlapping regions still give a deterministic result.
- Each word is one read followed by one write on `sys_bus`, all 4 bytes. So the DMA can copy between DMEM, IMEM and the accelerator word buffers.
- The next request is issued in the same cycle as the response. When only the DMA uses the bus, each word takes 2 cycles.
- A bus error stops the DMA with `ERR = 1` and `DONE = 1`. The interrupt goes through IRQC bit 4.

Performance in `dma.S` (soc_top section 4.5):

| Way to copy 64 words from DMEM to DMEM | Cycles |
| --- | --- |
| `lw`, `sw` loop of the core | 448 |
| DMA, core polls `STATUS` continuously to wait | 268 |
| DMA, core waits by interrupt | About 2 cycles per word |

When the core polls `STATUS` continuously, the two masters compete for a bus with only 1 outstanding request, so the DMA slows down. When waiting by interrupt, the DMA has the bus almost to itself.

## Y.8 Verification of the system part

| Command | What it checks | Result |
| --- | --- | --- |
| `make lint-bus` | Verilator `-Wall`, 13 configurations | 0 warnings |
| `make lint-soc` | 9 configurations of `soc_top` | 0 warnings |
| `make unit-bus` | `sys_bus`, `apb_bridge`, `sram_wrap`, `imem_port`, `dma_apb` | PASS on every run |
| `make fw-bus` | Real core running on the bus and simulated macros | 124/124 PASS |
| `make fw-soc` | `soc.S`, `dma.S`, `spi_pwm.S`, `i2c.S`, `bus.S`, riscv-tests on `soc_top` | 131/131 PASS |
| `make sim-boot` | Program load over UART | PASS |
| GLS on the server | Official netlist, Xcelium | 71/71 PASS, including post-layout SDF and both the max and min corners (`docs/implementation/gate_level_simulation.md`) |

Source: bus_mem section 5, soc_top section 5, `docs/verification/regression.md`.

The unit testbenches use slaves with wait states and random delay, and compare data and errors against a reference model. `tb_sys_bus` checks the round-robin order: when several masters wait at once, the winner must be the first waiting master after the master just accepted. The fixed-priority arbiter version FAILs. `tb_dma_apb` runs 200 random copies with overlapping regions.

**Fault injection** to check the sensitivity of the testbenches:

| Part | Faults injected | Caught |
| --- | --- | --- |
| Bus, APB bridge, wrapper, `imem_port`, boot ROM | 22 | 21 (the remaining fault is logically equivalent) |
| DMA and the DMA connections | 15 | 15 |
| `soc_top`, `reset_sync`, IRQC | 22 | 22 |
| I2C connections | 4 | 4 |

The fault not caught is "latch the macro select bit on writes too". This fault is logically equivalent, because after the write cycle the wrapper does not use `Q`.

### Code coverage of `soc_top` (V1)

Coverage was measured with Verilator on `tb_soc` with 74 programs (`make cov-soc`), on the V1 RTL of 17/11. SYSCTRL and CRC32 were added in V2 so they are not in this run, and the V2 numbers are in the next section. The accelerator is also checked with UVM and functional coverage, see section W.2.

Whole `soc_top`: Line 95.4% (354/371), toggle 80.4% (18,112/22,532).

| Block | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core` | 98.0% | 81.0% |
| `rv32_alu`, `rv32_lsu_align`, `rv32_muldiv` | 100% | 100% / 100% / 99.9% |
| `rv32_decoder` | 92.0% | 99.5% |
| `rv32_csr` | 96.4% | 55.0% |
| `rv32_btb` | 100% | 43.1% |
| `sys_bus`, `apb_bridge`, `sram_wrap` | 100% | 94.6% / 95.4% / 99.3% |
| `dma_apb` | 95.0% | 64.1% |
| `accel_wrapper`, `accelerator_top`, `pe` | 95.0% / 87.5% / 100% | 98.0% / 99.9% / 99.3% |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 100% | 68.2% / 95.9% / 64.2% |
| `uart_apb` | 90.0% | 65.7% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 87.5% / 90.0% / 82.4% | 59.5% / 34.1% / 61.2% |

Toggle is low in some blocks mainly because the high bits of counters and wide registers do not flip in the test programs. The analysis of each uncovered line is in `docs/verification/regression.md`.

### Code coverage and SVA of V2

Measured on 17/12 on the submitted V2 RTL (one 3-stage core, no EXTRA block), also with `make cov-soc`. 88/88 programs PASS: 82 programs that already ran GLS with SDF, 5 boundary tests added on 10/12, and `cov_gaps.S` written specifically for the missing cases (DMA read hitting an error, instruction fetch error, invalid SYSTEM instruction, UART off in both directions, DMA competing for the bus with `sb` and `sh`).

| Test set | Line | Toggle |
| --- | ---: | ---: |
| 82 GLS programs | 95.4% (772/809) | 79.9% (19,281/24,130) |
| All 88 programs | **96.9%** (784/809) | **81.0%** (19,539/24,130) |

The Verilator version of this run (5.055) splits line points differently from the V1 run, so do not compare the line percentages between the two tables directly.

| Block | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core` | 98.6% | 82.7% |
| `rv32_alu`, `rv32_lsu_align`, `rv32_muldiv` | 100% / 100% / 93.8% | 100% |
| `rv32_decoder` | 97.0% | 99.5% |
| `rv32_csr` | 96.4% | 58.4% |
| `rv32_btb` | 100% | 43.9% |
| `sys_bus`, `apb_bridge`, `sram_wrap` | 100% / 95.7% / 100% | 86.4% / 95.1% / 99.5% |
| `dma_apb` | 100% | 66.2% |
| `accel_wrapper`, `accelerator_top`, `pe` | 98.1% / 92.9% / 100% | 98.7% / 100% / 100% |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 97.1% / 100% / 100% | 57.3% / 86.1% / 72.1% |
| `sysctrl_apb`, `crc32_apb` | 100% | 97.4% / 94.6% |
| `uart_apb` | 91.5% | 68.1% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 97.4% / 92.9% / 94.3% | 69.8% / 36.4% / 63.8% |

12 lines are still not reached. 7 lines are unreachable `default` branches, and 1 line is used only when `ENABLE_HPM = 1`. The other 4 lines are real cases of UART (waiting for the line after a framing error) and I2C (a standalone STOP, START with READ).

**SVA.** `tb/sva/soc_sva.sv` attaches assertions to `sys_bus`, `apb_bridge`, `rv32_core`, `dma_apb`, `sysctrl_apb` and `uart_fifo` with `bind`, without changing the RTL. The assertions check the bus valid/ready rules, the APB3 protocol, writes to `x0`, the PC after a trap, DMA error handling, the boot lock, the watchdog and the FIFO. None of the 88 programs has a violation. Two cases never happened in this run: APB with wait states (every slave has `PREADY = 1`) and fetching data when the FIFO is empty.

14 faults were injected into a copy of the RTL, and SVA caught 12. Of these, 2 faults were seen only by SVA while the SoC-level self-checking tests still PASS: the bus returning a nonzero `rdata`, and the UART FIFO receiving when full. The two faults SVA did not catch were caught by `tb_sys_bus` and `tb_apb_bridge`.

Source: `docs/verification/regression.md`, `appendix/cov_soc_v2/`.

## Y.9 Timing constraints (`soc.sdc`)

One SDC file is shared by Genus, Innovus, Tempus and OpenSTA. Each constraint has a comment with its reason in the file itself (soc_top section 4.7).

| Constraint | Value | Reason |
| --- | --- | --- |
| Clock `clk` | Variable `SOC_PERIOD`, duty 50% | One clock domain. Synthesis 9 ns, signoff 10 ns |
| Uncertainty | Setup 0.15 ns, hold 0.08 ns | Same as Lab 01 |
| Clock transition | 0.08 ns | Used only before CTS |
| Input delay | Max 24% of the period, min 0.3 ns | Same as Lab |
| Output delay | Max 20% of the period, min 0.2 ns | Every output comes from a flop |
| Input slew, output load | `set_input_transition 0.1`, `set_load -pin_load 0.05` | No cell name is written, so it runs on both GPDK45 and Nangate45 |
| Reset | `set_false_path -from rst_n` | `rst_n` goes only into the 2 flops of `u_rst`. The path from `u_rst` to the reset pins of the flops is a normal path, checked for recovery and removal |
| Asynchronous input pins | False path for `gpio_i`, `uart_rx`, `i2c_scl_i`. Hold false path for `spi_miso`, `i2c_sda_i` | See below |
| Design rules | `set_max_transition 0.5`, `set_max_fanout 32` | So that Genus buffers the reset network |

The false paths on the input pins were added on 19/11. The first multi-corner STA run reported 50 hold paths at -0.199 ns in view `av_hold_slow`, all from input pins. These are false violations:

- `gpio_i` and `uart_rx` are asynchronous and go straight into a 2-flop synchronizer.
- `spi_miso` changes only on the SCLK edge opposite to the sampling edge, and `i2c_sda_i` changes only when SCL is low. Both change at least 1 clock cycle after the sampling edge, so setup is still checked but hold is not.

The fix is in the SDC, with no re-synthesis or re-PnR. After the fix, there are 0 violations in all 4 views (sta section 6).

## Y.10 Genus synthesis

![Flow from RTL to GDS](../figures/flow_rtl2gds.svg)

*Figure Y.4. Flow from RTL to GDSII and the checks after each stage. The figure is generated from `docs/figures/flow_rtl2gds.py`.*

### Flow (`syn/scripts/synth_soc.tcl`)

Following Lab 01: pre-synthesis check, `syn_generic`, `syn_map`, `syn_opt`, post-synthesis check, write files.

SoC-specific points:

- Read the `.lib` of the macro together with the cell library. The macro is a black box with timing.
- **Scan flops are blocked in two layers.** Layer 1: every `SDFF*` cell is `dont_use`. Layer 2: after synthesis, search the netlist for `SDFF*`, and report ERROR if any is found.
- **Macro count.** The netlist must have exactly 8 `sram_2k_macro`, otherwise ERROR.
- **Keep every flop** (flop merging, constant flop removal and unloaded flop removal are turned off) so that LEC can compare 1:1 with the RTL. Keeping flops increases the area by 0.56%.
- **Clock gating** is turned on before `elaborate`, with at least 4 flops per ICG.
- **The reset network is buffered.** By default Genus treats asynchronous reset pins as ideal, so the `u_rst` flop drives about 3,500 pins directly, with recovery -25 ns (30/10). Setting `ideal_seq_async_pins false` together with `set_max_fanout 32` makes Genus build a buffer tree, the flop drives only the 7 cells at the head of the tree, and recovery is +18.3 ns (31/10).

### Netlist history (sta section 1)

| Date | Netlist | Flop / ICG | Setup | Recovery | Removal | Standard cell (µm²) |
| --- | --- | --- | --- | --- | --- | --- |
| 29/10 | First Genus | 3574 / 112 | +2.179 | Not checked | Not checked | 52,757 |
| 30/10 | Keep flops for LEC | 3663 / 115 | +2.071 | -25.261 | +7.022 | 53,408 |
| 31/10 | Buffered reset network | 3663 / 115 | +2.392 | +18.292 | +0.006 | 53,889 |
| 12/11 | With DMA, SPI, PWM, I2C | 4079 / 137 | +0.529 | +18.281 | +0.028 | 58,843 |
| 14/11 | **Official**, Genus 9 ns, Tempus 10 ns | 4068 / 136 | +0.978 | +8.677 | +0.020 | 60,188 |

The rows up to 12/11 are at 20 ns. From 30/10 on, setup, recovery and removal are Tempus numbers. Slack is in ns.

### Period sweep to find F_max (STA-03, sta section 4)

| Period (ns) | MHz | WNS | Standard cell (µm²) | Critical path |
| --- | --- | --- | --- | --- |
| 10 | 100 | +3.7 ps | 59,624 | IMEM → `if_pc_q` |
| 9 | 111 | +0.7 ps | 60,188 | `u_muldiv` → `wb_result_q` |
| 5 | 200 | 0 | 65,708 | IMEM → `if_pc_q` |
| 4.5 | 222 | -0.208 ns | 70,722 | IMEM → `CEN` pin of the IMEM macro |

**F_max after synthesis is about 200 MHz.** The critical path is always inside the core and passes through the IMEM macro. At 4.5 ns the path goes from `Q` of the IMEM macro, through the ALU and the branch compare, and back to the `CEN` pin of the same macro. The macro takes 1.20 ns at the start and 0.40 ns of setup at the end (macro section 6).

### Clock gating (sta section 5)

Same RTL, same 9 ns, only `CG` differs:

| Metric | CG=0 | CG=1 | Difference |
| --- | --- | --- | --- |
| Standard cell (µm²) | 66,337 | 60,188 | **-9.3%** |
| Gated flops | 0 | 3880/4068 (95.4%) | |
| Genus power (mW) | 2.062 | 0.817 | **-60.4%** |

The area drops because 136 ICGs replace about 3,900 feedback muxes of flops with enable. The power drops mainly in the internal part of the flops (1.361 down to 0.347 mW). The power numbers use default activity and are only for comparing the two versions.

### Synthesis per block (STA-02, sta section 3)

Period 20 ns, clock gating on. The area of `imem_port` and `sram_wrap` includes 4 macros.

| Block | Area (µm²) | Flop | ICG |
| --- | --- | --- | --- |
| `sys_bus` | 585.2 | 3 | 0 |
| `apb_bridge` | 1,435.0 | 94 | 4 |
| `dma_apb` | 2,318.8 | 191 | 7 |
| `imem_port` | 33,649.8 (logic 1,649.8) | 38 | 1 |
| `sram_wrap` | 32,725.5 (logic 725.5) | 5 | 0 |
| `irqc_apb` | 105.0 | 6 | 1 |

The logic of the bus and memory is small: `sys_bus`, `apb_bridge` and the logic of the two wrappers add up to about 4,400 µm², about 7% of the standard cells of the SoC. All blocks: 0 scan flops, 0 latches, 0 unconstrained, setup met.

## Y.11 Tempus STA

### Choosing the period (STA-04, sta section 5)

Tempus before layout, ideal clock:

| Netlist | SDC | Setup WNS (number of violating paths) |
| --- | --- | --- |
| 9 ns | 9 ns | -0.022 (31) |
| 9 ns | 10 ns | **+0.978 (0)** |
| 10 ns | 10 ns | -0.009 (1) |

The netlist synthesized at 10 ns was already negative right before PnR. The 9 ns netlist checked at 10 ns has almost 1 ns of slack. **Decision: synthesis and PnR at 9 ns, signoff at 10 ns (100 MHz).** The 1 ns margin is reserved for wire delay and clock skew.

Before CTS, hold has about 1,200 violating paths, the worst at -0.141 ns, at the `CEN` pin of the IMEM macro and at directly connected flop pairs. This is hold with an ideal clock. Innovus fixes it after CTS.

### After layout (STA-05, STA-06, sta section 6)

Tempus reads the Innovus netlist and SPEF, with a propagated clock. `VIEWS=cross` checks 4 views: setup and recovery at slow and fast, hold and removal at fast and slow. The server has only slow and fast `.lib` for the standard cells, one RC corner, and the macro has only the typical corner. This is the maximum multi-corner level possible with the current PDK.

| Layout | Period | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `_p9` after CTS, 4 views | 10 ns | +0.984 | +0.020 | +7.378 | +0.019 |
| `_p9` after route, 4 views | 10 ns | +0.977 | +0.020 | +7.434 | +0.023 |
| **Final layout `route_trim`, 4 views (signoff)** | **10 ns** | **+0.977** | **+0.020** | **+7.434** | **+0.023** |

0 violations in every kind of check. Setup after layout (+0.977) is almost equal to before layout (+0.978), which means wire delay and skew fit well inside the 1 ns margin.

**F_max after layout.** Tempus on the post-route SPEF at 9, 8.5 and 8 ns gives setup of -0.023, -0.523, -1.023 ns on the same critical path. The smallest period is 9.023 ns, so **F_max after layout is about 110.8 MHz**. Signoff at 100 MHz has about 10% slack.

Do not use 200 MHz and 110.8 MHz to compute the degradation caused by layout. The two numbers were measured on two different netlists: the 200 MHz number is a separate netlist synthesized at 5 ns, and the 110.8 MHz number is the 9 ns netlist that went through layout (`docs/evaluation/ppa_results.md` section 3).

The critical path after layout at 10 ns: from `Q` of IMEM macro bank 3 to `u_muldiv.p_lo_q_reg[48]`. The worst removal is at pin `RN` of `u_muldiv.p_hi_q_reg[33]`.

### Removal of the reset network

Removal is always positive but the margin is thin at every step:

| Step | Removal (ps) |
| --- | --- |
| Before layout (12/11) | 28 |
| Trial route (12/11) | 29 |
| `_p9` after CTS | 19 |
| Final layout | 23 |

Removal is positive in all 4 views, but the margin is only about 20 ps, so it is tracked in every STA run.

## Y.12 Main decisions

| # | Decision | Reason | Rejected alternative |
| --- | --- | --- | --- |
| 1 | Valid/ready bus, at most 1 outstanding request | Simple, always in order, no cycle lost with 1 master | Bus with many outstanding requests (needs a per-master response queue) |
| 2 | Round-robin, hold the grant when the slave has not accepted | No master starvation, the slave sees a stable request | Fixed priority (the DMA could take the bus) |
| 3 | Peripherals over APB3, word access | Small bridge (1,435 µm²), peripherals follow a common template | Put peripherals on the main bus (more slaves, more mux) |
| 4 | Unmapped address returns an error | Faulty firmware is caught by an access fault | Ignore writes, read as 0 |
| 5 | SB, SH read-modify-write in 2 cycles | The macro has no byte write | Change the macro (not in the PDK) |
| 6 | IMEM shared by instructions and data, bus has priority | IMEM can be written to load programs and run riscv-tests | Read-only IMEM (cannot load over UART) |
| 7 | 2-flop reset synchronizer, asynchronous assert | Synchronous release, STA can check recovery and removal | Fully synchronous reset (adds logic into the data path) |
| 8 | One SDC file for every tool | No constraint mismatch between synthesis, PnR and STA | A separate SDC for each tool |
| 9 | Synthesis 9 ns, signoff 10 ns | The 10 ns netlist was already negative before PnR, 9 ns leaves a 1 ns margin for layout | Synthesis and signoff both at 10 ns |
| 10 | Clock gating on | -9.3% area, -60.4% Genus power | No gating (feedback mux on 3,900 flops) |

## Y.13 Known limits

- The macro has only a typical-corner `.lib`, so every path through the macro is more optimistic than reality at the slow corner. All critical paths of V1 start at the IMEM macro.
- The bus has only 1 outstanding request. When the core and the DMA both use the bus, each slows down. With two cores in V2 this is a bottleneck and needs a crossbar.
- The removal of the reset network has only 19 to 23 ps of slack after layout.
- GPIO and SPI have no interrupt in V1, and bits 2 and 3 of IRQC are tied to 0. I2C has no clock stretching yet.
- The setup uncertainty of 0.15 ns in the SDC still applies after CTS, while Tempus already counts the real skew from the clock tree. The skew is counted twice, so the signoff numbers are slightly pessimistic.
- Tempus reports `SPEF-1152` on net `i2c_scl_i`. This port has no load because I2C does not use `scl_i` yet, so the SPEF lacks a connection. It only affects the I2C input path through the synchronizer.

## Y.14 V2

![Frequency, area and energy of the layouts tried](../figures/layout_tradeoff.svg)

*Figure Y.5. Standard cell area and energy per instruction versus frequency for the submitted s63eco3 and seven layouts of the same RTL (survey of 13/12, `docs/evaluation/ppa_results.md` section 10.2). For the six layouts whose hold is still negative, the frequency is computed from setup only and is not a sign-off frequency. `opt46` has no power measurement. The figure is generated from `docs/figures/layout_tradeoff.py`.*

The sections above describe V1. This section describes the system, synthesis and STA of V2. The core and the two cores are in section X.11, the new peripherals, LEC, IR and Pegasus are in section Z.9, and PnR is in chapter W.

V2 is the RTL frozen at commit `31de447`: one 3-stage core, standard library, 8 macros. Additional citation conventions for this section:

- "map section x" is `docs/spec/v2_map.md`, "ppa section x" is `docs/evaluation/ppa_survey.md`, "eva section x" is `docs/evaluation/ppa_results.md`.
- "gls section x" is `docs/implementation/gate_level_simulation.md`, "power section x" is `docs/implementation/power_results.md`.
- `base` is the uncertainty of `soc.sdc` (setup 0.15 ns, hold 0.08 ns). `unc` is the uncertainty with only jitter left (0.05 and 0.03 ns).

### Y.14.1 Changes in the bus, memory and `soc_top`

| Part | V1 | V2 (submitted) | Source |
| --- | --- | --- | --- |
| APB slots | 9 | 12, adding SYSCTRL (slot 9) and CRC32 (slot 10). Slot 11 (spinlock, mailbox) returns an error when there is only one core | soc_top section 4.3 |
| IRQC interrupt sources | 5 bits, 3 used (UART, accelerator, DMA) | 7 bits, adding GPIO (bit 2), SPI (bit 3), watchdog (bit 5). Bit 6 (mailbox) is 0 when there is only one core | soc_top section 4.2 |
| Reset | `rst_n` goes into `u_rst` | `rst_n` ANDed with `wdt_rst_n` of the watchdog and then into `u_rst`. A `u_rst_por` synchronizer is added so that a watchdog reset does not clear `RESET_CAUSE` | soc_top section 4.1 |
| IMEM write from the data bus | Always allowed | When `BOOT_LOCK = 1` the write is dropped, with no bus error | soc_top section 4.3 |
| SRAM macros | 8 | 8 (9 when core 2 is enabled) | map section 7.1 |

`wdt_rst_n` comes from a flop, so the path into `u_rst` is checked for recovery and removal like the other reset paths. The constraints in `soc.sdc` are unchanged from V1, only the period and the comments change.

### Y.14.2 Bus for the dual-core configuration (`CORE1=1`)

Two cores is an extension and is not part of the submission. The bus part is done as follows (map section 7):

- **Reuse `sys_bus` with 4 master ports:** core 1, DMA, core 2 and one unused port. The round-robin arbiter stays the same.
- **Add an IMEM1 slave** of 4 KB at `0x0000_8000`. Core 1 copies the program of core 2 into it over the data bus.
- **`imem_port` gets extra `BASE` and `BOOT_EN`**, so IMEM1 reuses exactly this block, only moving the fetch window and dropping the boot ROM.
- **Each core has its own instruction port** into its own IMEM, not going through `sys_bus`. Only data accesses compete for the bus.
- **Atomic spinlock thanks to the bus.** The bus has only 1 outstanding request, so reading the lock and taking the lock is one transaction, and the A extension is not needed.

The crossbar is not built. The bus has only 1 outstanding request, so the two cores and the DMA access data interleaved, not in parallel.

Verification:

| Check | Result | Source |
| --- | --- | --- |
| `make unit-bus`, with 4-master `tb_sys_bus` and IMEM1 | 11/11 PASS | bus_mem section 5 |
| `make fw-soc`, one core | 156 PASS, 0 FAIL | Section X.11 |
| `make fw-soc CORE1=1` | 172 PASS, 0 FAIL | Section X.11 |
| GLS zero delay, single-core Genus netlist | 79/79 PASS | sta section 10.6 |
| GLS zero delay, dual-core Genus netlist (9 macros) | 85/85 PASS, including 6 `dual_*` tests | sta section 10.6 |

### Y.14.3 Choosing the 3-stage or 5-stage core

The two cores were synthesized in the same `soc_top`, with the same standard library and the same flow (sta section 8.4, decided 04/12):

| Metric | 3-stage core | 5-stage core (`MUL_PIPE=1`) |
| --- | ---: | ---: |
| Smallest period after synthesis (ns) | about 4.8 | about 4.12 |
| `soc_top` area including macros (thousand µm²) | 135.4 | 144.5 to 145.7 |
| CoreMark cycles relative to the 3-stage core | 1 | 1.18 to 1.21 |

The 5-stage core is about 16% faster in frequency but runs 18 to 21% more cycles. Overall the 3-stage core is 1 to 4% ahead in CoreMark and about 7% smaller. **The team keeps the 3-stage core**, and the 5-stage core is part of the survey.

### Y.14.4 Genus synthesis V2-12

Period 6.667 ns (150 MHz), compared with the V1 RTL synthesized at the same period (sta section 10.1):

| Metric | V1 at 6.667 ns | V2-12 |
| --- | ---: | ---: |
| WNS (ps) | +0.2 | +0.1 |
| Flop / ICG | 4068 / 136 | 4276 / 142 |
| Scan flop, latch | 0, 0 | 0, 0 |
| Standard cell (µm²) | 61,363 | 64,419 (+5.0%) |
| Genus power, default activity (mW) | 1.066 | 1.092 |

- Standard cell area grows because of the new blocks and the interrupts added in section Y.14.1.
- The netlist of the submitted `s63eco3` was re-synthesized from the same RTL at 6.3 ns: WNS +0.5 ps, still 4276 flops and 142 ICGs, 0 scan flops, 0 latches, standard cell 64,784 µm² (+0.6% versus V2-12), Genus power 1.122 mW with default activity (`appendix/signoff_s63eco3/genus_6p3/`).
- The critical path is still from the IMEM macro to `if_pc_q`, the same as V1.
- LEC RTL versus netlist: 4170 Equivalent, 0 Non-equivalent, 115 Abort. The Abort points are only in the multiplier-divider and `u_apb` (sta section 10.6).

**HVT and LVT library trial** on the same RTL and period (sta section 10.5):

| Metric | Standard | HVT | LVT |
| --- | ---: | ---: | ---: |
| WNS (ps) | +0.1 | 0.0 | +0.4 |
| Area including macros (µm²) | 128,419 | 133,068 (+3.6%) | 126,288 (-1.7%) |
| Leakage (mW) | 0.0110 | 0.0106 (-3.8%) | 0.0164 (+48.9%) |
| Total Genus power (mW) | 1.092 | 0.888 (-18.7%) | 1.139 (+4.3%) |

- HVT reduces power mainly in the dynamic part. Leakage drops only 3.8%, because most of the leakage is in the 8 SRAM macros and HVT cannot replace the macros.
- LVT gives no benefit at 150 MHz. LVT is worth using only when a shorter period is needed: the 3-stage core with LVT reaches about 3.61 ns after synthesis, compared with about 4.8 ns for the standard library (sta section 8.4 and 9.2).
- The power here is from Genus with default activity, only for relative comparison.
- The submission keeps the standard library. Using HVT or LVT would require changing the MMMC, the LEF, the GDS map and the LVS netlist.

### Y.14.5 STA from before layout to after layout

Tempus 4 views, uncertainty `base`, units in ns:

| Step | Period | Setup | Hold | Recovery | Removal | Source |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| V2-12 before layout, ideal clock | 6.667 | -0.036 | -0.144 | +5.188 | -0.041 | sta section 10.2 |
| V2-13 after route (`_v2_12`) | 6.667 | -0.112 | +0.011 | +3.966 | +0.027 | sta section 10.7 |
| **V2-13 after route (`_v2_12`)** | **6.8** | **+0.021** | **+0.011** | **+4.099** | **+0.027** | sta section 10.7 |

- **Before layout:** hold and removal are negative because the clock is still ideal. Innovus fixes them after CTS.
- **After layout:** setup gets 76 ps worse than before layout at the same period.
- **At 6.667 ns** 64 endpoints still violate setup: 30 at `if_pc_q`, 14 at the `E` pin of the ICG, 8 in the BTB, 7 in the multiplier, 5 at the input pins of the macro. The worst path is from IMEM macro bank 0 to `if_pc_q_reg[29]`.
- V2-13 signs off at 6.8 ns (147 MHz). Hold does not depend on the period, so changing from 6.667 to 6.8 ns helps only setup and recovery. The submitted s63eco3 (section Y.14.6) signs off at 6.667 ns.

**Two uncertainty levels.** After CTS, Tempus already counts the real skew of the clock tree, so the part reserved for skew in the uncertainty of `soc.sdc` is counted twice. With `unc`, setup and recovery increase by 0.10 ns, and hold and removal increase by 0.05 ns. The team decided on 05/12: sign off with `base`, and the `unc` numbers are for reference only.

**Why the critical path is not relaxed with a multicycle.** `if_pc_q` must have the correct PC right at the next clock edge, and the multiplier latches its product in the first cycle. If a multicycle is declared, Tempus stops reporting the error but the chip latches wrong data (`docs/report/core_qa.md` question 66).

### Y.14.6 Submission: s63eco3 (150 MHz)

The submission is s63eco3: the same RTL, re-synthesized at 6.3 ns, then PnR and an ECO fixing antenna, `max_tran` and hold. The two V2-13 versions above are kept for comparison. Tempus 4 views, uncertainty `base`.

| Check | V2-13 (`_v2_12`) | V2-13 ECO | s63eco3 (submission) |
| --- | --- | --- | --- |
| Sign-off period | 6.8 ns (147 MHz) | 6.8 ns (147 MHz) | **6.667 ns (150 MHz)** |
| Setup / hold (ns) | +0.021 / +0.011 | +0.022 / +0.012 | **+0.022 / +0.019** |
| Recovery / removal (ns) | +4.099 / +0.027 | +4.089 / +0.027 | +4.776 / +0.032 |
| `max_tran` (Innovus, Tempus) | 5 nets | 0 | 0, 0 |
| Clock gating | | | 142/142 met |
| Standard cells, excluding filler (µm²) | 82,852 | 82,859 | 87,000.7 |
| GLS with SDF, 10 ns, max / min corner | 82/82, 82/82 | 82/82, 82/82 | 82/82, 82/82 |
| GLS with SDF, 6.666 ns, max / min corner | | | 82/82, 82/82 |
| LEC Genus netlist versus layout | 4285 Equivalent, 0 Non-eq | 4285 Equivalent, 0 Non-eq | PASS |
| LEC RTL versus layout | | | 0 Non-eq, 115 Abort |
| LVS (Pegasus, macro is a black box) | MATCH | MATCH | MATCH |
| Pegasus DRC | 57 `VIAk` errors | 57 `VIAk` errors | **0** |
| Pegasus antenna | 27 | 27 | **0** |
| IR VDD static / dynamic (mV) | | 1.47 / 17.9 | 1.07 / 18.9 |
| IR VSS static / dynamic (mV) | | | 1.12 / 12.4 |

The V2-13 reports are in `appendix/sta_soc_v2_12_p68/` and `appendix/v2_13_eco/`. The s63eco3 numbers are in `docs/final_results/tables/official_numbers.xlsx`, and the original reports are in `appendix/signoff_s63eco3/`.

**Update s63g (21/12).** s63g is s63eco3 plus a 4-cell ECO, with the same RTL. The reports are in `appendix/signoff_s63g/`.

| Item | s63g | s63eco3 |
| --- | --- | --- |
| Setup / hold with SI (ns) | +0.001 / +0.005 | -0.033 / +0.005 (`appendix/signoff_s63eco3/sta_si/`) |
| Setup / hold with SI off (ns) | Not measured | +0.022 / +0.019 |
| Recovery / removal (ns) | +4.702 / +0.029 | +4.776 / +0.032 |
| Pegasus DRC / antenna / LVS | 0 / 0 / MATCH | 0 / 0 / MATCH |
| LEC RTL versus netlist / netlist versus layout | 4285 / 4285, 0 Abort | Not run / PASS |
| GLS with SDF, 150 MHz, max / min | 87/87, 87/87 | 82/82, 82/82 |
| IR VDD static / dynamic (mV) | 1.07 / 18.9 | 1.07 / 18.9 |
| CoreMark 150 MHz | 2.113 mW, 15.89 pJ/instruction | 2.097 mW, 15.77 pJ/instruction |

The area was not re-measured after the 4-cell ECO, so the s63eco3 number is kept.

- Timing is met in all 4 views. The setup margin is 22 ps and the hold margin is 19 ps.
- Innovus after route reports setup -0.045 ns at the same period. Sign-off uses Tempus on the extracted SPEF, which gives +0.022 ns with SI off. With SI on, Tempus on the SPEF gives setup -0.033 ns for s63eco3 and +0.001 ns for s63g.
- Pegasus is clean on DRC and antenna, with no waiver. Innovus also has 0 errors.
- GLS at 150 MHz in both corners has no timing violation after reset release.
- LEC RTL versus layout: all 115 Abort points are in the multiplier-divider `u_muldiv` (69) and `u_apb` (46), the same as V1 (112 points). The cause is that this run did not use `analyze multiplier -cdp_info`. The s63g run compared RTL with the Genus netlist and then the Genus netlist with the layout, and both give 4285 Equivalent, 0 Abort (section "Update s63g" above).
- IR is judged against a 45 mV threshold (5% of 0.9 V). Slow corner skew is 175 ps, fast corner hold is 58 ps.
- GLS with SDF must use the Stratus cell models. The PDK model has no `specify` block, so the SDF cannot assign cell delays (gls section 10).

### Y.14.7 Comparing V1 and s63eco3 after layout

| Metric | V1 | s63eco3 | Change |
| --- | ---: | ---: | ---: |
| Sign-off frequency (MHz) | 100 | 150 | +50% |
| Setup / hold at sign-off (ns) | +0.977 / +0.020 | +0.022 / +0.019 | |
| Standard cell after layout (µm²) | 71,800 | 87,001 | +21.2% |
| Standard cell after layout (kGE) | 70.0 | 84.8 | +21.2% |
| CoreMark/MHz (`soc_top`, rv32im) | 3.210 | 3.210 | 0 |
| CoreMark at sign-off frequency | 321 | 481.5 | +50% |
| MIPS (whole-program CPI 1.128) | 88.6 | 132.9 | +50% |
| MIPS/mm² (die 0.2028 mm²) | 437 | 656 | +50% |

- V1 signs off at 100 MHz with a margin of almost 1 ns, and F_max after layout is 110.8 MHz (section Y.11). Compared with this F_max, the submission is about 35% faster.
- kGE is the area divided by 1.026 µm² (NAND2X1, eva section 2). CoreMark ran only 3 iterations, so it is not an official score.

**Power can be compared only with the same kind of SAIF.** The official V1 number uses zero-delay SAIF, and the V2 number uses SAIF with SDF, which has extra glitches. CoreMark after layout, slow corner, 10 ns clock:

| Layout | Zero-delay SAIF (mW) | SAIF with SDF (mW) | Source |
| --- | ---: | ---: | --- |
| V1 | 0.907 | Not measured | power section 9 |
| V2-13 (`_v2_12`) | 1.041 | 1.329 | power section 10 |
| V2-13 ECO | Not measured | 1.333 | `appendix/v2_13_eco/gls_power/` |
| s63eco3 | Not measured | 1.405 (15.85 pJ/instruction) | `docs/final_results/tables/official_numbers.xlsx` |

With the same zero-delay SAIF, V2-13 uses about 15% more than V1. This comparison is still slightly off: the V1 SAIF was recorded on the Genus netlist and could be assigned to only 80.7% of the nets, while the V2 SAIF was recorded on the layout netlist and was assigned to 99.5% (power section 10.2). Do not compare 1.405 directly with 0.907. With the same SAIF with SDF, s63eco3 uses 5.4% more energy per instruction than V2-13 ECO (15.85 versus 15.04 pJ).

**Power measured at 150 MHz** (GLS with SDF, 6.666 ns clock, max corner): CoreMark 2.097 mW (15.77 pJ/instruction), Dhrystone 1.855 mW (15.34 pJ/instruction), accelerator 2.038 mW. The power numbers at 100 MHz above use a 10 ns clock. The s63g version was measured the same way: CoreMark 2.113 mW (15.89 pJ/instruction), Dhrystone 1.870 mW, accelerator 2.052 mW.

### Y.14.8 Higher-frequency survey (V2-F)

The team ran 6 more layouts from the same RTL, with Genus at 4.6 to 5.2 ns and a 450 × 450 µm core (eva section 10.2). The two fastest versions compared with V2-13:

| Metric | V2-13 (`_v2_12`) | `p52` | `opt52` |
| --- | ---: | ---: | ---: |
| Genus period (ns) | 6.667 | 5.2 | 5.2 |
| Estimated frequency from setup only (MHz) | 147.5 | 174.3 | 171.8 |
| Tempus `base` hold (ns) | +0.011 | **-0.092** | **-0.175** |
| Standard cell (µm²) | 82,852 | 106,145 (+28.1%) | 104,819 (+26.5%) |
| CoreMark EPI, SAIF with SDF (pJ/instruction) | 15.0 | 20.7 | 18.7 |
| EDP (pJ·ns) | 115 | 134 | 123 |

- **None was chosen** because hold is negative in all 6 layouts. Lowering the frequency does not fix hold, and an extra ECO is needed.
- The extra speed does not pay for the extra energy, so V2-13 still has the best EDP.
- Genus reports WNS 0 in all 6 versions, but after route 0.6 to 1.9 ns is lost. Pushing Genus below 5.2 ns does not give a faster layout.

### Y.14.9 V2 decisions

| # | Decision | Reason | Rejected alternative |
| --- | --- | --- | --- |
| 1 | Keep the 3-stage core | CoreMark 1 to 4% ahead, about 7% smaller | 5-stage core (the frequency gain does not pay for the extra cycles) |
| 2 | Dual-core bus uses the 4-master `sys_bus` | Arbiter and testbench already exist, atomic spinlock needs no extra logic | Crossbar (left for later, not done when the RTL was frozen) |
| 3 | Submit one core | At submission the dual-core layout (D9) was not signed off: at 140 MHz hold was -0.201 ns, DRC 69, antenna 37. Closed on 23/12 (`appendix/signoff_d9_140/`) | Dual-core layout |
| 4 | Keep the standard library | No change to the PnR, STA and LVS flow | HVT, LVT (recorded in the survey) |
| 5 | Sign off with the uncertainty of `soc.sdc` | Same standard as V1, leans toward safety | Jitter only (for reference only) |
| 6 | Sign off at 6.667 ns (150 MHz) with s63eco3 | Re-synthesis at 6.3 ns gives enough setup after layout | V2-13 at 6.8 ns (147 MHz, 57 Pegasus errors remain) |
| 7 | Submit s63eco3, not V2-F | Pegasus clean, hold positive, standard cell only +5.0% versus V2-13 | 6 V2-F versions (hold negative, standard cell 27 to 37% larger) |

### Y.14.10 Limits of V2

- LEC RTL versus layout for s63eco3 still has 115 Abort points in `u_muldiv` and `u_apb`. The s63g run handled this with `analyze multiplier -cdp_info`: RTL versus netlist 4285/4285 and netlist versus layout 4285/4285, 0 Abort.
- The sign-off margin is much thinner than V1: setup 22 ps versus 977 ps.
- The SRAM macro still has only the typical corner. The worst setup path of s63eco3 is inside the accelerator, from `state_reg[1]` of the wrapper to the accumulator register of a PE (+0.022 ns). The second worst path goes from the IMEM macro to the multiplier (+0.044 ns), so the number of this path at the slow corner is still optimistic.
- Slow corner skew is 175 ps, which does not meet the internal target of 50 ps.
- The two cores pass RTL (20/20, fw-soc 180/180) and the D9 layout passes the sign-off checks at 140 MHz since 23/12, after the submission (`appendix/signoff_d9_140/`). The `dual_work` test in RTL simulation, at the same frequency: 335,680 cycles with one core, 184,225 cycles with two cores (1.82 times faster).

## Y.15 Summary, future work and limits

The numbers in this section follow the submitted s63eco3 layout (17/12).

### Assignment requirements and results achieved

*Table Y.1. Comparison of the requirements in `docs/spec/requirements.md` with the results.*

| Requirement | Result | Assessment | Source |
| --- | --- | --- | --- |
| RV32I core, SRAM hard macro, accelerator, interconnect, Timer, UART, GPIO | Complete, plus RV32M, DMA, SPI, PWM, I2C, SYSCTRL, CRC32 | Met | `rtl/` |
| Minimum frequency 50 MHz, GPDK 45 nm | Sign-off 150 MHz (6.667 ns), setup +0.022 ns, hold +0.019 ns | Met | `appendix/signoff_s63eco3/sta_p6p667/base/` |
| Attach SRAM hard macro | 8 macros, 32 KB | Met | `appendix/signoff_s63eco3/pnr/pd_checks.rpt` |
| RTL verification | riscv-tests 944/944 (4 core configurations), `make regress` 17 targets pass | Met | `docs/report/core.md` section X.11, `docs/verification/regression.md` |
| Synthesis and reports | Genus V2-12 at 6.667 ns, WNS +0.1 ps. The submitted netlist is synthesized at 6.3 ns, WNS +0.5 ps | Met | `appendix/synth_soc_v2_12/`, `appendix/signoff_s63eco3/genus_6p3/` |
| Equivalence (LEC) | 0 Non-equivalent. Genus netlist versus layout PASS. RTL versus layout still has 115 Abort points | Met, with 115 Abort points remaining | `appendix/signoff_s63eco3/lec_g2g/`, `appendix/signoff_s63eco3/lec_rtl/`, section Y.14.6 |
| Gate-level function | GLS with SDF 82/82 in both corners, at 10 ns and at 150 MHz | Met | `appendix/signoff_s63eco3/gls_power/` |
| Connectivity (LVS) | MATCH, macro is a black box | Met | `appendix/signoff_s63eco3/pegasus/lvs/` |
| Design rules | Innovus 0 errors. Pegasus DRC 0 and antenna 0 | Met | `appendix/signoff_s63eco3/pegasus/`, `appendix/signoff_s63eco3/pnr/innovus_drc.rpt` |
| Electrical errors | IR VDD static 1.07 mV, dynamic 18.9 mV. IR VSS static 1.12 mV, dynamic 12.4 mV. Threshold 45 mV. EM cannot be checked | IR part met | `appendix/signoff_s63eco3/ir/` |

### Future work

*Table Y.2. Next development directions.*

| Direction | Current state | Work needed | Benefit | Trade-off |
| --- | --- | --- | --- | --- |
| Raise 1 core to about 170 MHz | The survey layout has enough setup for about 172 MHz, hold -0.175 ns | Fix hold, `max_tran`, DRC, antenna and then sign off again | About 17% faster | Cell area +26%, energy per instruction +25% |
| Run 2 cores at 140 MHz | Done on 23/12: setup +0.052 ns, hold +0.001 ns with SI, DRC 0, antenna 0, LVS MATCH, GLS SDF 96/96 | OCV and EM checks | `dual_work` 1.82 times faster, energy -17.5% | Larger area, power +50% |
| Fix `PSLVERR` of the accelerator | UVM found 168 undefined offsets that do not yet return `PSLVERR` on read, and 120 offsets on write. The RTL is frozen | Fix the address decode in `accel_apb`, then synthesize, run PnR and sign off again | RTL matches the spec, wrong software access is reported at once | The whole flow must be rerun after the RTL change |
| Replace the bus with a crossbar | Not done | Design new RTL | Two cores and the DMA do not wait for each other | The whole SoC must be verified again |
| Speed up matrix multiplication | 95% of the time goes to data transfer over APB | Let the accelerator read the SRAM over a wider data path | Reduces the main bottleneck of the accelerator | Changes to the bus and the accelerator |
| 5-stage core | RTL exists, passes tests | PnR and sign-off | Higher clock frequency | Cycle count +18-21%, not certain to be faster overall |
| Reduce power with HVT cells | Tried at synthesis level, power down 18.7% | PnR and sign-off again | Lower power consumption | Slower cells. Leakage drops only 3.8% because most of it is in the SRAM |

### Risks and limits

*Table Y.3. Risks, limits and how to handle them.*

| Risk, limit | Level | How to handle |
| --- | --- | --- |
| Fixing one physical error may create another (fixing antenna makes wires longer, signals transition slowly) | High | Rerun DRC, antenna, LVS and timing after every fix |
| Thin timing margin (setup +0.022 ns, hold +0.019 ns at 150 MHz) | Medium | Do not publish a frequency higher than the signed-off one |
| The SRAM timing file has only the typical corner | Medium | Timing through the SRAM at the slow corner may be optimistic. A full-corner library is needed before fabrication |
| Power numbers are compared across runs measured at a 100 MHz clock | Medium | State the measurement condition next to each number. The real 150 MHz measurements are recorded separately |
| LEC RTL versus layout for s63eco3 still has 115 Abort points (`analyze multiplier` not used) | Low, handled in s63g | All 115 points are in `u_muldiv` and `u_apb`, the same as V1. Genus netlist versus layout PASS, GLS with SDF 82/82 in both corners. s63g: RTL versus netlist and netlist versus layout are both 4285/4285, 0 Abort, GLS 87/87 |
| `accel_apb` does not return `PSLVERR` when reading `0x110-0x1FC`, `0x210-0x2FC`, `0x340-0x3FC` and when writing the first two ranges (found by UVM, section W.2) | Low | Does not affect the computed results or the team's firmware. Fix in a later version |
| Clock skew 175 ps (slow corner), internal target 50 ps | Low | Sign-off timing is still met. Optimize CTS in a later version |
| Electromigration and the inside of the SRAM cannot be checked | Low | Needs an EM rule set, and the GDS and CDL of the SRAM |
