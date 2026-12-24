# Chapter Z. APB peripherals, LEC, IR drop and physical sign-off

**Parts V1 and V2 (V2-18), Phúc.** This chapter describes the APB peripherals of V1 and V2, logic equivalence checking (LEC) with Conformal, static and dynamic IR drop analysis with Voltus, and physical sign-off with Pegasus (DRC, antenna, LVS) on the final V1 layout and the V2 layouts. Every number lists its source file in the repo. The official numbers are the ones run at the school (GPDK45, Genus 21.10, Conformal 24.1, Innovus and Voltus 21.19, Pegasus 24.10).

Citation conventions:

- "periph section x" is `docs/spec/periph.md`, "lec section x" is `docs/implementation/equivalence_checking.md`.
- "ir section x" is `docs/implementation/ir_drop.md`, "pv section x" is `docs/implementation/physical_verification.md`.
- "sta section x" is `docs/implementation/timing_results.md`, "regress" is `docs/verification/regression.md`.

V1 is the RTL of tag `v1-signoff`, final layout `route_trim` (PD-08), sign-off at 100 MHz (STA-06). The V2 part (SYSCTRL, V2 peripheral block synthesis, LEC V2-12, V2-13 and the `s63eco3` submission, dynamic IR and EM, Pegasus V2-09, V2-13 and the `s63eco3` submission) is in section Z.9. The submission is the `s63eco3` layout (one core, 150 MHz, RTL `31de447`).

## Z.1 Overview

Six peripherals and the interrupt collector sit behind the `apb_bridge`, one 4 KB APB slot per block (periph sections 1 to 10):

| Slot | Block | Base address | Function | Interrupt |
| --- | --- | --- | --- | --- |
| 0 | `timer_apb` | `0x2000_0000` | CLINT-style timer: `mtime`, 64-bit `mtimecmp`, `MSIP` | `irq_timer`, `irq_software` straight into the core |
| 1 | `uart_apb` | `0x2000_1000` | UART 8N1, 8-byte TX and RX FIFOs | IRQC bit 0 |
| 2 | `gpio_apb` | `0x2000_2000` | 32 pins, direction selectable per pin | None in V1 |
| 3 | `spi_apb` | `0x2000_3000` | SPI master, 4 CPOL/CPHA modes | None in V1 |
| 4 | `i2c_apb` | `0x2000_4000` | Open-drain I2C master, repeated START | None |
| 5 | `pwm_apb` | `0x2000_5000` | Single-channel PWM, 32-bit period and width | None |
| 6 | `irqc_apb` | `0x2000_6000` | Collects peripheral interrupts into the core `irq_external` | To the core |

SPI, PWM and I2C are enabled by `ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C` (default 1). When disabled, `soc_top` does not instantiate the block and the slot returns a bus error.

Four checks after synthesis and layout in this chapter:

| Step | Tool | Question answered | V1 result (100 MHz) | `s63eco3` submission result (150 MHz) |
| --- | --- | --- | --- | --- |
| LEC-02 | Conformal | Does the netlist have the same function as the RTL | 0 real Non-eq, 1 point proven, 112 Abort (Z.4) | RTL ↔ layout: 0 Non-eq, 115 Abort in `u_muldiv` and `u_apb` (Z.9.2) |
| LEC-05 | Conformal | Does the final layout have the same logic as the synthesized netlist | PASS, 4078 Equivalent (Z.4) | PASS, 4285 Equivalent (Z.9.2) |
| LEC-06 | Voltus | Is the power grid sufficient | Largest VDD drop 1.69 mV, limit 45 mV (Z.5) | VDD static 1.07 / 3.27 mV, dynamic 18.9 / 21.3 mV, VSS 1.12 / 12.4 mV, 0 violations (Z.9.3) |
| V2-31 | Pegasus | Does the GDS follow the PDK rules and match the netlist | DRC 32, antenna 23, LVS MATCH (Z.6) | DRC 0, antenna 0, LVS MATCH (Z.9.4) |

## Z.2 APB peripherals

### Common conventions (periph section 0)

- Word access only (`addr[1:0] = 0`). A misaligned address or an undefined offset returns `PSLVERR`, the APB bridge turns it into a bus error, and the core gets an access fault.
- Each block decodes `PADDR[11:2]`, with no wait state (`PREADY = 1`).
- The output interrupt is level-type, through 1 flop. Software clears the interrupt at the peripheral itself, and the IRQC holds no state.

### Timer (periph section 1)

- The 64-bit `mtime` increments every clock cycle. `irq_timer = (mtime >= mtimecmp)`, wired straight to `irq_timer_i` of the core. Bit 0 of `MSIP` is wired to `irq_software_i`.
- `MTIMECMP` resets to `0xFFFF_FFFF_FFFF_FFFF`, so the interrupt is not enabled right after reset.
- Firmware writes `mtimecmp` in the order HI = `0xFFFF_FFFF`, LO, then the real HI, to avoid a false interrupt between the two 32-bit writes. It reads `mtime` in the order HI, LO, HI and compares the two HI values to catch a carry into the high word.

### UART (periph section 2)

- 8N1 frame. Rate `baud = f_clk / (16 × BAUDDIV)`, reset value 27. At 100 MHz the reset value gives 230,400 baud, and for 115,200 baud firmware writes 54. The team keeps the reset value 27 (decided 18/11).
- RX samples 16 times per bit, in the middle of the bit. The `uart_rx` pin goes through a 2-flop synchronizer.
- Three errors are held until a 1 is written to clear them: `OVR` (a new byte arrives when the RX FIFO is full), `FE` (stop bit is 0), `TXOVF` (write when the TX FIFO is full).
- `irq = TXIE & TXE | RXIE & RXNE | ERRIE & (OVR | FE | TXOVF)`, into IRQC bit 0. The core UART bootloader (Chapter X section X.5) uses this block.

### GPIO (periph section 3)

- Three registers `DATA_OUT`, `DATA_IN`, `DIR`. `DATA_IN` reads the pins through a 2-flop synchronizer, and a write to it returns `PSLVERR`.
- No internal tri-state. `gpio_o`, `gpio_oe`, `gpio_i` are separate, and the bidirectional pad is added at chip level.
- Pin `gpio_i[0]` is the bootloader strap pin. In V1, GPIO has no interrupt, and IRQC bit 2 is tied to 0.

### IRQC (periph section 4, RTL-11)

- `PENDING` (read-only) is the current level of each source, including disabled sources. `ENABLE` holds the low 5 bits.
- `irq = |(PENDING & ENABLE)`, through 1 flop, wired to `irq_external_i` of the core.
- Bit 0 UART, bit 1 accelerator, bit 4 DMA. Bits 2 (GPIO) and 3 (SPI) are tied to 0 in V1, and V2-22 connects them later.

### SPI, PWM, I2C (periph sections 8 to 10, RTL-13, RTL-14)

- **SPI master:** 8-bit frame, MSB first, `cs_n` controlled by software through `CTRL[0]`. 8-bit divider: `sclk` toggles after every `DIV + 1` cycles. `mosi` comes from a flop and does not change at the slave sampling edge in all 4 modes (fixed 10/11).
- **PWM:** 32-bit `PERIOD` and `DUTY` counted in clock cycles. `DUTY = 0` is always low, `DUTY ≥ PERIOD` is always high, and `EN = 0` or `PERIOD = 0` gives 0 at the output.
- **I2C master:** open drain (when `scl_oe`, `sda_oe` equal 1 the line is pulled low). One command can combine `START`, `WRITE` or `READ`, `STOP`. It has repeated START (fixed 10/11). It has no clock stretching and no interrupt, so the `i2c_scl_i` pin is not connected to any logic.

### Area after synthesis (STA-02, sta section 3)

Genus per block, 20 ns period, clock gating on. The numbers for UART, SPI, I2C are the 14/11 version after the constant bits were removed (Z.4).

| Block | Area (µm²) | Flops | ICG | Setup WNS (ns) |
| --- | ---: | ---: | ---: | ---: |
| `timer_apb` | 2,110.1 | 130 | 3 | +9.728 |
| `uart_apb` | 2,169.6 | 223 | 28 | +9.320 |
| `gpio_apb` | 1,293.1 | 128 | 2 | +9.968 |
| `irqc_apb` | 105.0 | 6 | 1 | +10.125 |
| `spi_apb` | 619.4 | 50 | 5 | +9.890 |
| `pwm_apb` | 1,377.6 | 98 | 2 | +9.827 |
| `i2c_apb` | 835.5 | 68 | 6 | +9.592 |
| **Total** | **8,510.3** | **703** | **47** | |

Every block has 0 scan flops, 0 latches, 0 unconstrained paths. The UART is the largest because it has two 8-byte FIFOs and a 16x sampler. The timer is second largest because it has two 64-bit registers and a 64-bit comparator.

## Z.3 Peripheral verification

| Level | Command | Content | Result (17/11, `3289802`) |
| --- | --- | --- | --- |
| Lint | `make lint-all` | Verilator `-Wall` for accel, core, bus, periph, `soc_top` | PASS 5/5 |
| Block | `make unit-periph` | Separate testbench for each of the 7 blocks, including 400 random APB commands for Timer, GPIO, IRQC | 7/7 PASS |
| SoC | `make fw-soc` | `soc.S` (Timer, UART, IRQC), `spi_pwm.S` (SPI loopback `mosi` to `miso`, PWM read back through `gpio_i[15]`), `i2c.S` (simulated slave at address 0x50) | 131/131 PASS |

Content of each block testbench (the `PASS` line of `make unit-periph`):

| Block | Checks |
| --- | --- |
| `timer_apb` | `mtime`, `mtimecmp`, `irq_timer`, `MSIP`, `PSLVERR`, 400 random commands |
| `uart_apb` | 8N1 TX and RX, baud, FIFO, errors, interrupt, TX to RX loopback |
| `gpio_apb` | `DATA_OUT`, `DATA_IN`, `DIR`, `PSLVERR`, 400 random commands |
| `irqc_apb` | `PENDING`, `ENABLE`, `irq`, `PSLVERR`, 400 random commands |
| `spi_apb` | APB read and write, 4 CPOL/CPHA modes, `mosi` stable at the sampling edge, TX to RX loopback |
| `pwm_apb` | APB read and write, period, width, boundary values, `PSLVERR` |
| `i2c_apb` | Write frame, read after repeated START, ACK and NACK, wrong address, `ENABLE_I2C = 0` |

Coverage when running the full SoC programs on Verilator (regress, VER-05):

| Module | Line | Toggle |
| --- | ---: | ---: |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 100% | 68.2% / 95.9% / 64.2% |
| `uart_apb` | 90.0% | 65.7% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 87.5% / 90.0% / 82.4% | 59.5% / 34.1% / 61.2% |

The uncovered lines are the `default` branches of the FSM or the read decoder, and a few cases with no SoC-level test (UART with both TX and RX off, I2C read right after START with no write). Toggle is low because the tests only write small values into the 32-bit and 64-bit registers (PWM period, `mtimecmp`, UART divider).

## Z.4 LEC (Conformal)

### Flow (lec sections 1 to 3)

| Run | Golden | Revised | Script |
| --- | --- | --- | --- |
| LEC-01, LEC-02 | RTL | Genus netlist `soc_top_netlist.v` | `lec/run_lec_soc.sh`, template `lec/soc_rtl2gate.do.in` |
| LEC-03, LEC-05 | Genus netlist | Post-layout netlist `soc_top_pnr.v` | `lec/run_lec_g2g.sh`, template `lec/soc_gate2gate.do.in` |

Key points of the dofile:

- The macro `sram_2k_macro` has no model, so `set undefined cell black_box -noascend -both` must be declared **before** `read design`. Putting `add black box` after `read design` is too late. Because this command treats every missing module as a black box, the dofile prints `report black box -both` and the list must contain only `sram_2k_macro`.
- `set flatten model -gated_clock` makes Conformal model the 136 clock gating cells as flop enables.
- `compare effort high`. There is no `analyze datapath` because the school has no Conformal_Ultra license.
- Team criterion: 0 Non-equivalent. Each group of Abort and Unmapped points must be explained.

### LEC-01: found 11 constant register bits (14/11, lec section 4)

Netlist 12/11: 3966 Equivalent, **11 Non-equivalent**, 112 Abort. At all 11 points, Genus ties the flop D pin to a constant while the RTL has a MUX holding the value:

| Flop | Why it is always constant |
| --- | --- |
| `u_uart/tx_sh_reg[8]` | Every load branch puts 1 into the stop bit |
| `u_spi/ctrl_div_reg[15:8]` (8 bits) | Only loads `{8'd0, PWDATA[15:8]}` |
| `u_i2c/state_reg[3]` | The FSM only has states 0 to 6 |
| `u_core/wb_cause_q_reg[4]` | Every exception and interrupt code is less than 16 |

These are not functional bugs. The team fixed the RTL to match (commit `e60437a`): `tx_sh` reduced to 8 bits, `ctrl_div` 8 bits, `state` 3 bits, `wb_cause_q` 4 bits, then re-synthesized the official netlist on 14/11.

### LEC-02: RTL ↔ official netlist 14/11

| | Number of points |
| --- | --- |
| Equivalent | 3965 (71 PO, 3886 DFF, 8 BBOX) |
| Non-equivalent | 1 |
| Abort | 112 |
| `report verification` | `FAIL:NONEQ` only because of the Non-equivalent point below |

- **1 Non-equivalent `u_spi/clk_cnt_reg[15]`.** A side effect of the fix: `ctrl_div` is now 8 bits but `clk_cnt` is still 16 bits. `clk_cnt` is only reset to 0, loaded with `{8'd0, ctrl_div}`, or decremented by 1 when nonzero, so it is always ≤ 255 and bit 15 is always 0. Genus tying `D = 0` is correct. Conformal cannot prove this inductive invariant, even with `-seq_constant_feedback` (run 4) and `-seq_constant_effort high` (run 5, 25/11). The team (Phát, 21/11) accepted this point with a proof, and did not change the RTL because it would require redoing synthesis, PnR, ECO, STA, LEC and GLS.
- **112 Abort.** 68 points are in the two partial products of the signed multiplier `u_muldiv` (`p_hi_q[47:15]`, `p_lo_q[48:14]`), identical to the 68 Abort in the core-only LEC (D-042), and only `analyze datapath` can resolve them. The multiply and divide function was checked by GLS (49/49 PASS). The other 44 points are in `u_apb`: the block-only LEC of `apb_bridge` gives 94/94 DFF Equivalent, 0 Abort, so the Abort at SoC level is due to a cone that is too large, not to the block logic (lec section 5).
- **Unmapped.** 69 PE array edge flops with no load (`unreachable` on both sides) and the clock gating cell latches that exist only in the netlist (`Gated-clock deglitching latch`).

### LEC-03, LEC-05: synthesized netlist ↔ post-layout netlist

| | LEC-03 (`route_eco`, 20/11) | LEC-05 (`route_trim`, 26/11) |
| --- | --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 | 0 |
| Abort | 0 | 0 |
| `report verification` | `PASS` | `PASS` |

CTS, hold fixing, ECO and PD-08 do not change the logic. Before each run, the script checks the 8 macros on both sides, that only `sram_2k_macro` lies outside the cell library, and that there are 0 filler instances in the netlist. The comparison takes about 10 seconds of CPU, versus 106 minutes for the RTL ↔ netlist LEC. The 69 PE edge flops exist only on the golden side: the post-layout netlist no longer has these loadless flops, so the function is unchanged. Reports are in `appendix/lec_soc/g2g_lec05/`.

## Z.5 Static IR drop (Voltus, LEC-06)

### Conditions (ir sections 1, 6, 7)

| Item | Value |
| --- | --- |
| Database | `route_trim.enc.dat` (final V1 layout) |
| Method | Voltus `era_static`, accuracy `xd`, view `av_setup`, VDD 0.9 V |
| Supply | 12 assumed sources on the VDD ring: 3 points on each side at 1/4, 1/2, 3/4 of the length |
| Activity | A = 0.1 and B = 0.5, 10 ns period (following Lab 06) |
| Limit | 45 mV (5% of 0.9 V, decided 25/11) |

The scripts `power/run_ir.sh` and `power/ir_static.tcl` only read the database. Steps: write the current of each cell (`report_power -rail_analysis_format VS`), set the rail mode, set the supply from the real ring geometry, `analyze_rail` for VDD.

### Errors met while building the flow (ir section 4)

| Error | Cause | Fix |
| --- | --- | --- |
| `VOLTUS-5360` | File `gpdk045.tch` cannot be read | Use `qrc/typical/qrcTechFile` of the PDK |
| `VOLTUS_RAIL-1152` | `report_power` does not write the `.ptiavg` current file | Add `-write_static_currents true` |
| `VOLTUS_RAIL-1261` | Supply file has the wrong format, Voltus skips every line | 4-column format with a header, layer name `metalN_conn` |
| Abnormally low drop | Automatic supply mode creates 1089 sources instead of 12 | Do not use automatic mode for reported numbers |

### Result on `route_trim` (26/11)

| | A (activity 0.1) | B (activity 0.5) |
| --- | --- | --- |
| Largest drop | **0.693 mV** on Metal1 | **1.69 mV** on Metal1 |
| Drop on Metal2 to Metal8 | about 0.09 mV | about 0.20 mV |
| Total power | 1.182 mW | 2.567 mW |
| Violations (limit 0.855 V) | 0 | 0 |

Scenario B uses 3.8% of the limit. Most of the drop is in the Metal1 followpin, and the Metal7 and Metal8 grid has almost no drop. Cross-check: for A, 1.182 mW / 0.9 V ≈ 1.31 mA, matching the 1.313 mA load current in `VDD.main.rpt`. Reports and drop distribution pictures are in `appendix/ir_drop_trim/`.

## Z.6 Physical sign-off with Pegasus (V2-31)

The session 10 checklist requires DRC and antenna checked with Pegasus/PVS, 0 violations. Before that, the team only had Innovus `verify_drc` and `verifyProcessAntenna` (0 errors, PD-08), and had not run LVS. Run on the GDS of `route_trim`, with the GPDK045 PVL deck used as is (pv sections 1, 2).

### SRAM macro has no GDS and CDL (pv section 3)

The teacher confirmed on 22/10 that the macro has no GDS and CDL. How it is handled:

1. The official GDS only references an empty cell `sram_2k_macro`, and Pegasus stops with `missing_reference`. The script re-exports the GDS with `streamOut -outputMacros`, and the macro gets its shapes from the LEF.
2. The PDK map file puts the pins (`LEFPIN`) and the blockage (`LEFOBS`) of each layer on the same GDS layer. The Metal1–3 OBS becomes one 80 × 100 µm metal plate that shorts every Metal3 pin of the macro, causing false errors at the macro edge (DRC 60, antenna 737). The script removes the `LEFOBS` lines from a copy of the map, so the macro keeps only its pins.
3. LVS treats the macro as a black box (`lvs_black_box sram_2k_macro -source_layout`), and only compares the macro pins and the nets connected to each pin.

### Result on `route_trim`

| Check | Innovus (PD-08) | Pegasus, macro with OBS | Pegasus, macro with pins only |
| --- | ---: | ---: | ---: |
| DRC | 0 | 60 (29 at the macro edge) | **32** |
| Antenna | 0 | 737 (630 at the macro edge) | **23** |
| LVS | not run | | **MATCH** |

**DRC: 32 stacked-via errors.** All belong to the rule `VIAk.X.3_VIAk.X.4`: a via stack from Metal1 up to Metal6 must have at least 2 cuts at every level. The failing stacks use 2-cut vias at the upper levels, but the lowest level is the single-cut via `M2_M1`. All are on signal nets, about half in the boot ROM logic. Innovus reports 0 because the tech LEF only has a cut-count rule by wire width and no rule for via stacks, so NanoRoute does not know this rule.

**Antenna: 23 errors** on Metal5, Metal6, Metal7 (limit metal area / gate area ≤ 475, equal to the tech LEF limit). 12 errors are the 200–300 µm long output wires of the GPIO synchronizer, 3 errors connect to macro pins, 8 errors are on other signal nets. Hypothesis for the difference from Innovus: Innovus takes gate area and diodes from the cell LEF, while Pegasus measures on the GDS shapes. Not verified. The 3 errors at the macro pins cannot be concluded because the GDS has no macro interior.

**LVS: MATCH** (`soc_top.lvsrpt.cls`):

| Item | Layout | Source |
| --- | ---: | ---: |
| Transistors after reduction | 196,713 | 196,713 |
| Macros (black box, 79 pins) | 8 | 8 |
| `soc_top` pins | 109 | 109 |
| Nets | 65,775 | 65,775 |

The source is `saveNetlist` from the same database (with power pins and physical cells), plus an empty Verilog module for the macro generated from the LEF, plus the standard cell CDL. Three errors met before reaching MATCH:

1. The deck leaves the file name and layout cell blank, and they must be written into the wrapper rule file.
2. Mismatch 0 : 21,058 transistors, exactly the filler count. Fillers have no devices, so nothing is extracted on the layout side, and the script removes fillers from the source netlist.
3. The macro stub written in CDL has per-bit pins, while Innovus connects whole buses (`.A({...})`). Pegasus left buses A, D, Q of all 8 macros floating (24 `NVN-13267` warnings) yet still reported MATCH. The script now generates a Verilog module with buses and prints the number of `NVN-13267` warnings (it must be 0).

The only pin not connected to any cell is `i2c_scl_i`, as designed (I2C has no clock stretching, Z.2).

## Z.7 Key decisions

| # | Decision | Reason | Rejected alternative |
| --- | --- | --- | --- |
| 1 | Peripherals are word-access only, wrong access gives `PSLVERR` | Simple decoding, wrong firmware is caught by an access fault | Allow byte and half access (adds byte-write logic to every register) |
| 2 | Level interrupt, cleared at the peripheral, IRQC holds no state | IRQC is only 105 µm², and the interrupt stays as long as the source level stays | Edge-latching IRQC with a clear register (adds flops and one more clear step in firmware) |
| 3 | 64-bit CLINT-style timer | Follows the RISC-V standard, does not overflow during run time (a 32-bit counter overflows after about 43 seconds at 100 MHz) | 32-bit timer |
| 4 | Remove constant register bits in RTL (`e60437a`) | Clean LEC without changing function | Keep the RTL, accept 11 Non-eq |
| 5 | Do not reduce `spi clk_cnt` to 8 bits in V1 (fixed in V2-07) | The remaining Non-eq point is proven constant 0, and fixing it in V1 means redoing the whole flow | Fix the RTL and rerun synthesis, PnR, STA, LEC, GLS for V1 |
| 6 | 12 supply sources on the VDD ring | Close to the real supply through pads at the edge | Automatic supply mode (1089 sources across the grid, drop is underestimated) |
| 7 | GDS for Pegasus drops the macro OBS | OBS is a hint for the router, not real metal | Keep OBS (false errors at the macro edge) |
| 8 | Macro stub for LVS in Verilog with buses | Pegasus can match the buses that Innovus connects | CDL subckt with per-bit pins (buses left floating, false MATCH) |
| 9 | Insert `TIEHI`/`TIELO` cells and limit `TOP_LAYER = 9` in V2 (`3978e11`) | Cuts antenna on the VSS grid (396 down to 49) and removes the 3 OPEN net errors on Metal10–Metal11 | Tie constants straight to the VSS grid and let the router go up to Metal10–11 |
| 10 | Final V2 PnR does not enable `VIA_EFFORT` and `VIA_RESERVE` (V2-31) | Both options increase `VIAk.X.3_VIAk.X.4` errors (40 up to 108 and 130) | Enable `VIA_EFFORT=high` or `VIA_RESERVE=1` |
| 11 | Use the `Tech` view for vectorless dynamic IR (V2-10) | The PDK has no cell PGV library, and the `Tech` view is pessimistic so it is safe | Generate PGV from the cell SPICE (no time in the schedule) |

## Z.8 Known limits

- **Peripherals:** I2C has no clock stretching and no interrupt. UART has no parity check, only 8N1. In V1, GPIO and SPI have no interrupt (V2 added them through `ENABLE_IO_IRQ = 1`).
- **LEC:** in V1, the point `spi clk_cnt_reg[15]` is only accepted with a manual proof (V2 no longer has this point after V2-07). The Abort points in the multiplier `u_muldiv` and in `u_apb` remain in the `s63eco3` submission (115 points, 69 in `u_muldiv` and 46 in `u_apb`). `s63g` closes them without the Conformal_Ultra license, using `analyze multiplier -cdp_info` and a two-step comparison. The inside of the SRAM macro is not checked. LEC between two netlists cannot replace GLS with SDF.
- **IR drop and EM:** the 12 sources are an assumption because the design has no real pads yet. Activities 0.1 and 0.5 follow the Lab and are not taken from simulation. Vectorless dynamic IR in V2 uses the `Tech` view (no internal cell capacitance, so the drop is pessimistic). EM cannot be checked in either V1 or V2: Voltus does not read the `DCCURRENTDENSITY` tables of the tech LEF and the PDK ICT file has no EM section.
- **Pegasus:** the V1 layout still has 32 stacked-via DRC errors and 23 antenna errors, the V2-09 `_ctrl` layout still has 40 stacked-via DRC errors and 49 antenna errors, and the V2-13 `_v2_12` layout still has 57 stacked-via DRC errors and 27 antenna errors that Innovus does not see (the rule `VIAk.X.3_VIAk.X.4` is not in the tech LEF). The `s63eco3` submission is Pegasus-clean: DRC 0, antenna 0, LVS MATCH (section Z.9.4). The macro interior cannot be checked for DRC and LVS because there is no GDS and CDL.

## Z.9 V2 extensions and sign-off

The V2 version on the frozen commit `31de447` (default one-core 3-stage configuration, 8 macros, 6.667 ns) adds new peripherals, raises the LEC flow to 0 Non-equivalent, adds vectorless dynamic IR analysis, and completes Pegasus sign-off on the 150 MHz layout.

### Z.9.1 V2 peripherals and block synthesis area (V2-06, V2-22, sta section 3)

- **SYSCTRL (`rtl/periph/sysctrl_apb.v`, slot 9 `0x2000_7000`, V2-06, Phúc, `0b196ea` and `27de883`):** contains `SOC_ID` (`0x0036_0200`), `RESET_CAUSE` (R/W1C using a separate reset domain `POR_RESETn` from the `rst_n` pin so it is not cleared by the watchdog reset), `BOOT_LOCK` (R/W1S blocks IMEM and IMEM1 writes from the data bus without raising a bus error), a two-stage watchdog (kick lock `0x5A5A_A5A5`, stage 1 raises an interrupt into IRQC bit 5, stage 2 pulls `wdt_rst_n` low for 8 cycles from a flop and then ANDs it with the `rst_n` pin at the `u_rst` input), and `CORE1_CTRL.RUN` holds core 2 in reset in the two-core configuration. Verified by `tb_sysctrl_apb` (including the boundaries `WDT_LOAD = 0`, a kick in the same cycle as the count reaching 0, set wins over W1C) and `fw/tests/soc/sysctrl.S`, `wdt_irq.S`.
- **Other peripheral extensions in V2:** `crc32_apb` (slot 10 `0x2000_8000`, Nguyên, V2-22), interrupts for `gpio_apb` (IRQC bit 2) and `spi_apb` (IRQC bit 3, `ENABLE_IO_IRQ = 1`), `spi_apb clk_cnt` reduced to 8 bits (V2-07), `irqc_apb` extended to 7 sources (`SOC_IRQ_N = 7`, adding bit 5 watchdog and bit 6 mailbox 1), plus `timer_apb` (`N_HART = 2`) and `smp_apb` (slot 11, 8 spinlocks and 2 mailboxes for the two-core extended configuration `ENABLE_CORE1 = 1`, Phát, V2-28).

Synthesis area of each new peripheral block in V2 (Genus 20 ns, clock gating on, 0 scan flops, 0 latches, reports in `appendix/synth_blocks_v2/`):

| Block | Area (µm²) | Flops | ICG | Setup WNS (ns) | Note |
| --- | ---: | ---: | ---: | ---: | --- |
| `sysctrl_apb` | 1,098.8 | 78 | 4 | +9.811 | V2-06 (01/12) |
| `crc32_apb` | 1,202.5 | 32 | 1 | +9.951 | V2-22 (04/12) |
| `spi_apb` (`ENABLE_IRQ = 0`) | 541.0 | 42 | 5 | +9.673 | `clk_cnt` reduced to 8 bits, 8 fewer flops than V1 |
| `spi_apb_irq` (`ENABLE_IRQ = 1`) | 579.7 | 44 | 6 | +9.628 | Adds `DONE` and `IE` (V2-22) |
| `gpio_apb_irq` (`ENABLE_IRQ = 1`) | 2,347.5 | 224 | 3 | +9.656 | Adds 96 flops `irq_en`, `irq_st`, `in_s3` (V2-22) |

### Z.9.2 LEC on the V2 version (V2-10, V2-12, sta section 10.6, ir section 10)

`lec/run_lec_soc.sh` was extended in `baa0680` to read `core1=` directly from `summary.txt` and to support the V2 defines. LEC results on V2:

| Check | Golden ↔ Revised | Equivalent | Non-eq | Abort | Note and report |
| --- | --- | ---: | ---: | ---: | --- |
| RTL ↔ netlist V2-12 (09/12, run by Phát on our behalf) | RTL `31de447` ↔ Genus V2-12 (6.667 ns) | 4170 | **0** | 115 | Abort only in `u_core/g_md` and `u_apb`, 47 minutes, GLS 79/79 PASS (`appendix/lec_soc/v2_12/`) |
| Netlist ↔ layout V2-09 `_ctrl` (05/12) | Netlist 02/12 ↔ `out_soc_ctrl/soc_top_pnr.v` | 4078 | **0** | **0** | `PASS` (ir section 10) |
| Netlist ↔ layout V2-13 `_v2_12` (10/12) | Netlist V2-12 ↔ `out_soc_v2_12/soc_top_pnr.v` | 4285 | **0** | **0** | `PASS` (71 PO, 4206 DFF, 8 BBOX, 0 filler) |
| Netlist ↔ layout `s63eco3` submission (17/12) | Netlist re-synthesized at 6.3 ns ↔ layout `s63eco3` | 4285 | **0** | **0** | `PASS`, 0 ANTENNA cells (`appendix/signoff_s63eco3/lec_g2g/`) |
| RTL ↔ layout `s63eco3` submission (17/12) | RTL `31de447` ↔ layout `s63eco3` | 4170 | **0** | 115 | 69 in `u_muldiv`, 46 in `u_apb` (`psel_reg` 11, `rsp_rdata_reg` 32, `st_reg`, `rsp_err_reg`, `rsp_valid_reg`), the same group as V1 (`appendix/signoff_s63eco3/lec_rtl/`) |

The only Non-equivalent point of V1 (`u_spi/clk_cnt_reg[15]`) is completely gone in V2-12 thanks to V2-07 reducing `clk_cnt` to 8 bits.

### Z.9.3 Static IR drop, dynamic IR and EM in V2 (V2-10, ir sections 9, 10, 12)

The V2 IR flow adds **vectorless dynamic IR** analysis (`power/run_ir_dyn.sh`, `power/ir_dyn.tcl`): power uses `-method dynamic_vectorless` with a 50 ps time step in a 6.667 ns period, rail uses `-method era_dynamic`, and it reuses the 12-source `VDD.pp` file from the static IR step. Because the PDK has no PGV power grid library for the cells, ERA assigns the `Tech` view to every cell and macro (no internal cell capacitance, so the result is pessimistic).

For **EM (`IR_EM=1`)**, all three ways of loading limits were tried in `power/run_ir.sh`: only enabling `-avg_em_analysis true`, loading `-ict_em_models GPDK045_typical.ict` (reports `Error in parsing EM rules` because the PDK ICT file has no EM section), and `-process_techgen_em_rules true`. All three leave the `J/Jmax` column empty, because ERA does not read the 22 `DCCURRENTDENSITY` tables of the tech LEF. So EM is recorded as not checkable with the PDK data on the server.

| Layout (6.667 ns, limit 45 mV) | Static IR A / B (Metal1) | Dynamic IR A / B (Metal1) | Lowest VDD (dynamic A / B) | Dynamic power A / B | Violations |
| --- | ---: | ---: | ---: | ---: | ---: |
| V2-09 `_ctrl` (netlist 02/12, 05/12) | 1.30 / 3.41 mV | 11.0 / 14.8 mV | 0.889 / 0.885 V | 1.733 / 3.865 mW | **0** |
| V2-13 `_v2_12` (netlist V2-12 `31de447`, 10/12) | 1.47 / 3.01 mV | 17.9 / 20.4 mV | 0.882 / 0.880 V | 1.825 / 4.15 mW | **0** |
| `s63eco3` submission (netlist 6.3 ns, 17/12) | 1.07 / 3.27 mV | 18.9 / 21.3 mV | 0.881 / 0.879 V | Not in the appendix | **0** |

On `_v2_12`, the largest drop in dynamic scenario B (20.4 mV, step 133 at 6.650 ns) is 2.27% of VDD, still far from the 45 mV limit (5% of VDD). In the static scenario on `_v2_12`, total power is 1.847 mW (A, matching the 2.052 mA load current) and 4.209 mW (B, matching the 4.677 mA load current), and the drop on layer Metal8 is only 0.133 mV (A) and 0.323 mV (B).

On the `s63eco3` submission, the team also analyzed the `VSS` grid in scenario A: static drop 1.12 mV and dynamic 12.4 mV, also 0 violations. The largest drop of both grids is 21.3 mV (VDD, dynamic B), equal to 47% of the 45 mV limit (ir section 12, `appendix/signoff_s63eco3/ir/`). The IR appendix of `s63eco3` does not export the vectorless total power. The official power of the submission is measured with SAIF with SDF in Chapter Y.

### Z.9.4 Pegasus physical sign-off, well-tap and filler in V2 (V2-31, V2-32, pv sections 6, 8)

On the first 150 MHz layout (`route_drcfix`, 02/12), Pegasus found two new V2 errors:

1. **LVS reported 3 OPEN nets** on layers Metal10 and Metal11 because the PDK `streamOut.map` stops at Metal9, so the GDS drops the wire segments above it. Fixed with the limit `TOP_LAYER = 9` in `pnr/scripts/run_all.tcl` (`3978e11`) and by adding the Metal10–11 mapping to the map copy in `pnr/run_pv_stream.sh`.
2. **Antenna rose from 23 (V1) to 396**, of which about 274 boxes are on the `VSS` grid because 137 constant pins (mainly the `SE` pin of ICG cells) connect directly to `VSS`. Fixed by inserting `TIEHI`/`TIELO` cells after placement (`3978e11`), which brought the antenna count down to **49** and cleared all errors on the `VSS` grid.

The team tried 3 multi-cut via configurations on the same 02/12 netlist to handle the `VIAk.X.3_VIAk.X.4` errors (pv section 6.3). The results show that enabling `VIA_EFFORT=high` and `VIA_RESERVE=1` increases the `VIAk` error count instead of reducing it, so the final PnR of V2-13 keeps the `_ctrl` configuration (these two variables not set):

| Layout | Configuration | DRC `VIAk` | Antenna | LVS |
| --- | --- | ---: | ---: | --- |
| V1 `route_trim` (100 MHz) | PD-08 | 32 | 23 | MATCH |
| V2-09 `route_drcfix` (02/12) | Before `3978e11` | 50 | 396 | MATCH |
| V2-09 `_ctrl` (chosen as V2-09) | `TOP_LAYER=9`, TIE cells, no via option | **40** | **49** | MATCH |
| V2-09 `_via_high` | Adds `VIA_EFFORT=high` | 108 | 49 | MATCH |
| V2-09 `_via_res` | Adds `VIA_EFFORT=high` and `VIA_RESERVE=1` | 130 | 49 | MATCH |
| V2-13 `_v2_12` (netlist `31de447`, 10/12) | Same as `_ctrl` | **57** | **27** | MATCH |
| `s63eco3` submission (netlist 6.3 ns, 17/12) | ECO limiting the layer of nets with stacked-via errors to Metal5, antenna, `max_tran`, hold | **0** | **0** | MATCH |

**`_v2_12` result and filler, well-tap check (verified 10/12):** on the V2-13 `_v2_12` layout, all 57 DRC errors are in the standard cell region (0 errors at the macros) and all belong to the rule group `VIAk.X.3_VIAk.X.4` (37 + 13 + 6 + 1), the antenna count dropped from 49 to 27 (6 near macros, 21 in the standard cell region), and LVS reaches `MATCH` (`ERC Empty`, `Extraction Clean`, 0 `NVN-13267` warnings, 0 fillers in the source Verilog). The post-route report shows `Density: 81.022% (100.000% with Fillers)` on `_ctrl` and `Density: 85.724% (100.000% with Fillers)` on `_v2_12`, confirming that `addFiller` (`FILL1` to `FILL64`) covers 100% of every row. For well-tap, a direct check of `gsclib045_macro.lef` shows the library has no standalone well-tap cell (only `ANTENNA`, `FILL1..64`, `TIEHI`, `TIELO`), and in `gsclib045.cdl` each standard cell connects the PMOS/NMOS bulk straight to `VDD`/`VSS` (the library integrates the tap in each cell, so `addWellTap` is not needed), consistent with the clean Pegasus DRC and LVS results for well/substrate.

**`s63eco3` submission (17/12):** Pegasus DRC 0 on 562 rules, antenna 0 on 37 rules, LVS `MATCH` (`ERC Empty`, `Extraction Clean`), no waiver used. The last ECO round fixed antenna on the clock net `CTS_60` and on `gpio_oe[0]`. This is the team's first layout that is clean on the whole Pegasus rule set (pv section 8, `appendix/signoff_s63eco3/pegasus/`).

The `VIAk` errors were removed in the first ECO round (`s63` to `s63eco`, Pegasus DRC from 61 down to 0). The ECO script reads the Pegasus DRC result, takes the list of nets with stacked-via errors, limits the highest route layer of those nets to Metal5 (`VIA_CAP=5`), and then re-routes with `ecoRoute`. A net that does not go above Metal5 cannot have a via stack from Metal1 up to Metal6, so the rule `VIAk.X.3_VIAk.X.4` has no more results. This differs from the two options `VIA_EFFORT` and `VIA_RESERVE` tried in V2-09: it only changes the layer of the nets with errors, and does not change how NanoRoute chooses vias across the whole design (`appendix/signoff_s63eco3/pnr/eco_summary.txt`, `docs/final_results/charts/C08_drc_antenna_reduction.csv`).
