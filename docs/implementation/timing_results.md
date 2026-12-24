# SoC STA results

Summary of the STA runs of `soc_top`. Only numbers and paths to the original reports in `appendix/` are listed. The SDC is explained in `docs/design/soc_top_integration.md` section 4.7.

Numbers from the lab server (GPDK45, Genus, Tempus) are the official numbers for the report. Numbers from the home setup (Nangate45, Yosys, OpenSTA) are only for looking at trends.

## Conventions

- Slack is in ns. WNS is the worst slack and TNS is the sum of the negative slacks.
- Setup and hold belong to the `clk` group. Recovery and removal belong to the asynchronous reset path group.
- Area is standard cells only, excluding the 8 SRAM macros (64,000 µm²) unless stated otherwise.
- Every run whose report is kept adds one row at the end of the table.

## 1. On the lab server (official)

Common to all rows: Genus 21.10, Tempus 23.14, standard cells at the slow corner 0.9 V 125 °C for setup and recovery and the fast corner for hold and removal. `sram_2k_macro.lib` has only the typical corner, so paths through the macro are slightly optimistic. Period 20 ns, 8-entry BTB. The rows from 29 Oct to 31 Oct have `ENABLE_DMA = 0` and no SPI, PWM or I2C. The 12 Nov row follows the current default of `soc_top`: DMA, SPI, PWM and I2C are all enabled. Unconstrained is 0 in every run.

| Date | Netlist | Flop / ICG | Setup | Hold WNS (path count) | Recovery | Removal | Area | Original report |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 29 Oct | First Genus run | 3574 / 112 | +2.179 | Not checked | Not checked | Not checked | 52,757 | `appendix/synth_soc/` |
| 30 Oct | Flops kept for LEC | 3663 / 115 | +2.071 | -0.147 (1080) | -25.261 | +7.022 | 53,408 | `appendix/synth_soc_keepflop/`, `appendix/sta_soc/` |
| 31 Oct | Buffered reset network, `CLKBUFX2` forbidden, released to PnR | 3663 / 115 | +2.392 | -0.147 (1081) | +18.292 | +0.006 | 53,889 | `appendix/synth_soc_reset/`, `appendix/sta_soc_reset/` |
| 12 Nov | With DMA, SPI, PWM, I2C (commit `eced27a`), released to PnR | 4079 / 137 | +0.529 | -0.143 (1241) | +18.281 | +0.028 | 58,843 | `appendix/synth_soc_i2c/`, `appendix/sta_soc_i2c/` |
| 14 Nov | Official netlist of the period-selection step (commit `e60437a`, constant bits removed in UART, SPI, I2C, core), Genus 9 ns, Tempus 10 ns, released to PnR | 4068 / 136 | +0.978 | -0.141 (1201) | +8.677 | +0.020 | 60,188 | `appendix/synth_soc_e60437a/`, `appendix/sta_soc_e60437a/` |
| 09 Dec | V2 RTL freeze (commit `31de447`), Genus and Tempus 6.667 ns, released to PnR | 4276 / 142 | -0.036 | -0.144 (1169) | +5.188 | -0.041 | 64,419 | `appendix/synth_soc_v2_12/`, `appendix/sta_soc_v2_12_pre/c3/` |

Setup in the 29 Oct row is a Genus number, and later rows are Tempus numbers. The 14 Nov row has different periods: Genus at 9 ns and Tempus at 10 ns (signoff, section 5), so its recovery is smaller than in the 20 ns rows. The 09 Dec row is at 6.667 ns, with 4 Tempus views (section 10). Genus and Tempus differ by less than 0.04 ns.

Notes:
- Setup critical path: from CLK of the IMEM macro through the ALU adder (branch compare) to `u_core.if_pc_q_reg[31]`, as predicted in `docs/spec/core.md` section 4.5.
- Reset network: Genus by default treats asynchronous set/reset pins as ideal (`ideal_seq_async_pins`), so in the 29 Oct and 30 Oct runs the flop `u_rst_sync_q_reg` drives about 3500 pins directly and recovery is about -25 ns. Since 31 Oct, `soc.sdc` has `set_max_transition 0.5` and `set_max_fanout 32`, and `synth_soc.tcl` sets `ideal_seq_async_pins false`. The flop now drives only 7 inverter cells at the root of the buffer tree.
- Removal on 31 Oct has only 6 ps of margin (pin `RN` of `u_imem.rom_sel_q_reg`). On 12 Nov it has 28 ps (pin `RN` of a tag flop in the BTB). After the trial route of 12 Nov (Tempus) it has 29 ps, see `docs/implementation/place_and_route.md` section 4. The trial layout u70 of 14 Nov has 33 ps (section 6). On the official layout `_p9` (18 Nov and 19 Nov) it has 23 ps after route and 19 ps after CTS in all 4 views (section 6).
- 12 Nov: setup is only +0.529 ns (+2.392 on 31 Oct), on the same IMEM → ALU → `if_pc_q_reg[31]` critical path. At 20 ns Genus optimises only until the target is met, so this number does not show F_max. F_max has to be swept again (section 4) after the RTL freeze. After the trial route of 12 Nov at 20 ns, setup is only +0.007 ns (Tempus) and −0.027 ns (Innovus), so the period-selection step synthesises at a tighter period to leave margin for the layout.
- 12 Nov: 3881/4079 flops (95.2%) go through clock gating. Genus reports 0 violations of max_transition, max_capacitance, max_fanout, 0 assign, 0 `CLKBUFX2`.
- Hold violations are at the `CEN` pins of the IMEM macro and at directly connected flop pairs, because the clock is still ideal before CTS. Innovus fixes them with `optDesign -postCTS -hold`.
- Keeping flops (as in `synth_core.tcl`, D-042) adds 89 flops, area +0.56%.
- Tempus reports 242 unconstrained endpoints, all harmless: the `SE` pins of the clock-gating cells (tied off because there is no scan) and the `RN` pins of 6 flops (2 `reset_sync` flops because of the `rst_n` false path, 4 constant flops that are kept). Each pin is counted twice (setup and hold views). On 12 Nov the count is 298 = 274 `SE` pins (137 ICGs) and 24 `RN` pins (12 flops), the same two kinds.
- Genus lint reports the false path from `rst_n` as "no effect", because Genus does not count paths into asynchronous reset pins. The exception still takes effect in Tempus.

## 2. At home (trends only)

OpenSTA 3.1 with Nangate45 typical, Yosys netlist (`make sta-soc-nangate`), the SRAM macro is a black box so paths through the macro are not counted. Period 20 ns.

| Date | Netlist | Setup | Hold | Recovery | Removal | Area |
| --- | --- | --- | --- | --- | --- | --- |
| 26 Oct | `soc.sdc` check | +14.994 | +0.004 | +4.909 | -2.561 | 51,955 |
| 29 Oct | 8-entry BTB | +14.994 | +0.004 | +2.279 | -2.983 | 56,719 |
| 07 Nov | With SPI, PWM | +14.925 | +0.004 | +1.517 | -3.105 | 58,648 |
| 07 Nov | With SPI, PWM, DMA enabled by default | +14.880 | +0.004 | +0.529 | -3.264 | 60,426 |
| 10 Nov | With SPI, PWM, DMA, I2C (4 new pins) | +14.897 | +0.004 | +0.157 | -3.324 | 61,561 |

Removal is negative because Yosys does not buffer the reset network (same cause as in section 1). Setup is good because the critical path through the macro is not counted.

## 3. Per-block synthesis in Genus (on the lab server)

Run with `make synth-blocks` (`syn/scripts/synth_block.tcl`), clock gating on, period 20 ns. The `rv32_core` core uses its own flow (`make synth-core`, `docs/implementation/core_synthesis.md`). The area of `imem_port` and `sram_wrap` includes the macros.

| Date | Block | Area (µm²) | Flop | ICG | Setup WNS (ns) | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 29 Oct | `sys_bus` | 585.2 | 3 | 0 | +9.562 | |
| 29 Oct | `apb_bridge` | 1,435.0 | 94 | 4 | +13.713 | |
| 29 Oct | `dma_apb` | 2,318.8 | 191 | 7 | +9.524 | Enabled by default in `soc_top` since 07 Nov |
| 29 Oct | `imem_port` | 33,649.8 | 38 | 1 | +10.044 | 4 macros, logic 1,649.8 |
| 29 Oct | `sram_wrap` | 32,725.5 | 5 | 0 | +10.556 | 4 macros, logic 725.5 |
| 29 Oct | `timer_apb` | 2,110.1 | 130 | 3 | +9.728 | |
| 29 Oct | `uart_apb` | 2,165.9 | 223 | 28 | +9.321 | |
| 29 Oct | `gpio_apb` | 1,293.1 | 128 | 2 | +9.968 | |
| 29 Oct | `irqc_apb` | 105.0 | 6 | 1 | +10.125 | |
| 29 Oct | `accel_apb` | 15,283.3 | 792 | 14 | +9.209 | |
| 29 Oct | `sram_wrap1` | 8,298.6 | 3 | 0 | +10.556 | 1 macro, to practise the macro flow |
| 12 Nov | `spi_apb` | 682.6 | 58 | 5 | +9.624 | |
| 12 Nov | `pwm_apb` | 1,377.6 | 98 | 2 | +9.827 | |
| 12 Nov | `i2c_apb` | 882.7 | 69 | 7 | +9.890 | After moving `localparam` out of `generate` |
| 14 Nov | `uart_apb` | 2,169.6 | 223 | 28 | +9.320 | Commit `e60437a` (`tx_sh` 8 bit), Genus can read the new RTL |
| 14 Nov | `spi_apb` | 619.4 | 50 | 5 | +9.890 | Commit `e60437a` (`ctrl_div` 8 bit, 8 flops fewer) |
| 14 Nov | `i2c_apb` | 835.5 | 68 | 6 | +9.592 | Commit `e60437a` (`state` 3 bit, 1 flop fewer) |
| 01 Dec | `sysctrl_apb` | 1,098.8 | 78 | 4 | +9.811 | |
| 04 Dec | `crc32_apb` | 1,202.5 | 32 | 1 | +9.951 | |
| 04 Dec | `spi_apb` | 541.0 | 42 | 5 | +9.673 | V2 with the module default `ENABLE_IRQ = 0`. 8-bit `clk_cnt` saves 8 flops compared with 14 Nov |
| 04 Dec | `spi_apb_irq` | 579.7 | 44 | 6 | +9.628 | `spi_apb` with `ENABLE_IRQ = 1` as in V2 `soc_top`: adds `DONE`, `IE` |
| 04 Dec | `gpio_apb_irq` | 2,347.5 | 224 | 3 | +9.656 | `gpio_apb` with `ENABLE_IRQ = 1` as in V2 `soc_top`: adds 96 flops (`irq_en`, `irq_st`, `in_s3` edge capture) |

All blocks meet the criteria: 0 scan flops, 0 latches, 0 unconstrained, setup ≥ 0. The three 12 Nov blocks have reports in `appendix/synth_blocks/<block>/`. The three 14 Nov rows have reports in `appendix/synth_blocks_e60437a/<block>/` (copied on 19 Nov). Compared with 12 Nov, `spi_apb` is 63 µm² smaller and `i2c_apb` is 47 µm² smaller thanks to removing constant bits. Rerun on 30 Oct after adding a driving cell to the reset port: the numbers are unchanged and lint is clean. The reports in `appendix/synth_blocks/` come from this run (except `sram_wrap1`). The 01 Dec and 04 Dec rows (V2) have reports in `appendix/synth_blocks_v2/<block>/`. The two entries `spi_apb_irq` and `gpio_apb_irq` in the block table of `synth_block.tcl` only set `ENABLE_IRQ = 1`, while the entries `spi_apb` and `gpio_apb` keep the module defaults (V1 configuration).

### Comparison with PicoRV32 in the same Genus flow (19 Nov)

`make synth-block B=picorv32`, `B=picorv32_I`, `B=picorv32_IM` on the server: the reference core `ref/picorv32` (commit `ef203c2`, unmodified), in three configurations. Same Genus 21.1, `slow_vdd1v0`, 20 ns, clock gating on, all flops kept, scan flops forbidden as for `rv32_core`. All three: 0 scan flops, 0 latches, timing met. Reports in `appendix/synth_picorv32/<configuration>/`.

| Core | Configuration | Flop | ICG | Cell | Area (µm²) | Genus power (mW) | DMIPS/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `rv32_core` (28 Oct, `appendix/core_signoff/`) | IM, 8-entry BTB | 2163 | 58 | 9,974 | **30,226** | 0.219 | 0.88 (`docs/evaluation/benchmarks.md`) |
| PicoRV32 | default | 1728 | 41 | 5,618 | 17,991 | 0.129 | - |
| PicoRV32 | I (barrel shifter, IRQ) | 1957 | 49 | 7,022 | 21,257 | 0.161 | - |
| PicoRV32 | IM (adds fast multiplier, divider) | 2295 | 54 | 10,009 | **29,529** | 0.188 | 0.516 (PicoRV32 README, not re-measured) |

Conclusions:
- With the same RV32IM features, the two cores have nearly the same area: `rv32_core` is about 2.4% larger than PicoRV32 IM, even though it has an 8-entry BTB and a fuller M-mode CSR set.
- Performance per MHz of `rv32_core` is about 1.7 times higher (0.88 versus 0.516 DMIPS/MHz), so performance per area is also about 1.7 times higher.
- Do not compare F_max by the slack at 20 ns: `rv32_core` uses `core.sdc` with SRAM macro delays and Genus optimises only until the target is just met (slack +0.32 ns), while PicoRV32 uses the common block SDC (24% and 20% of the period, slack +6.6 to +12.6 ns). To compare F_max, sweep the period of both with the same style of pin constraints.
- Genus power uses default activity and is for reference only. The `rv32_core` number is from 28 Oct, before the constant bit `wb_cause_q[4]` was removed (14 Nov), and the difference is negligible.
- The critical path of PicoRV32 default and I goes to `reg_next_pc`, and that of IM goes to `pcpi_mul_rd` (the fast multiplier).
- A further comparison with Ibex and SERV, normalised to kGE, is in `docs/evaluation/core_comparison.md`.

## 4. Period sweep in Genus (on the lab server)

`make synth-soc-sweep`. This is post-synthesis setup: no wire delay, no clock skew, and the macro uses the typical `.lib`. Reports in `appendix/synth_soc_sweep/p<period>/`.

| Period (ns) | Frequency (MHz) | WNS | Area incl. macros (µm²) | Critical path |
| --- | --- | --- | --- | --- |
| 20 | 50 | +2.179 ns | 116,757 | IMEM → ALU → `if_pc_q` |
| 18 | 56 | +0.632 ns | 116,738 | |
| 16 | 63 | +0.273 ns | 116,758 | |
| 14 | 71 | +0.027 ns | 116,877 | |
| 13 | 77 | +3.5 ps | 117,044 | |
| 12 | 83 | +1.9 ps | 117,164 | |
| 11 | 91 | +0.5 ps | 117,317 | |
| 10 | 100 | +6.3 ps | 117,293 | |
| 8 | 125 | +0.2 ps | 118,560 | IMEM → multiplier `u_muldiv` |
| 6 | 167 | +0.3 ps | 119,789 | IMEM → `if_pc_q` |
| 5 | 200 | 0 (0 violating paths) | 124,406 | DMEM → `if_pc_q` |
| 4 | 250 | -0.693 ns | 130,738 | IMEM → `if_pc_q` |

From 20 to 6 ns the netlists are from 29-30 Oct (before keeping flops). 5 and 4 ns are the final netlist of 31 Oct.

Conclusions:
- **Post-synthesis F_max is about 200 MHz.** The critical path is always inside the core, from the macro through the branch compare to `if_pc_q`.
- Area grows slowly down to 10 ns (+0.46%), then grows fast: +5.5% at 5 ns and +10.9% at 4 ns. The frequency chosen in the period-selection step should therefore leave a large margin below 200 MHz.
- The sweep was repeated on the full RTL (completed on 14 Nov), see the table below. Tempus at the chosen period: section 5.

### Repeated sweep on 14 Nov on the full RTL

The netlist uses the same RTL as the 12 Nov row in section 1 (DMA, SPI, PWM, I2C, 8-entry BTB). `make synth-soc-sweep PERIODS="10 9 5 4.5"`. Reports in `appendix/synth_soc_sweep_1411/`. All four periods have 0 errors in the Genus log and 0 violations of max_transition, max_capacitance, max_fanout.

| Period (ns) | Frequency (MHz) | WNS | Flop / ICG | Standard cells (µm²) | Incl. macros (µm²) | Critical path |
| --- | --- | --- | --- | --- | --- | --- |
| 10 | 100 | +3.7 ps | 4079 / 137 | 59,624 | 123,624 | IMEM → `if_pc_q` |
| 9 | 111 | +0.7 ps | 4068 / 136 | 60,188 | 124,187 | `u_muldiv` → `wb_result_q` |
| 5 | 200 | 0 (0 violating paths) | 4068 / 136 | 65,708 | 129,708 | IMEM → `if_pc_q` |
| 4.5 | 222 | -0.208 ns | 4068 / 136 | 70,722 | 134,722 | IMEM → `CEN` pin of the IMEM macro |

Conclusions:
- **Post-synthesis F_max is still about 200 MHz** on the full RTL, as in the 31 Oct run.
- Standard-cell area at 9 ns is 0.95% larger than at 10 ns and 2.3% larger than the 58,843 µm² at 20 ns (12 Nov).
- From 9 ns down, Genus removes about 10 more flops with constant inputs that it still keeps at 10 ns: the number of sequential pins tied to constants in `post_syn_design_lint.rpt` drops from 12 to 2, and the clock-gating count drops by 1. The function is unchanged, but LEC on the 9 ns netlist has to accept that the constant flops were removed.

## 5. Period selection (100 MHz chosen on 18 Nov)

**Decision: synthesis and PnR at 9 ns, Tempus signoff at 10 ns (100 MHz).** After the `_p9` layout, Tempus at 10 ns has 0.977 ns of setup margin, and hold, recovery and removal are all positive (section 6). The netlist is synthesised at a tighter period so that the layout keeps margin once wire delay and clock skew appear. On 14 Nov Tempus was run before layout (ideal clock) on the netlist of section 4. Reports in `appendix/sta_soc_p9/`.

| Netlist | SDC | Setup WNS (violating paths) | Hold WNS (paths) | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| 9 ns | 9 ns | -0.022 (31) | -0.141 (1201) | +7.677 | +0.020 |
| 9 ns | 10 ns | **+0.978 (0)** | -0.141 (1201) | +8.677 | +0.020 |
| 10 ns | 10 ns | -0.009 (1) | -0.143 (1222) | +8.712 | +0.011 |

Notes:
- The 9 ns netlist checked at 10 ns has almost 1 ns of setup margin. The 10 ns netlist at 10 ns is already 9 ps negative right before PnR. The critical path is still IMEM → `if_pc_q`.
- Tempus is more pessimistic than Genus by about 0.02 ns at the same period, the same difference as in section 1.
- Hold does not get worse when the period is tightened: 1201 paths (the 12 Nov reference is 1241). This is pre-CTS hold, which Innovus fixes after CTS. The clock-gating group has 1 hold path at -0.006 ns, also due to the ideal clock.
- `check_timing`: no_drive 76 as on 12 Nov. Unconstrained 278 = 272 `SE` pins (136 ICGs) and 6 `RN` pins, fewer than the 298 of 12 Nov because the 9 ns netlist has fewer constant flops (section 4).
- Macro pulse width: `sram_2k_macro.lib` has `min_pulse_width` 0.45 ns, and coverage reports 0 PulseWidth violations, so the macro does not block 9 ns.
- 14 Nov: the official netlist on RTL `e60437a` (Genus 9 ns) gives exactly the numbers above: 4068 flops, 136 ICGs, 0 DRV, Tempus 10 ns setup +0.978. The Genus and Tempus reports are identical to the p9 netlist, because at 9 ns Genus had already removed the constant bits that the new RTL drops. The netlist is in `syn/out_soc/` on the server and has been released to PnR (`make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7`), LEC and GLS.
- 18 Nov: Tempus after layout at 10 ns on `pnr/out_soc_p9` (after ECO) passes all four kinds of checks (section 6), and 100 MHz is chosen.
- Consequence for the UART: the RTL and boot ROM are unchanged, so at 100 MHz the default baud rate is 230,400 (decided 18 Nov, `docs/spec/soc_spec.md` section 1).

### With and without clock gating (14 Nov, 9 ns)

Same RTL, same 9 ns period, only `CG` differs. CG=1 is the p9 netlist of section 4, and CG=0 was run separately into `syn/out_soc_cg0_p9` (without touching `syn/out_soc`). The CG=0 reports are in `appendix/synth_soc_cg0_p9/`. Both runs: 0 Genus errors, 0 DRV, 4068 flops, 0 scan flops, 0 latches.

| Metric | CG=0 | CG=1 | Difference |
| --- | --- | --- | --- |
| WNS | +1.6 ps | +0.7 ps | Both met |
| Standard cells (µm²) | 66,337 | 60,188 | **−9.3%** |
| Logic (µm²) | 39,730 | 32,687 | −7,043 |
| Flop (µm²) | 25,022 | 25,355 | +333 |
| ICG | 0 | 136 (884 µm²) | |
| Gated flops | 0 | 3880/4068 (95.4%) | |

Genus power (mW), default activity:

| Group | CG=0 | CG=1 | Difference |
| --- | --- | --- | --- |
| Flop | 1.400 | 0.361 | −74% |
| Logic | 0.617 | 0.345 | −44% |
| Clock (ICG) | 0 | 0.065 | |
| Macro | 0.045 | 0.045 | Unchanged |
| **Total** | **2.062** | **0.817** | **−60.4%** |

Notes:
- Area drops because flops with enable no longer need a feedback mux: 136 ICGs replace about 3,900 muxes.
- The largest reduction is the internal power of the flops (1.361 down to 0.347 mW), because flops receive no clock while holding their value. Leakage is almost unchanged (0.011 mW).
- Before CTS there is no real clock tree, so the clock network power is not counted in either version. After CTS, clock gating also saves the part of the clock tree behind the ICGs.
- The power numbers are only for comparing CG=0 and CG=1. Per-testcase power is measured separately.
- If the chosen period differs from 9 ns, rerun this comparison at that period.

## 6. After layout (on the lab server)

**Status (26 Nov):** the post-layout check on the `_p9` layout is done. After CTS and after route, 4 views, 0 violations, no ECO needed. If the layout changes, rerun it (the rerun on the final layout was completed on 26 Nov, see the row below).

**Status (26 Nov):** final layout after the VSS grid trim (`DBS/route_trim.enc`), Tempus 4 views, 10 ns: setup +0.977, hold +0.020, recovery +7.434, removal +0.023 ns, 0 violations. Reports in `appendix/sta_soc_p9_trim/`. It was not rerun after CTS because the trim only edits the VSS grid after route and the clock tree is unchanged. Removal of +0.023 ns is still positive.

Tempus reads the netlist, the SPEF from Innovus and the SDC written by Genus (`syn/out_soc/soc_top_synth.sdc`). RC corner typical, clock propagated.

| Date | Layout | Period | Setup | Hold | Recovery | Removal | Original report |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 14 Nov | `pnr/out_soc_u70`, core 420 × 420.7 µm (12 Nov netlist) | 20 ns | +0.190 | +0.014 | +17.817 | +0.033 | `appendix/sta_soc_u70/` |
| 18 Nov | `pnr/out_soc_p9` after ECO, core 420 × 420.7 µm, official netlist `e60437a` (Genus 9 ns, PnR 9 ns) | **10 ns (signoff)** | **+0.977** | **+0.020** | **+7.434** | **+0.023** | `appendix/sta_soc_p9_post/sdc_10/`, `appendix/pnr_soc_p9/` |
| 18 Nov | As above, cross-check at the PnR period | 9 ns | -0.023 (5 paths) | +0.020 | +6.434 | +0.023 | `appendix/sta_soc_p9_post/sdc_9/` |
| 19 Nov | `_p9` after CTS (`DBS/cts.enc`), 4 views, new SDC | 10 ns | +0.984 | +0.020 | +7.378 | +0.019 | `appendix/sta_soc_p9_sta05/cts_10_cross/` |
| 19 Nov | `_p9` after route (after ECO), 4 views, new SDC | **10 ns** | **+0.977** | **+0.020** | **+7.434** | **+0.023** | `appendix/sta_soc_p9_sta05/route_10_cross/` |
| 26 Nov | `_p9` final layout after the VSS grid trim (`DBS/route_trim.enc`), 4 views | **10 ns** | **+0.977** | **+0.020** | **+7.434** | **+0.023** | `appendix/sta_soc_p9_trim/` |

Notes:
- 18 Nov, `_p9` layout: Tempus at 10 ns uses `soc_10ns.sdc` (`soc.sdc` with a 10 ns period), and 9 ns uses the SDC written by Genus. At 9 ns Tempus reports -0.023 ns and Innovus after ECO reports -0.047 ns, the same difference as in earlier runs. Setup after layout at 10 ns (+0.977) is almost equal to before layout (+0.978), which means that wire delay and clock skew fit within the 1 ns margin. Coverage: 0 hold violations over 4351 check points, unconstrained 278 and no_drive 76 as before layout.
- 18 Nov, critical paths at 10 ns: setup from Q of IMEM macro bank 3 to `u_muldiv.p_lo_q_reg[48]`, removal at pin `RN` of `u_muldiv.p_hi_q_reg[33]`, hold at `u_dma.cur_dst_reg[24]`. `SPEF-1152` still appears at `i2c_scl_i` as in the u70 layout.
- 19 Nov, multiple corners: `make sta-soc VIEWS=cross` checks 4 views, setup and recovery at slow and fast, hold and removal at fast and slow. The server has only slow and fast `.lib` files for the standard cells (no typical), one RC corner (`rc_typ`), and `sram_2k_macro.lib` has only the typical corner. This is the maximum multi-corner coverage with the current PDK.
- 19 Nov, the first run with 4 views reported hold -0.199 ns in view `av_hold_slow`, 50 paths, all from input pins: 32 `gpio_i` and 1 `uart_rx` into the first flop of the synchroniser, 8 `spi_miso` into `u_spi.rx_data`, 9 `i2c_sda_i` into `u_i2c.rx_data` and `ack_in` (`appendix/sta_soc_p9_sta05/route_10_cross_before_fix/`). At the slow corner the clock tree is longer than `input_delay -min` of 0.3 ns. These are false violations: `gpio_i` and `uart_rx` are asynchronous, and `spi_miso` and `i2c_sda_i` change only at least 1 clock cycle after the sampling edge. They were fixed in `soc.sdc` with false paths (`docs/design/soc_top_integration.md` section 4.7), without resynthesis or a new PnR. After the fix: 0 violations in all 4 views. `check_timing` reports unconstrained 688 = 278 × 2 (4 views instead of 2) + 33 D pins of synchroniser flops × 4, and no_drive 152 = 76 × 2.
- 19 Nov, post-layout F_max: Tempus on the post-route SPEF at 9, 8.5 and 8 ns gives setup -0.023, -0.523, -1.023 ns (`appendix/sta_soc_p9_sta05/fmax_<period>/`). On the same critical path the smallest period is 9.023 ns, so the **post-layout F_max is about 110.8 MHz** (slow corner, RC typical). Hold, recovery and removal pass at every period tried. The 100 MHz signoff has about 10% margin.
- 19 Nov, after CTS: the netlist and SPEF were exported from `pnr/run_soc_p9/DBS/cts.enc` (Innovus `saveNetlist`, `extractRC`, `rcOut`) into `sta/run_soc/cts_p9/`. Setup after CTS (+0.984) is almost equal to after route (+0.977), so route and ECO barely reduce the margin.
- 26 Nov, final layout: the netlist is the same as after ECO. The reports are the same as `route_10_cross` apart from the header. Only `max_fanout` remains.
- 14 Nov, u70 layout: this was a trial run and not the official layout. Tempus numbers differ from Innovus by less than 0.03 ns. Coverage: 0 hold violations, unconstrained 298 as before layout.
- The setup critical path is still IMEM → `if_pc_q_reg[31]`. The worst removal is at pin `RN` of `minstret_q_reg[38]` in the CSR.
- Tempus reports `SPEF-1152` at net `i2c_scl_i`: this net in the SPEF lacks a connection compared with the netlist, and Tempus connects the missing part with a very small RC. It only affects the I2C input path (which goes through a synchroniser). The pin of this port should be rechecked in PnR. A possible cause is that this port has no load: `i2c_apb` does not read `scl_i` because there is no clock stretching (`rtl/periph/i2c_apb.v` line 213, `docs/design/soc_top_integration.md`), so the net has only a port and no receiving cell pin.
- It could not be run on `pnr/out_soc` (405 µm core) because `soc_top_pnr.v` was deleted when the run was repeated on 13 Nov.

## 7. Repeated sweep on 02 Dec for V2 (3-stage core, tag `v1-signoff`, Genus)

Run with `PERIODS="6.667 5.5 5" make synth-soc-sweep` in a separate clone of the `v1-signoff` tag (the V1 RTL). Reports in `appendix/synth_soc_v2_sweep/p<period>/`. The 5 ns period had to be run a second time, because the first run was interrupted by Ctrl-C.

| Period (ns) | Frequency (MHz) | WNS | Incl. macros (µm²) | Standard cells (µm²) | Critical path |
| --- | --- | --- | --- | --- | --- |
| 6.667 | 150 | +0.2 ps | 125,363 | 61,363 | IMEM macro → `u_muldiv.p_hi_q_reg[47]` |
| 5.5 | 182 | +0.2 ps | 126,807 | 62,807 | IMEM macro → `u_muldiv.p_hi_q_reg[38]` |
| 5 | 200 | 0.0 ps | 129,698 | 65,698 | IMEM macro → `if_pc_q_reg[12]` |

All three: 8 macros, 0 scan flops, 0 latches, 4068 flops, 136 ICGs.

- Standard-cell area equals the area including macros minus 64,000 µm² (8 macros × 8,000 µm²).
- From 150 to 182 MHz (21% higher frequency) the standard-cell area grows 2.4%. From 182 to 200 MHz (10% higher) it grows a further 4.6%.
- The 5 ns number matches the 14 Nov sweep (65,708 µm², section 4).
- All three critical paths **start at the `CLK` pin of the IMEM macro**, pass through the macro `CLK→Q` of 1.20 ns (`docs/design/sram_macro_flow.md` section 6), and then enter the multiplier or the branch comparator.
- This is a synthesis result, without wires, skew or hold fixing. V1 lost 23 ps at layout (section 6).
- Layout of V2 at 5.5 ns, 420 µm core: did not converge. Density reached 91% and WNS stayed around -0.5 ns over eight optimisation rounds, so the run was stopped. The 450 µm core at 5.5 ns did not converge either (`docs/implementation/place_and_route.md`, "182 MHz trial"). The 420 µm core at 6.667 ns finished, its Tempus results are in section 9.1.

## 8. Comparison of the 3-stage and 5-stage cores in `soc_top` (03 Dec)

The same commit `52adfcc` (RTL identical to `d65f301`), Genus at the slow corner, run as a batch on the server. Each variant has its own clone. The 5-stage core variants: default, `LOAD_FWD=0` (`RV5_LOAD_FWD_DEFAULT=0`) and `MEM_OVERLAP=1` (`CORE5_OVERLAP=1`). These are synthesis results, without wires, skew or hold fixing.

### 8.1 Area (µm², incl. 8 macros)

| Variant | 6.667 ns | 5.5 ns | Flop | ICG |
| --- | --- | --- | --- | --- |
| 3-stage core | 127,616 | 129,314 | 4193 | 138 |
| 5-stage core | 139,634 | 140,662 | 5674 | 165 |
| 5-stage core, `LOAD_FWD=0` | 139,749 | 140,800 | 5674 | 165 |
| 5-stage core, `MEM_OVERLAP=1` | 139,797 | 140,807 | | |

Standard-cell area equals the numbers above minus the 64,000 µm² of the 8 macros. The 5-stage core is about 12,000 µm² larger than the 3-stage core in standard cells (+18.9% at 6.667 ns, +17.4% at 5.5 ns) and has 1481 more flops. The two knobs `LOAD_FWD` and `MEM_OVERLAP` do not change the area significantly (under 0.3%).

### 8.2 WNS (ps) by period

Positive or 0: met. Negative: failed.

| Variant | 6.667 | 5.5 | 5 | 4.5 | 4.2 | 4 | 3.8 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 3-stage core | +0.2 | 0.0 | 0.0 | -295.2 | -625.3 | | |
| 5-stage core | +0.4 | 0.0 | 0.0 | 0.0 | -306.1 | -549.0 | -710.2 |
| 5-stage core, `LOAD_FWD=0` | 0.0 | +0.4 | 0.0 | 0.0 | -285.3 | -437.6 | -677.1 |
| 5-stage core, `MEM_OVERLAP=1` | +0.1 | +0.1 | | | | | |

- The 3-stage core has a smallest period of about 4.80 ns (4.5 + 0.295 and 4.2 + 0.625), that is about 208 MHz.
- The 5-stage core meets 4.5 ns and fails from 4.2 ns down. The smallest period (period + failure) at the three failing points is 4.51, 4.55 and 4.51 ns, about **4.5 ns (222 MHz)**. The `LOAD_FWD=0` variant: 4.49, 4.44 and 4.48 ns, about 4.47 ns.
- The smallest period hardly changes even when the period is forced from 4.2 down to 3.8 ns, which means that the tool has hit a limit.
- Area of the 5-stage core when forced: 148,243 µm² at 4 ns and 149,160 µm² at 3.8 ns (140,662 µm² at 5.5 ns, an increase of about 5 to 6%), for the same smallest period.

### 8.3 Threshold for the 5-stage core to be worth choosing

The 5-stage core takes more cycles than the 3-stage core on the same program (benchmark on `soc_top`). To win, its F_max must be higher by exactly that ratio.

| Program | Cycle ratio (5-stage / 3-stage) | Period the 5-stage core must reach (3-stage core 4.80 ns) |
| --- | --- | --- |
| CoreMark rv32im | 1.178 | 4.07 ns or less |
| Dhrystone rv32i | 1.239 | 3.87 ns or less |

After layout the core loses about 40 ps more compared with synthesis (the 3-stage core at 150 MHz misses by 38 ps, `docs/implementation/place_and_route.md` section 9), so some margin is needed.

### 8.4 Conclusions

- 3-stage core: smallest period about 4.81 ns (208 MHz). The critical path starts at `CLK` of the IMEM macro and ends at `CEN` of the same macro.
- 5-stage core: about 4.52 ns (221 MHz), `LOAD_FWD=0` about 4.47 ns (224 MHz). Faster than the 3-stage core by about 1.06 and 1.08 times.
- All 40 critical paths of the 5-stage core (both variants) end at `u_muldiv.p_hi_q` and `p_lo_q`. The path is: Q of the macro, LSU byte alignment, the `rs1_fwd` mux, then `a_i` of `rv32_muldiv` in the same cycle (`rtl/core5/rv32_core5.v` lines 397, 402, 512, 1013). `LOAD_FWD=0` cannot remove it because the mux is still there.
- A ratio of 1.18 (CoreMark) or 1.24 (Dhrystone) is needed. The 5-stage core reaches about 1.06 to 1.08, so it is **about 9% slower than the 3-stage core on CoreMark and 14% slower on Dhrystone**, and its standard-cell area is about 18% larger. At the synthesis step the 5-stage core is not worth choosing.
- CoreMark rv32im trace on the 5-stage core (1 iteration, `+trace`): 9,546 `MUL` instructions, 0 instructions using a load result 1 or 2 instructions later, 6,481 instructions 3 instructions later. So cutting the load path on its own costs no cycles on CoreMark. Latching the operands for every `MUL` (branch `muldiv-pipe`, e2ab430) costs about 2.6% of cycles, and the threshold to win is then 3.97 ns.
- Cutting the multiplier with a false path (03 Dec, block `core5`, `core.sdc`, b24e707): smallest period 4.81 ns (multiplier still present), 4.47 ns (next worst path: bus error, RAS recovery), 4.30 ns (RAS also turned off, next worst paths: load, branch compare, BTB update). These are block-level numbers and are not directly comparable to the 4.80 ns of `soc_top` (same version with the multiplier: block 4.81, `soc_top` about 4.5 ns). The difference between block and `soc_top` goes in opposite directions for the two cores (3-stage core block 4.66 and `soc_top` 4.80, 5-stage core block 4.81 and `soc_top` about 4.50), so it cannot be extrapolated in general.
- Core decision (04 Dec, `soc_top`, same `synth_soc.tcl` flow): 3-stage core P ≈ 4.8 ns (4.6 ns fails by 207 ps, 4.4 ns fails by 359 ps), 135.4k µm², critical path IMEM → `if_pc` and CEN of the IMEM macro. 5-stage core `MUL_PIPE=1` P ≈ 4.12 ns (about 16% faster), 144.5k to 145.7k µm² (+7%), CoreMark cycles up 18 to 21%. The 3-stage core is ahead in performance by about 1 to 4% and is 7% smaller. **The 3-stage core is chosen as the main core**, and the 5-stage core is an extension.
- 5-stage core cycles (`tb_core`, rv32im, CoreMark and Dhrystone): RAS on `MUL_PIPE=0` 1,160,547 and 384,059 (baseline). RAS off 1,176,189 (+1.35%) and 388,559 (+1.17%). RAS on `MUL_PIPE=1` 1,188,735 (+2.43%) and 385,059 (+0.26%). RAS off `MUL_PIPE=1` 1,204,377 (+3.78%) and 389,559 (+1.43%).

### 8.5 Limits

- The SRAM macro has a `CLK→Q` of 1.20 ns (`docs/design/sram_macro_flow.md` section 6), which is 30% of the period at 4 ns.
- The smallest period at the synthesis step is not the post-layout F_max.
- `MEM_OVERLAP=1` was run only down to 5.5 ns.

## 9. Post-CTS uncertainty and LVT library experiments (03 Dec)

Run in a separate clone (commit `1f52040`, RTL identical to section 8). Reports in `appendix/sta_soc_v2_unc/`, `appendix/synth_soc_v2_lvt/` and `appendix/synth_soc_v2_c3_p5p8/`.

### 9.1 Uncertainty reduced to jitter only after CTS (150 MHz V2 layout)

Tempus 4 views (`VIEWS=cross`) on `pnr/out_soc_v2_p6p667` (netlist and SPEF of the 02 Dec PnR run), the SDC is `soc.sdc` with `SOC_PERIOD 6.667`. The `base` run keeps the SDC uncertainty, and the `unc` run sets `UNC_SETUP=0.05 UNC_HOLD=0.03` (`sta/README.md`).

| Run | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0.15 / 0.08 (SDC) | -0.038 | +0.022 | +4.428 | +0.029 |
| `unc` | 0.05 / 0.03 | **+0.062** | +0.072 | +4.528 | +0.079 |

- The `base` run reproduces the numbers of section 7 and `docs/implementation/place_and_route.md` section 9, so the two runs are comparable.
- The gain equals exactly the uncertainty removed (0.100 ns for setup and recovery, 0.050 ns for hold and removal). The layout is unchanged.
- Reason: after CTS the clock is propagated and Tempus already accounts for the real skew of the clock tree (115 ps). The 0.15 ns uncertainty in `soc.sdc` includes a part for skew, so skew is counted twice (`soc.sdc` section 2).
- With uncertainty reduced to jitter only, the 3-stage core closes 150 MHz cleanly after layout in all 4 views, with no new PnR needed.
- This changes the signoff method and must be agreed before it is used. V1 was signed off with the SDC uncertainty, and the report must state which number uses which uncertainty.

### 9.2 LVT library

Genus `synth_soc.tcl` with `SYN_EXTRA_LIBS` set to `gsclib045_lvt/timing/slow_vdd1v0_basicCells_lvt.lib`. This file is at the same corner as the standard library (`nom_voltage 0.9`, `nom_temperature 125`). 3-stage core, 4.5 ns. The non-LVT baseline is the run of section 8 (`appendix/synth_soc_v2_core_compare/core3_p4.5/`).

| Metric | Non-LVT | LVT | Difference |
| --- | --- | --- | --- |
| WNS | -295.2 ps | **0.0 ps** | Met |
| Area incl. macros (µm²) | 136,272 | **127,659** | -6.3% |
| Cell count | 29,454 | 22,871 (20,363 LVT cells, 89%) | |
| Leakage (mW) | 0.0114 | 0.0166 | +46% |
| Genus total power (mW) | 1.875 | **1.610** | -14% |

- Both: 8 macros, 0 scan flops, 0 latches. The LVT version has 4193 flops and 138 ICGs.
- The non-LVT version has to upsize a lot of cells and still fails. LVT cells are fast to begin with, so the area at 4.5 ns is close to the non-LVT version at 6.667 ns (127,616 µm², section 8.1).
- Genus uses LVT almost everywhere, because `synth_soc.tcl` does not enable leakage optimisation. Leakage grows but is only about 1% of total power. Genus power uses default activity and is for relative comparison only.
- To use LVT for V2, the whole post-synthesis flow must be changed: `mmmc.view` and Tempus read the LVT `.lib` at the slow and fast corners, Innovus reads the LVT LEF, and the GDS map and the LVS netlist contain LVT cells. This has not been done.
- 3-stage core at 5.8 ns non-LVT (netlist for a trial PnR at 6.0 ns): WNS 0.0 ps, 128,427 µm² incl. macros, 4193 flops, 138 ICGs, leakage 0.0110 mW, total 1.212 mW. It lies between the two points 6.667 ns (127,616 µm²) and 5.5 ns (129,314 µm²) of section 8.1.
- Power per MHz is nearly equal: LVT 4.5 ns 1.610 mW / 222 MHz = 7.25 µW/MHz, non-LVT 5.8 ns 1.212 mW / 172 MHz = 7.04 µW/MHz. The LVT version at 4.5 ns is also smaller than the non-LVT version at 5.8 ns.
- LVT at 4.0 ns (250 MHz) also meets timing: WNS 0.0 ps, 128,847 µm² incl. macros (23,819 cells), 4193 flops, 138 ICGs, leakage 0.0168 mW, total 1.785 mW (7.14 µW/MHz). The area is only 0.9% larger than the LVT version at 4.5 ns.
- LVT at 3.6 ns fails by 5.0 ps, so the ceiling of the 3-stage core with LVT is about **3.61 ns (277 MHz)** at the synthesis step. 131,533 µm² incl. macros (25,535 cells), leakage 0.0173 mW, total 1.989 mW.
- 5-stage core with LVT at 4.0 ns: **met** (WNS 0.0 ps), 139,978 µm² incl. macros (26,333 cells), 5674 flops, 165 ICGs, leakage 0.0179 mW, total 2.614 mW. Without LVT at the same period it fails by 549 ps and takes 148,243 µm² (section 8.2). The ceiling of the 5-stage core with LVT is below 4.0 ns and has not been found.
- Compared on the same LVT library: the 3-stage core is about 3.61 ns. To win on CoreMark (cycle ratio 1.178, section 8.3), the 5-stage core would have to reach about 3.06 ns, and about 2.91 ns on Dhrystone. The 5-stage core with LVT is only sure to reach 4.0 ns, so it is unlikely to win without cutting further critical paths.
- Every comparison between the 3-stage and 5-stage cores must use the same set of libraries.

### 9.3 The 4 ns critical path of the 5-stage core

From `appendix/synth_soc_v2_core_compare/core5_p4/timing_paths.rpt` (slack -549 ps):

| Segment | Time (ns) |
| --- | --- |
| `CLK→Q` of the IMEM macro | 1.20 |
| Bus response, load alignment, forward mux | 0.94 |
| Multiplier `u_muldiv` to `p_hi_q` | 2.14 |
| Setup and uncertainty | 0.27 |

- 39 of the 40 paths start at the IMEM macro (IMEM read data through the bus port of `imem_port`), not only from the DMEM.
- In the 5-stage core version that just meets 4.5 ns (`core5_p4.5`), besides the multiplier there are 13 paths from the IMEM macro to the BTB counters and 6 paths to the RAS. Once the multiplier has an operand register (branch `muldiv-pipe`), this group of instruction-fetch paths may be the next ceiling.

## 10. V2 on the frozen commit `31de447` (09 Dec)

> Superseded: the submitted layout is `s63eco3` at 150 MHz (`docs/evaluation/ppa_results.md` section 0). This section is kept as history.

Run in a separate clone at commit `31de447` (RTL freeze, default configuration, extension blocks not enabled). Every Tempus run uses 4 views (`VIEWS=cross`) and `soc_6p667.sdc` (`soc.sdc` with `SOC_PERIOD 6.667`). Reports are in the `appendix/` directories named in each section.

### 10.1 Genus V2 freeze, 3-stage core, 6.667 ns

`make synth-soc PERIOD=6.667`. Reports in `appendix/synth_soc_v2_12/`.

| Metric | V2 freeze (`31de447`) | V1 same period (02 Dec, section 7) |
| --- | --- | --- |
| WNS | +0.1 ps | +0.2 ps |
| Macro | 8 | 8 |
| Flop / ICG | 4276 / 142 | 4068 / 136 |
| Scan flop, latch | 0, 0 | 0, 0 |
| Area incl. macros (µm²) | 128,419 | 125,363 |
| Standard cells (µm²) | 64,419 | 61,363 |
| Genus total power (mW) | 1.092 | 1.066 |

- Standard-cell area is 5.0% larger than V1, due to the added SYSCTRL, CRC32, and GPIO and SPI interrupts. The spinlock and mailbox block and the timer of core 2 exist only with `CORE1=1`, so they are not in this netlist.
- The critical path is still from CLK of the IMEM macro to `u_core.if_pc_q_reg`, the same as V1 (section 1).
- This netlist was released to PnR.

### 10.2 Tempus before layout (ideal clock)

The single-core netlist of section 10.1 and the dual-core netlist (`CORE1=1`, 9 macros, 6,589 flops, 205 ICGs, commit `b3f4b25`, same RTL). Reports in `appendix/sta_soc_v2_12_pre/`.

| Netlist | Setup (endpoint count) | Hold (endpoint count) | Recovery | Removal |
| --- | --- | --- | --- | --- |
| `c3`, single core | -0.036 (32) | -0.144 (1169) | +5.188 | -0.041 |
| `core1`, dual core | -0.065 (66) | -0.151 (1345) | +5.060 | -0.042 |

- Negative hold and removal are normal before CTS, the same as V1 (-0.141 ns, section 1). Innovus fixes hold after CTS.
- Setup is negative by a few tens of ps because Tempus also checks the view `av_setup_fast` and computes delay slightly differently from Genus. The worst path of the single-core version is the IMEM macro to `if_pc_q_reg[9]`.
- The dual-core version is only 29 ps worse than the single-core version at this step. The worst path is the IMEM macro through the multiplier to `u_muldiv.p_lo_q_reg[48]`.

### 10.3 Tempus after the `_ctrl` layout (the layout chosen for V2)

Layout of 04 Dec (`out_soc_ctrl`, core 420 × 420.7 µm). The netlist of this layout is the 02 Dec version synthesised from the `v1-signoff` tag, not the V2 freeze netlist. Reports in `appendix/sta_soc_v2_ctrl/`.

| Run | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0.15 / 0.08 (SDC) | -0.053 | +0.013 | +4.110 | +0.099 |
| `unc` | 0.05 / 0.03 | **+0.047** | +0.063 | +4.210 | +0.149 |

- By `soc.sdc`, `_ctrl` reaches about 6.72 ns (149 MHz). 39 endpoints violate setup: 22 at `if_pc_q_reg`, 8 at the `E` pin of ICGs, and the rest at the multiplier, the BTB and the macro input pins. The worst path is from the IMEM macro to `if_pc_q_reg[6]`.
- With uncertainty reduced to jitter only, `_ctrl` is clean at 150 MHz in all 4 views. The difference between the two runs equals exactly the uncertainty removed, as in section 9.1.
- Compared with the earlier V2 layout (section 9.1): setup is 15 ps worse, hold 9 ps worse, removal 70 ps better. Innovus reports -0.048 ns for `_ctrl`, and Tempus 4 views is 5 ps worse.
- Main signoff follows `soc.sdc`, and the jitter-only number is for reference (decided on 05 Dec).
- Two-corner SDF for the GLS of this layout: Innovus writes `soc_top.sdf` (setup corner), and `make sdf-soc-hold` writes `soc_top_hold.sdf` and `soc_top_setup.sdf` (Tempus). The two setup-corner files from Innovus and Tempus differ by only about 860 bytes out of 15.9 MB. The SDF files are kept on the server and are not put into git.

### 10.4 Tempus after the dual-core `_v2c2` layout

Dual-core layout (`out_soc_v2c2`, core 493 × 492.5 µm), `CORE1=1` netlist of section 10.2. SDC uncertainty. Reports in `appendix/sta_soc_v2c2/`.

| Group | WNS | TNS | Endpoint count |
| --- | --- | --- | --- |
| Setup `clk` | -0.362 | -84.609 | 549 |
| Setup `E` pin of ICG | -0.372 | -9.492 | 31 |
| Hold `clk` (`av_hold`) | -0.084 | -5.263 | 298 |
| Removal | -0.031 | -0.137 | 22 |
| Recovery | +4.586 | | |

- The dual-core layout reaches about 7.04 ns (142 MHz), within the predicted range of 7.0 to 7.3 ns.
- The worst setup path is from `u_muldiv.hi_q_reg` to `wb_result_q_reg[29]` of core 1.
- Hold and removal are still negative after route, so this layout is not clean. To use it, hold and setup must be fixed and the run repeated.
- `summary.txt` lists only the `clk` group (-0.362). The real setup WNS is -0.372 at the `E` pin of an ICG.

### 10.5 HVT and LVT at 6.667 ns

Same RTL and period as section 10.1. The HVT version uses `SYN_EXTRA_LIBS` set to the slow HVT `.lib` and `SYN_LEAKAGE=1` (which sets `max_leakage_power 0` and `leakage_power_effort medium`). The LVT version uses the slow LVT `.lib` without `SYN_LEAKAGE`, as in section 9.2. Reports in `appendix/synth_soc_v2_vt/`.

| Metric | Standard (10.1) | HVT | LVT |
| --- | --- | --- | --- |
| Cells changed in type | 0 | 19,305 HVT | 20,715 LVT |
| WNS | +0.1 ps | 0.0 ps | +0.4 ps |
| ICG | 142 | 141 | 142 |
| Area incl. macros (µm²) | 128,419 | 133,068 (+3.6%) | 126,288 (-1.7%) |
| Leakage (mW) | 0.0110 | 0.0106 (-3.8%) | 0.0164 (+48.9%) |
| Internal (mW) | 0.825 | 0.661 (-19.9%) | 0.858 (+4.0%) |
| Switching (mW) | 0.256 | 0.216 (-15.7%) | 0.265 (+3.5%) |
| Genus total (mW) | 1.092 | **0.888 (-18.7%)** | 1.139 (+4.3%) |

- HVT: Genus replaces most standard cells with HVT and still meets timing. Leakage drops only 3.8% because most of the leakage is in the 8 SRAM macros, which HVT cannot replace. The total power reduction is mainly in the dynamic part. This is a vectorless Genus number, and SAIF is needed to confirm it.
- LVT: at 150 MHz there is no benefit. Leakage grows 49% in exchange for 1.7% area. LVT is only useful when a shorter period is needed (section 9.2).
- Genus HVT reports a single warning `ENV_PA-36` (a later Genus version will need an extra command to enable leakage optimisation). With Genus 21.10 the command still takes effect, so the result is not affected.
- Using either HVT or LVT for V2 requires changing the post-synthesis flow (section 9.2). V2 signoff keeps the standard library, and HVT and LVT are recorded in the report as a survey.

### 10.6 LEC and GLS on the V2 netlist

| Check | Netlist | Result | Report |
| --- | --- | --- | --- |
| LEC RTL vs. netlist (`run_lec_soc.sh`) | V2 freeze, single core | 4170 Equivalent, **0 Non-equivalent**, 115 Abort, 47 minutes | `appendix/lec_soc/v2_12/` |
| GLS zero delay (`gls_soc.sh`, Xcelium) | V2 freeze, single core | **79/79 PASS** | `appendix/gls_soc_v2/c3/` |
| GLS zero delay, `CORE1=1` | Dual-core netlist (9 macros) | **85/85 PASS**, including 6 `dual_*` tests | `appendix/gls_soc_v2/core1/` |

- The 115 Abort points are only in `u_core/g_md` (the multiplier-divider) and `u_apb`, as in the `CORE1=1` LEC run (187 Abort, 140 in the multiplier-dividers of the two cores, 47 in `u_apb`). The run did not use `analyze multiplier -cdp_info`, the same as V1. The later `s63g` run uses it and has 0 Abort (`appendix/signoff_s63g/lec/`).
- The memory images were built on another machine at `31de447` (`make fw-soc fw-soc-c bench-soc` and `make fw-soc CORE1=1`) and copied to the server.
- On the server, run GLS with `bash scripts/gls_soc.sh` with `OUT` as a path relative to the repo. The script writes the log with `-l "$REPO/$log"`, so an absolute `OUT` prevents Xcelium from opening the log. `make gls-soc CORE1=1` in a clone that was just built in another configuration changes the Makefile `BUILD_KEY` and deletes all memory images.

### 10.7 Tempus after the final V2 layout `_v2_12`

Layout run on 10 Dec (`out_soc_v2_12`). The V2 freeze netlist of section 10.1, with the same configuration as `_ctrl`: core 420.0 × 420.7 µm, `SKEW=0.050`, `VIA_EFFORT` and `VIA_RESERVE` not set. Tempus 4 views with `soc_6p667.sdc`. The numbers were rechecked against the reports of 11 Dec. Tempus reports in `appendix/sta_soc_v2_12/`, Innovus reports in `appendix/pnr_soc_v2_12/`.

| Run | Uncertainty setup / hold (ns) | Setup (TNS, endpoint count) | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0.15 / 0.08 (SDC) | -0.112 (-1.968, 50) | +0.011 | +3.966 | +0.027 |
| `unc` | 0.05 / 0.03 | -0.012 (-0.012, 1) | +0.061 | +4.066 | +0.077 |

- The `base` run has 64 endpoints that violate setup: 50 in the `clk` group and 14 at the `E` pin of ICGs (worst -0.089). By destination: 30 at `if_pc_q_reg`, 14 at ICGs, 8 at the BTB, 7 at the multiplier, 5 at macro input pins. The worst path is from IMEM macro bank 0 to `u_core.if_pc_q_reg[29]`, the same as `_ctrl` and V1.
- By `soc.sdc`, this layout signs off at **6.8 ns (147 MHz)** with positive slack: setup +0.021, hold +0.011 ns (Tempus, 14 Dec). At 6.667 ns it is not clean. The figure 6.78 ns (147.5 MHz) is an estimate from the WNS at 6.667 ns. With uncertainty reduced to jitter only, exactly 1 endpoint remains at -0.012 ns (about 149.7 MHz).
- Hold, recovery and removal are positive in both runs. The views `av_setup_fast`, `av_hold` and `av_hold_slow` have no setup violations.
- Compared with `_ctrl` (section 10.3): setup is 59 ps worse, hold 2 ps worse, removal 72 ps worse. The netlists differ: `_ctrl` uses the V1 netlist (02 Dec), and `_v2_12` uses the V2 netlist with added SYSCTRL, CRC32 and interrupts, so the standard-cell area grows by about 5% (section 10.1).
- Innovus after route reports setup -0.143 ns (82 paths, 66 reg2reg, 16 reg2cgate), hold +0.007. Tempus 4 views is 31 ps better than Innovus.
- Innovus: 0 DRC, 0 antenna, max_cap 0, max_fanout 0, max_tran 5 nets (17 pins, worst -0.109 ns at the boot ROM; 2 nets at the boot ROM, 1 at the DMA, 1 at the multiplier, 1 at the ALU). Standard cells 82,852 µm², density outside the macros 73.5%.
- The two-corner SDF of this layout (`soc_top_setup.sdf` and `soc_top_hold.sdf`) is kept on the server and is not put into git. The SDF does not depend on the SDC period, so GLS can use it directly.
- Tempus 4 views at the signoff period of 6.8 ns (14 Dec): `base` setup +0.021, hold +0.011, recovery +4.099, removal +0.027 ns. `unc` setup +0.121, hold +0.061 ns. No violation remains in any view. The signoff frequency for gate G2 is 147 MHz. Reports in `appendix/sta_soc_v2_12_p68/`.

### 10.8 ECO for `max_tran` (14 Dec)

ECO on a copy of the `_v2_12` database, fixing the 5 `max_tran` nets of section 10.7. Tempus 4 views, SPEF re-extracted after the ECO. The numbers were cross-checked against the reports of 15 Dec. Reports in `appendix/v2_13_eco/`.

| Net | Driving cell | Change |
| --- | --- | --- |
| Boot ROM `n_283` | `g12872` | `NAND3X1` → `NAND3X2` |
| Boot ROM `n_316` | `g12860` | `NAND2BX1` → `NAND2BX2` |
| DMA `cur_src[10]` | `cur_src_reg[10]` | `DFFRHQX1` → `DFFRHQX2` |
| Multiplier `n_230` | `g14876` | `AOI22X1` → `AOI22X2` |
| ALU `n_36` | `g3967` | `AOI22X1` → `AOI22X2` |

| Period (ns) | Run | Setup (TNS, endpoint count) | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| 6.667 | `base` | -0.111 (-1.919, 50) | +0.012 | +3.956 | +0.027 |
| 6.667 | `unc` | -0.011 (-0.011, 1) | +0.062 | +4.056 | +0.077 |
| **6.8** | **`base`** | **+0.022** | **+0.012** | **+4.089** | **+0.027** |
| 6.8 | `unc` | +0.122 | +0.062 | +4.189 | +0.077 |

- `max_tran` goes to 0 after one ECO round. `max_cap` and `max_fanout` remain 0.
- At 6.667 ns the `base` run still has 14 more endpoints at the `E` pin of ICGs, worst -0.087 ns, the same endpoint count as before the ECO.
- Timing changes by no more than 1 ps in setup and hold, and recovery is 10 ps worse. The signoff frequency stays at **147 MHz (6.8 ns)**.
- Standard cells 82,859 µm², up 7 µm². Only 5 cells changed size.
- GLS with SDF 82/82 PASS at the max and min corners, LEC g2g 4285 Equivalent and 0 Non-equivalent, LVS MATCH (`docs/evaluation/ppa_results.md` section 10).
- This layout is not yet Pegasus-clean: 57 `VIAk` errors and 27 antenna errors remain, as before the ECO. If the submitted layout changes, a new section must be added for that layout.

### 10.9 Tempus after the V2 survey layouts (12 Dec to 14 Dec)

Six layouts from the same RTL `31de447`, core 450 × 450 µm, Genus and PnR at the same period. `p48` and `p52` use `synth_soc.tcl`, and the `opt` versions use `synth_soc_opt.tcl` (effort high). The numbers below are from the `base` run, in ns. The endpoint count combines the `clk` group and the `E` pin of ICGs. Reports in `appendix/v2f_survey/<version>/sta/`.

| Version | Period | Setup (endpoint count) | Hold `av_hold` (endpoint count) | Hold `av_hold_slow` (endpoint count) | Period estimated from setup |
| --- | --- | --- | --- | --- | --- |
| `p48` | 4.8 | -1.776 (655) | -0.231 (42) | -0.530 (32) | 6.576 (152.1 MHz) |
| `p52` | 5.2 | -0.538 (467) | -0.092 (46) | -0.063 (6) | 5.738 (174.3 MHz) |
| `opt46` | 4.6 | -1.501 (930) | -0.226 (84) | -0.530 (36) | 6.101 (163.9 MHz) |
| `opt48` | 4.8 | -1.898 (686) | -0.195 (38) | -0.418 (31) | 6.698 (149.3 MHz) |
| `opt50` | 5.0 | -1.558 (558) | -0.145 (51) | -0.250 (28) | 6.558 (152.5 MHz) |
| `opt52` | 5.2 | -0.620 (496) | -0.130 (71) | -0.175 (32) | 5.820 (171.8 MHz) |

- **No version can be signed off.** Hold is negative in both views and does not depend on the period, so lowering the frequency does not fix it. Recovery and removal are positive in all six versions.
- With `unc`, hold improves by 0.05 ns but is still negative in all six versions (from -0.042 to -0.480 ns).
- The last column considers setup only and is not a signoff frequency.
- `summary.txt` of `p52` lists setup -0.537 because it takes only the `clk` group. The real WNS is -0.538 at the `E` pin of an ICG.
- Genus reports WNS 0 in all six versions, and after layout 0.5 to 1.9 ns is lost. The two 5.2 ns versions are faster than every 4.6 to 5.0 ns version, so forcing a shorter Genus period does not help.
- The 14 Dec V2 layout is kept. The comparison of area, EPI and EDP is in `docs/evaluation/ppa_results.md` section 10.2.

### 10.10 Tempus after the submitted layout `s63eco3` (17 Dec)

Same RTL `31de447`. The netlist was synthesised again at 6.3 ns, then placed and routed at 6.667 ns, followed by ECO rounds for antenna, `max_tran` and hold. Tempus 4 views, `soc.sdc` with `SOC_PERIOD 6.667` and the `base` uncertainty (setup 0.150 ns, hold 0.080 ns). Reports in `appendix/signoff_s63eco3/sta_p6p667/base/`, LEC reports in `appendix/signoff_s63eco3/lec_rtl/`. The SDC used on the server is `soc.sdc` with only `SOC_PERIOD` changed.

| Check | Result |
| --- | --- |
| Setup WNS, `av_setup` | **+0.022** (TNS 0, 4523 of 4558 endpoints met, 35 untested) |
| Hold WNS, `av_hold` | **+0.019** (TNS 0) |
| Recovery / removal | +4.776 / +0.032 (4060 of 4062 met, 2 untested) |
| Clock gating setup / hold | 142 ICGs, 0 violations |
| `max_tran` (Innovus and Tempus) | 0 |
| Clock skew, slow / fast corner | 0.175 / 0.058 |

- **Signoff frequency is 150 MHz (6.667 ns).** This is the submitted layout and it replaces the 147 MHz signoff of section 10.8.
- The worst setup path runs from `u_accel` `state_reg[1]` to `c_out_reg[19]` of a PE. The worst hold path is a self-loop on `abuf_reg[61]` in the accelerator wrapper.
- The setup margin is the same as section 10.8 (22 ps), and hold improves from 12 to 19 ps.
- Innovus reports setup -0.045 ns after route at the same period. Signoff uses Tempus on the extracted SPEF, which gives +0.022 ns. That run had SI off. With SI on (21 Dec), Tempus gives setup -0.033 ns and hold +0.005 ns for `s63eco3` (`appendix/signoff_s63eco3/sta_si/`), and setup +0.001 ns and hold +0.005 ns for `s63g`, which adds a 4-cell ECO (`appendix/signoff_s63g/`).
- LEC RTL against the layout netlist: 4170 Equivalent, 0 Non-equivalent, 115 Abort. The abort points are 69 in `u_muldiv` and 46 in `u_apb` (`psel` 11, `rsp_rdata` 32, `st`, `rsp_err`, `rsp_valid` 1 each).
- Genus at 6.3 ns (netlist of this layout): WNS +0.5 ps, 4276 flops, 142 ICGs, 0 latches, 0 scan flops, 64,784 µm² of standard cells (128,784 µm² with the 8 macros), 1.122 mW with default activity. The critical path runs from the IMEM macro to `if_pc_q_reg[8]` (`appendix/signoff_s63eco3/genus_6p3/`).
- Still missing: the Tempus run with the `unc` uncertainty for this layout.
