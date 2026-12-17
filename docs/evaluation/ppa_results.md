# SoC PPA table

Collects the official power, performance and area figures of `soc_top` and `rv32_core` in one place, converts area to GE and rechecks EPI. Figures come from the reports copied into `appendix/` and from the result documents, no tool was re-run. Dated 26 Nov.

Figures that changed with the final layout and the post-layout power are listed in section 7. They were updated on 26 Nov.

## 1. Main PPA table

Final period 10 ns (100 MHz). Synthesis and PnR run at 9 ns so that the layout keeps some margin (`docs/implementation/timing_results.md` section 5).

| Group | Metric | Value | Measurement condition | Source |
| --- | --- | --- | --- | --- |
| Timing | Signoff frequency | **100 MHz** | Tempus on the final `route_trim` layout, 4 views, setup +0.977 ns, hold +0.020 ns, recovery +7.434 ns, removal +0.023 ns | `docs/implementation/timing_results.md` section 6 |
| Timing | F_max after synthesis | **about 200 MHz** | Genus period sweep, 5 ns passes, 4.5 ns misses by 0.208 ns | `docs/implementation/timing_results.md` section 4 |
| Timing | F_max after layout | **about 110.8 MHz** | Tempus on post-route SPEF, minimum period 9.023 ns, slow corner, RC typical | `docs/implementation/timing_results.md` section 6 |
| Area | Standard cells after synthesis | 60,188 µm² = **58.66 kGE** | Genus 9 ns, netlist `e60437a`, 4068 flops, 136 ICGs | `appendix/synth_soc_e60437a/` |
| Area | Standard cells after layout | 71,800 µm² = **69.98 kGE** | Innovus `_p9`, fillers not counted. The final `route_trim` layout is unchanged (section 2) | `appendix/pnr_soc_p9/summary/` |
| Area | SRAM macros | 64,000 µm² | 8 `sram_2k_macro` macros (16 KB IMEM, 16 KB DMEM) | `gates.rpt`, Innovus summary |
| Area | Chip core, density | 420 × 420.7 µm, **63.7%** outside macros | Innovus `_p9`, macros take 36.2% of the core | `docs/implementation/place_and_route.md` section 6 |
| Area | `rv32_core` alone | 30,226 µm² = **29.46 kGE** | Genus 20 ns, 28 Oct, IM, 8-entry BTB | `appendix/core_signoff/synthesis/` |
| Power | Power per testcase, pre-layout | 0.306 to 0.478 mW | Genus, SAIF from GLS, slow, 10 ns | `docs/implementation/power_results.md` section 5 |
| Power | Power per testcase, post-layout | **0.580 to 0.965 mW** | Innovus, pre-layout SAIF, SPEF of `route_eco`, slow, SAIF at 10 ns, PnR SDC at 9 ns | `docs/implementation/power_results.md` section 9 |
| Power | Power per testcase, post-layout, fast corner | 0.879 to 1.452 mW, CoreMark 1.365 mW (EPI about 14.93 pJ/instruction) | Innovus, `fast_vdd1v0`, 1.1 V rail, pre-layout SAIF, `route_eco`, same conditions as the post-layout slow run except the corner. EPI = P × 1.094 / 100 MHz (calculated) | `appendix/power_soc_post_fast/summary.md` |
| Power | CoreMark power | 0.456 mW pre-layout, **0.907 mW** post-layout | As above, `coremark_rv32im` | `docs/implementation/power_results.md` sections 5 and 9 |
| Power | Static power (leakage) post-layout | **0.0179 to 0.0211 mW** | As the post-layout run, about 2 to 3% of the total. About 91% is leakage of the SRAM macros | `appendix/power_soc_post/summary.md`, `docs/implementation/power_results.md` section 9.1 |
| Power | Clock tree power post-layout | **about 0.17 mW**, 18 to 28% of the total | As the post-layout run, `Clock` group in the Innovus report | `docs/implementation/power_results.md` section 9.1 |
| Power | EPI | 4.53 to 5.86 pJ/instruction pre-layout, **8.69 to 11.59 pJ/instruction** post-layout, CoreMark 5.14 and 10.23 | EPI = P × CPI / f | Section 4 |
| Perf | CPI (measured region), IPC = 1/CPI | CPI 1.094 (CoreMark), 1.206 (Dhrystone). IPC 0.914 and 0.829 | RTL `soc_top`, rv32im, M1W1 | `docs/evaluation/benchmarks.md` |
| Perf | DMIPS/MHz | **0.882** | As above | `docs/evaluation/benchmarks.md` |
| Perf | CoreMark/MHz | **3.210** | As above, 3 iterations | `docs/evaluation/benchmarks.md` |
| Perf | At 100 MHz | 88.2 DMIPS, 321 CoreMark | The two figures above times 100 | Calculated |
| Clock gating | Against CG=0 | Standard cells **−9.3%**, power **−60.4%** | Genus 9 ns, default activity | `docs/implementation/timing_results.md` section 5 |

## 2. Area and GE

GE = standard cell area / NAND2X1 area. In `slow_vdd1v0`, NAND2X1 = **1.026 µm²**. This is read from two `gates.rpt` files: `core_signoff` (400 cells, 410.400 µm²) and `synth_soc_e60437a` (1326 cells, 1,360.476 µm²). The Innovus `area.rpt` also records `Gate area 1.0260 um^2`.

GE counts standard cells only. SRAM macros are not made of logic gates so they are not converted to GE and are listed separately in µm².

| Row | Standard cells (µm²) | GE | kGE | Flops | ICG | Report |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `rv32_core`, Genus 20 ns | 30,226.4 | 29,460 | 29.46 | 2163 | 58 | `appendix/core_signoff/synthesis/` |
| `soc_top`, Genus 9 ns, CG=1 (official) | 60,187.5 | 58,662 | 58.66 | 4068 | 136 | `appendix/synth_soc_e60437a/` |
| `soc_top`, Genus 9 ns, CG=0 (reference) | 66,336.9 | 64,656 | 64.66 | 4068 | 0 | `appendix/synth_soc_cg0_p9/` |
| `soc_top`, after layout `_p9` | 71,800.2 | 69,981 | 69.98 | - | - | `appendix/pnr_soc_p9/` |

Notes:
- The total area of Genus (124,187.5 µm²) and of the Innovus `area.rpt` (135,800.2 µm²) both include 64,000 µm² of macros. The table above has the macros subtracted.
- The post-layout figure is the `Total area of Standard cells(Subtracting Physical Cells)` line in the Innovus summary, that is, without fillers. The density of 63.7% is the `Pure Gate Density #4` line (macros and fillers subtracted). It is the same as 71,800 / (176,677 − 64,000).
- The final `route_trim` layout only fixes the `VSS` grid, and the netlist is unchanged (`docs/implementation/place_and_route.md` section 8). So the cell area, GE, density and post-layout F_max stay as in `_p9`. The 100 MHz signoff measured again on the final layout is still +0.977 ns (`appendix/sta_soc_p9_trim/`).
- After layout the standard cells grow 19.3% compared with after synthesis. The increase is the CTS clock tree, the hold-fix buffers and the post-route optimization buffers.
- The `rv32_core` accounts for about 50% of the standard cells of the SoC after synthesis. The rest is the accelerator, DMA, peripherals and bus.
- The `rv32_core` figure matches `docs/evaluation/core_comparison.md` (29.46 kGE). Performance per area of the core: 3.210 / 29.46 = 0.109 CoreMark/MHz/kGE.
- The `rv32_core` figure is from a separate synthesis at 20 ns on 28 Oct. Inside the SoC the core is synthesized together in the 9 ns netlist and may be slightly larger. The repo has no separate area report for the core inside the 9 ns netlist.

## 3. Timing

| Step | Period | Setup | Hold | Report |
| --- | --- | --- | --- | --- |
| Genus, official netlist | 9 ns | +0.7 ps | Not checked (ideal clock) | `appendix/synth_soc_e60437a/qor.rpt` |
| Tempus before layout | 10 ns | +0.978 ns | −0.141 ns (before CTS, fixed by Innovus afterwards) | `appendix/sta_soc_p9/` |
| Innovus after ECO | 9 ns | −0.047 ns | +0.020 ns | `appendix/pnr_soc_p9/eco/` |
| Tempus after route, 4 views | 10 ns | +0.977 ns | +0.020 ns | `appendix/sta_soc_p9_sta05/route_10_cross/` |
| **Tempus final `route_trim` layout, 4 views (signoff)** | **10 ns** | **+0.977 ns** | **+0.020 ns** | `appendix/sta_soc_p9_trim/` |

- The F_max of about 200 MHz after synthesis comes from the period sweep, not from the slack at 9 ns. Genus only optimizes until the constraint is just met, so 1 / (9 − 0.0007) ≈ 111 MHz is not F_max.
- The 200 MHz and 110.8 MHz figures must not be used to compute the degradation caused by layout. The two are measured on two different netlists. The 200 MHz figure is a separate netlist synthesized at 5 ns (65,708 µm² standard cells), ideal clock, no wire delay, macros using the typical `.lib`. The 110.8 MHz figure is the 9 ns netlist (60,188 µm²) that went into layout, with a propagated clock and real wire loads. The 9 ns netlist was never optimized for 200 MHz.
- The post-layout F_max of about 110.8 MHz is the Tempus figure. Innovus at 9 ns gives −0.047 ns, that is about 110.5 MHz, a difference below 0.03 ns as in previous runs.
- The 100 MHz signoff has about 10% margin over the post-layout F_max.

## 4. Power and EPI

Pre-layout: Genus reads the SAIF of the GLS (STA netlist, zero delay), slow corner, clock 10 ns. There is no real clock tree and no real wire load. Post-layout: Innovus, same SAIF, post-ECO SPEF of `route_eco`, slow corner, SAIF at 10 ns but the database keeps the PnR SDC of 9 ns (`docs/implementation/power_results.md` sections 9 and 9.1). Instret comes from RTL simulation, cycles from GLS (`docs/implementation/power_results.md` sections 2 and 5).

| Testcase | Cycles (GLS) | Instret | CPI | IPC | P pre-layout (mW) | Energy pre-layout (µJ) | EPI = E / instret (pJ) | EPI = P × CPI / f (pJ) | P post-layout (mW) | Leakage post-layout (mW) | Energy post-layout (µJ) | EPI post-layout (pJ) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `soc` | 2,458 | 1,604 | 1.532 | 0.653 | 0.3060 | 0.0075 | 4.69 | 4.69 | 0.5800 | 0.0179 | 0.0143 | 8.89 |
| `dma` | 12,539 | 8,963 | 1.399 | 0.715 | 0.3826 | 0.0480 | 5.35 | 5.35 | 0.7541 | 0.0195 | 0.0946 | 10.55 |
| `i2c` | 1,503 | 1,066 | 1.410 | 0.709 | 0.3214 | 0.0048 | 4.53 | 4.53 | 0.6161 | 0.0185 | 0.0093 | 8.69 |
| `spi_pwm` | 2,606 | 1,934 | 1.347 | 0.742 | 0.3584 | 0.0093 | 4.83 | 4.83 | 0.6919 | 0.0186 | 0.0180 | 9.32 |
| `soc_fw_rv32im` | 247,980 | 217,079 | 1.142 | 0.875 | 0.4776 | 1.1844 | 5.46 | 5.46 | 0.9647 | 0.0189 | 2.3923 | 11.02 |
| `coremark_rv32im` | 1,040,707 | 922,375 | 1.128 | 0.886 | 0.4557 | 4.7425 | 5.14 | 5.14 | 0.9069 | 0.0202 | 9.4384 | 10.23 |
| `dhrystone_rv32im` | 378,275 | 305,018 | 1.240 | 0.806 | 0.4090 | 1.5471 | 5.07 | 5.07 | 0.8071 | 0.0211 | 3.0530 | 10.01 |
| `accel_bench_rv32im` | 162,595 | 117,726 | 1.381 | 0.724 | 0.4245 | 0.6902 | 5.86 | 5.86 | 0.8389 | 0.0198 | 1.3640 | 11.59 |

Recheck:
- EPI = P × CPI / f with f = 100 MHz and CPI = cycles / instret. All 8 testcases give exactly the EPI in `docs/implementation/power_results.md` section 5. The two ways of computing agree because P × (cycles / instret) / f = (P × cycles / f) / instret.
- Example CoreMark: 0.4557 mW × 1.128 / 100 MHz = 5.14 pJ/instruction.
- `appendix/power_soc_pre/summary.md` records the CoreMark energy as 4.7428 µJ, computed from the unrounded power. From 0.4557 mW it gives 4.7425 µJ as in `docs/implementation/power_results.md`. The difference is 0.01% and does not affect EPI.
- The CPI here is for the whole program, including startup and printing the result. The CPI in section 1 (1.094 for CoreMark) covers only the measured region of the benchmark, so it is smaller.
- Energy per cycle of CoreMark: 0.4557 mW / 100 MHz = 4.56 pJ.
- IPC = 1 / CPI = instret / cycles.
- The post-layout columns come from `docs/implementation/power_results.md` section 9 and `appendix/power_soc_post/summary.md`. Rechecking EPI = P × CPI / f with the unrounded power in `summary.md`: all 8 testcases give exactly the EPI and energy of `docs/implementation/power_results.md` section 9, with no deviation. Example CoreMark: 0.9069 mW × 1.128 / 100 MHz = 10.23 pJ/instruction.
- Post-layout power is 1.90 to 2.02 times the pre-layout power, so EPI also grows by the same ratio (CPI is unchanged). Post-layout leakage is 0.0179 to 0.0211 mW, close to pre-layout (0.0173 to 0.0205 mW).
- The post-layout increase comes mainly from combinational logic (56 to 75% of the increase), and the clock tree accounts for 24 to 41%. The post-layout clock tree costs about 0.17 mW in every testcase. The breakdown by group is in `docs/implementation/power_results.md` section 9.1.

Reference power figures, not used for the main table:

| Case | P (mW) | Reason not used |
| --- | ---: | --- |
| Genus, default activity, 10 ns | 0.736 | Default toggle of the tool, 35 to 58% more pessimistic than the SAIF |
| Genus, default activity, 9 ns | 0.817 | As above, 9 ns period |
| Innovus `_p9`, activity 0.2, 9 ns | 3.235 | Toggle 0.2 on every flop and input pin, much higher than reality. Switching accounts for 54% |
| `rv32_core` alone, Genus default, 20 ns | 0.219 | Core only, default activity, different period |

## 5. Performance

RTL `soc_top` at commit `6f02f2b` (12 Nov), before the RTL freeze. GCC 16.1, `-O2`. Cycles and instruction counts in the measured region (`mcycle`, `minstret`).

| Benchmark | Config | CPI | Performance / MHz | At 100 MHz |
| --- | --- | ---: | --- | --- |
| Dhrystone | rv32i, M0W1 | 1.143 | 0.881 DMIPS/MHz | 88.1 DMIPS |
| Dhrystone | rv32im, M1W1 | 1.206 | **0.882 DMIPS/MHz** | 88.2 DMIPS |
| CoreMark | rv32i, M0W1 | 1.105 | 1.260 CoreMark/MHz | 126 |
| CoreMark | rv32im, M1W1 | 1.094 | **3.210 CoreMark/MHz** | 321 |

- The main SoC configuration is rv32im (`ENABLE_M=1`), which is also the configuration used for power measurement.
- CoreMark runs only 3 iterations, so it is not an official CoreMark score (`docs/evaluation/benchmarks.md`, Measurement limits).
- The 16 × 16 accelerator is 1.61 times faster than software (rv32im) and 23.12 times faster (rv32i), poll version.

## 6. Measurement conditions

| Figure | Tool | Corner | Period | Activity | Note |
| --- | --- | --- | --- | --- | --- |
| Area after synthesis | Genus 21.10 | slow 0.9 V 125 °C | 9 ns | - | Wireload enclosed, no wires yet |
| Area, density after layout | Innovus 21.19 | - | 9 ns | - | Layout `_p9` after ECO, fillers not counted |
| F_max after synthesis | Genus 21.10 | slow | Sweep 20 to 4 ns | - | Macros have only a typical `.lib` |
| Signoff, F_max after layout | Tempus 23.14 | slow and fast, RC typical | 10 ns (sweep 9 to 8 ns) | - | 4 views, propagated clock |
| Power, EPI | Genus 21.1 | slow 0.9 V 125 °C | 10 ns | SAIF from zero-delay GLS | Pre-layout, the PDK has no typical `.lib` |
| Power, EPI post-layout | Innovus 21.19 | slow, RC typical | SAIF 10 ns, SDC 9 ns | Pre-layout SAIF | `route_eco`, post-ECO SPEF |
| Power post-layout, fast corner | Innovus 21.19 | fast (`fast_vdd1v0`, view `av_hold`), 1.1 V rail, RC typical | SAIF 10 ns, SDC 9 ns | Pre-layout SAIF | `route_eco`, same conditions as the post-layout slow run except the corner |
| CPI, DMIPS, CoreMark | Icarus (RTL) | - | - | - | Cycle counts do not change with frequency, multiply by f to get performance |
| `rv32_core` alone | Genus 21.10 | slow 0.9 V 125 °C | 20 ns | Default | `core.sdc` has the SRAM macro delays |

All figures are at 0.9 V: the header of the Genus report records `PVT_0P9V_125C` and the Innovus report records a VDD rail of 0.9 V. The library name `slow_vdd1v0` is only a file name, and the slow corner of this library runs at 0.9 V. `docs/implementation/power_results.md` was corrected from 1.0 V to 0.9 V on 26 Nov.

Only the fast corner row runs at 1.1 V. The title of `appendix/power_soc_post_fast/summary.md` says "slow corner" because the script hard-codes it. The per-testcase reports record view `av_hold`, library `fast_vdd1v0`, rail 1.1 V. Fast corner power is about 1.5 times the slow corner, close to (1.1 / 0.9)² ≈ 1.49 (calculated).

## 7. Updated on 26 Nov

| Figure | Before update | After update (26 Nov) | Source |
| --- | --- | --- | --- |
| Standard cells after layout, GE, density | 71,800 µm², 69.98 kGE, 63.7% (`_p9`) | Unchanged on the final `route_trim` layout, because the design rule signoff only fixes `VSS` and the netlist is unchanged | `docs/implementation/place_and_route.md` section 8 |
| 100 MHz signoff, post-layout F_max | +0.977 ns, about 110.8 MHz | Timing signoff on `route_trim`: setup +0.977, hold +0.020, recovery +7.434, removal +0.023 ns. F_max unchanged | `docs/implementation/timing_results.md` section 6, `appendix/sta_soc_p9_trim/` |
| Power, EPI per testcase | 0.306 to 0.478 mW, 4.53 to 5.86 pJ (pre-layout) | Post-layout 0.580 to 0.965 mW, 8.69 to 11.59 pJ | Section 4, `docs/implementation/power_results.md` section 9 |
| Static power (leakage) | 0.0173 to 0.0205 mW (pre-layout) | 0.0179 to 0.0211 mW (post-layout) | `appendix/power_soc_post/summary.md` |
| IPC | Not recorded | IPC = 1/CPI, added to sections 1 and 4 | Sections 1 and 4 |
| Clock tree power | Recorded as not separated | About 0.17 mW, 18 to 28% of the total, read from the `Group` table of the Innovus report | `docs/implementation/power_results.md` section 9.1 |

Figures unchanged in this update (RTL frozen 15 Nov, netlist unchanged): area and GE after synthesis, F_max after synthesis, CPI, DMIPS/MHz, CoreMark/MHz, the `rv32_core` figures, the clock gating comparison.

Remaining limits:
- SRAM power may be lower than in reality. The dynamic part of all 8 macros is only 0.017 to 0.021 mW (about 0.2 pJ per cycle). This figure comes from the course-provided `sram_2k_macro.lib` and could not be verified (`docs/implementation/power_results.md` section 9.1).
- The post-layout power run uses `route_eco`, not `route_trim`. The SPEF of the final layout changes the total capacitance on only 2 of 27,329 nets (at most 0.049%), so it was not rerun.
- Power has a slow corner and a fast corner (RC typical). There is no typical corner because the PDK has no typical `.lib`.

### Mapping to the PPA bonus items of the requirements

| PPA item | Metric | Available figure | Source |
| --- | --- | --- | --- |
| Performance | F_max | About 200 MHz after synthesis, about 110.8 MHz after layout, 100 MHz signoff | Sections 1 and 3, `docs/implementation/timing_results.md` sections 4 and 6 |
| Performance | CPI, IPC | Measured region: CPI 1.094 and IPC 0.914 (CoreMark), CPI 1.206 and IPC 0.829 (Dhrystone). Whole program: CPI 1.128 to 1.532 | Sections 1, 4, 5, `docs/evaluation/benchmarks.md` |
| Power | Dynamic by toggle rate 0.1 | Innovus on `route_trim`: total 1.182 mW (internal 0.628 mW, switching 0.542 mW, leakage 0.0114 mW). The old figure of 1.975 mW from `route_eco` does not match the load line and is not used (see `docs/implementation/ir_drop.md` section 7) | `docs/implementation/ir_drop.md` section 7, `appendix/ir_drop_trim/act0.1/power_total.txt` |
| Power | Dynamic by toggle rate 0.5 | Innovus on `route_trim`: total 2.567 mW (internal 1.192 mW, switching 1.364 mW, leakage 0.0114 mW) | `docs/implementation/ir_drop.md` section 7, `appendix/ir_drop_trim/act0.5/power_total.txt` |
| Power | Over 8 testcases | 0.306 to 0.478 mW pre-layout, 0.580 to 0.965 mW post-layout | Section 4, `docs/implementation/power_results.md` sections 5 and 9 |
| Power | Static (leakage) | 0.0179 to 0.0211 mW post-layout | Section 4, `appendix/power_soc_post/summary.md` |
| Power | EPI | 4.53 to 5.86 pJ/instruction pre-layout, 8.69 to 11.59 pJ/instruction post-layout | Section 4 |
| Area | Physical area | Core 420 × 420.7 µm, standard cells 71,800 µm², macros 64,000 µm² | Sections 1 and 2, `appendix/pnr_soc_p9/summary/` |
| Area | GE | 58.66 kGE after synthesis, 69.98 kGE after layout | Section 2 |
| Area | Density | 63.7% outside macros | Section 2, `docs/implementation/place_and_route.md` section 6 |

## 8. Rerunning the table

`scripts/ppa_table.py` reads the reports in `appendix/` and runs on a local machine without EDA tools:

```sh
python3 scripts/ppa_table.py \
  --genus core=appendix/core_signoff/synthesis \
  --genus soc9=appendix/synth_soc_e60437a \
  --genus cg0=appendix/synth_soc_cg0_p9 \
  --innovus p9=appendix/pnr_soc_p9 \
  --saif appendix/power_soc_pre/summary.md \
  --instret soc=1604 --instret dma=8963 --instret i2c=1066 --instret spi_pwm=1934 \
  --instret soc_fw_rv32im=217079 --instret coremark_rv32im=922375 \
  --instret dhrystone_rv32im=305018 --instret accel_bench_rv32im=117726
```

The first table is area, GE, slack and tool power per run. The second table is power and EPI per testcase (section 4). The script separates the macro area from the standard cells, takes the period of each run, and takes the Innovus timing from `eco/` if present.

The F_max column of the script is 1 / (period − slack) and is only an estimate. The official F_max comes from the period sweep (section 3). The power column of the script is the default tool activity, not the SAIF figures.

Post-layout power results exist (26 Nov). The script has not been rerun with the post-layout figures. The post-layout figures in sections 4 and 7 are taken directly from `appendix/power_soc_post/summary.md`. `appendix/power_soc_post/summary.md` has no `SAIF` column like the pre-layout table, so `--saif` cannot read this file yet.

## 9. Additional figures on the final layout (27 Nov)

Source: `appendix/layout_trim_stats/`. Innovus 21.19 opens `route_trim.enc` in read-only mode and does not modify the layout.

### 9.1. Wires and vias

Total wire length 548,172 µm, about 548 mm (`wire.rpt`). Total via count 194,982.

| Layer | Wire length (µm) | Via to upper layer | Via count |
| --- | ---: | --- | ---: |
| Metal1 | 21,521.56 | Via1 | 93,067 |
| Metal2 | 121,418.61 | Via2 | 69,554 |
| Metal3 | 161,500.73 | Via3 | 22,614 |
| Metal4 | 116,040.69 | Via4 | 7,245 |
| Metal5 | 78,769.92 | Via5 | 1,972 |
| Metal6 | 31,943.80 | Via6 | 485 |
| Metal7 | 15,889.12 | Via7 | 45 |
| Metal8 | 1,087.82 | Via8 | 0 |
| **Total** | **548,172.25** | | **194,982** |

Metal9 to Metal11 have no wires. Metal3 is the longest (about 29% of the total).

### 9.2. Slack distribution of the 6000 worst endpoints

Taken from `hold_end.rpt` and `setup_end.rpt` (`report_timing -max_paths 6000 -nworst 1 -path_type end_slack_only`).

| | Hold (`av_hold`) | Setup (`av_setup`, PnR SDC 9 ns) |
| --- | --- | --- |
| Smallest slack | +0.020 ns | −0.047 ns (`u_core_if_pc_q_reg[14]/D`) |
| Median | 0.086 ns | 6.254 ns |
| Largest of 6000 | 0.190 ns | 7.822 ns |
| Negative endpoints | 0 | 15 (12 at `if_pc_q`, 3 at the multiplier) |

- The smallest hold is +0.020 ns with no negative endpoint, matching the signoff.
- Setup is measured against the PnR SDC of 9 ns, not the signoff period. The worst −0.047 ns gives a minimum period of about 9.05 ns (about 110.5 MHz), close to the Tempus F_max of 110.8 MHz (section 3).
- The Tempus signoff at 10 ns is still +0.977 ns. The Innovus 9 ns figure is only for looking at the F_max margin.

### 9.3. Cell count per block

Total 25,616 cells (`gates.rpt`). Counted by instance name prefix because the netlist is flattened (`module_cells.txt`, prefix list in `cell_prefixes.txt`).

| Block | Color in figure | Cell count | Share |
| --- | --- | ---: | ---: |
| Core | red | 5,721 | 22.3% |
| Accelerator | blue | 3,849 | 15.0% |
| DMA | orange | 669 | 2.6% |
| Peripherals | green | 1,058 | 4.1% |
| Bus/APB | purple | 108 | 0.4% |
| Boot ROM | yellow | 662 | 2.6% |
| Buffers inserted by Innovus (`FE_*`, `CTS_*`) | gray (figure 1), blue (figure 2) | 5,411 | 21.1% |
| Cannot be assigned to a block by name | gray | 8,138 | 31.8% |
| **Total** | | **25,616** | |

The unassigned part is cells whose names carry no block prefix (calculated = 25,616 − 17,478).

### 9.4. Figures

- `docs/figures/soc_top_modules.png`: cells colored by block, wires hidden. Red is the core, blue is the accelerator, orange is the DMA, green is the peripherals, purple is the bus/APB, yellow is the boot ROM, gray is buffers and other cells.
- `docs/figures/soc_top_modules_buf.png`: as above, with the `FE_*` and `CTS_*` buffers colored blue. Size 2000 × 1800 px.

## 10. V2-F frequency survey (13 Dec)

Same frozen RTL `31de447`, 3-stage core, standard library. The goal is to find the shortest period at which the layout can still be signed off. Conclusion (14 Dec): keep V2-13 and do not replace it with any of the six V2-F variants (section 10.2). The submission version since 14 Dec is V2-13 ECO, that is V2-13 with `max_tran` fixed.

The signoff frequency of V2-13 is **147 MHz** (period 6.8 ns, 147.06 MHz). Tempus 4 views, setup and hold positive in every view:

| Period | Setup / hold uncertainty (ns) | Setup (ns) | Hold (ns) | Note |
| --- | --- | ---: | ---: | --- |
| **6.8 ns** | 0.15 / 0.08 (SDC, `base`) | **+0.021** | **+0.011** | Signoff, 14 Dec |
| 6.8 ns | 0.05 / 0.03 (`unc`) | +0.121 | +0.061 | Jitter only |
| 6.667 ns | 0.15 / 0.08 (SDC, `base`) | −0.112 | +0.011 | Historical, PnR period (10 Dec) |

Reports are in `appendix/sta_soc_v2_12_p68/` (6.8 ns) and `appendix/sta_soc_v2_12/` (6.667 ns).

### V2-13 ECO max_tran (14 Dec)

**Status: submission version since 14 Dec.** This ECO fixes the 5 `max_tran` nets of V2-13 by upgrading the driver from X1 to X2: two `AOI22` cells (ALU and multiplier), one `DFFRHQ` (DMA), one `NAND2BX1` and one `NAND3X1` (boot ROM). The logic and the floorplan are unchanged, and only the local wires are rerouted with `ecoRoute`.

| Item | V2-13 | V2-13 ECO |
| --- | ---: | ---: |
| `max_tran` (Innovus) | 5 nets, −0.109 ns | **0** |
| Tempus 6.8 ns `base`, setup / hold (ns) | +0.021 / +0.011 | +0.022 / +0.012 |
| Tempus 6.8 ns `unc`, setup / hold (ns) | +0.121 / +0.061 | +0.122 / +0.062 |
| Tempus 6.667 ns `base`, setup / hold (ns) | −0.112 / +0.011 | −0.111 / +0.012 |
| Tempus 6.667 ns `unc`, setup / hold (ns) | −0.012 / +0.061 | −0.011 / +0.062 |
| Std cell (µm²) | 82,852 | 82,859 |
| Pegasus DRC (`VIAk`) | 57 | 57 |
| Pegasus antenna | 27 | 27 |
| Innovus antenna | 0 | 0 |
| LVS | MATCH | MATCH |
| LEC g2g against Genus V2-12 netlist | PASS, 4206 DFF Equivalent | PASS, 4206 DFF Equivalent |
| Static IR, activity 0.1 (mV) | 1.47 | 1.47 |
| GLS with SDF, max / min | 82/82, 82/82 | 82/82, 82/82 |
| CoreMark, SAIF with SDF (mW / µJ / pJ per instruction) | 1.329 / 13.832 / 15.00 | 1.333 / 13.875 / 15.04 |
| Dhrystone, SAIF with SDF (mW / µJ / pJ per instruction) | 1.179 / 4.461 / 14.63 | 1.175 / 4.447 / 14.58 |
| `accel_bench`, SAIF with SDF (mW / µJ) | not measured | 1.241 / 2.317 |

- The ECO does not change antenna. The figure 0 is from `verifyProcessAntenna` in Innovus, and V2-13 is also 0. Pegasus uses the full rule deck so it counts 27 in both builds, with the same number of errors per rule (`ANT.4.M3` to `ANT.4.M7`).
- The largest IR drop is on Metal1, with a lowest voltage of 0.8985 V. The tool summary line rounds it to 0.899 V.
- GLS uses the Stratus model, clock 10 ns, SDF exported from the layout after ECO. Max corner 82/82 PASS, min corner 82/82 PASS, 0 timing violations after reset release. The benchmark run that records the SAIF is 3/3 PASS (CoreMark, Dhrystone, `accel_bench`).
- Power is measured with `MEAS_PERIOD=10`. Against V2-13, CoreMark rises 0.31% and Dhrystone falls 0.33%.
- Dynamic IR has not been rerun on the ECO build. The figures 17.9 and 20.4 mV (`docs/implementation/ir_drop.md` section 11) are for V2-13.
- Reports are in `appendix/v2_13_eco/`, with GLS and power in `gls_power/`.

Conclusion: the V2-13 ECO build (`max_tran` 0) meets signoff like V2-13 and is better in `max_tran`, so it has been the submission version since 14 Dec. Antenna 27 and DRC `VIAk` 57 are unchanged.

On the night of 14 Dec, 3 options were run: Pegasus error fix (`v212eco2`), `opt52` hold fix (`opt52fix`) and a two-core layout (`v2c2fix`). `opt52fix` failed in ECO round 1 because of a script error, final Innovus setup −1.593 ns, hold −0.148 ns, `max_tran` 43, Tempus not run. `v2c2fix` failed, setup −37 ns and `max_tran` 2176, a wrong constraint is suspected. The figures are from a 16 Dec report and are not yet in `appendix/`.

### 10.1. Synthesis

The main V2 netlist has 4276 flops and 142 ICGs. Genus WNS by period:

| Script | 4.8 ns | 4.7 ns | 4.6 ns |
| --- | ---: | ---: | ---: |
| `synth_soc.tcl` (effort medium) | 0 | −69 ps | −168 ps |
| `synth_soc_opt.tcl` (effort high) | - | - | 0 |

`synth_soc_opt.tcl` differs from the original in three places: the three effort levels are set to `high`, the I2R, R2O, R2R, I2O path groups are added before `syn_generic`, and `syn_opt -incremental` is added. RTL and SDC are unchanged.

### 10.2. Layout

- `opt46` with the default core of 405 × 405 µm (directory `_dense`): density 95.19% by `checkPlace` (`appendix/v2f_survey/opt46_dense/pnr/placement_check.rpt`), setup −2.777 ns. The core is too tight, dropped.
- The six variants run further all use a 450 × 450 µm core (`CORE_W=450 CORE_H=450`). `p48` and `p52` use the original `synth_soc.tcl` (effort medium), `opt46`, `opt48`, `opt50` and `opt52` use `synth_soc_opt.tcl`. The two digits are the Genus period.

| Variant | Genus | Target period (ns) | Innovus setup / hold (ns) | Tempus `base` setup / hold (ns) | Estimated f (MHz) | Std cell (µm²), against V2-13 | GLS max / min | Pegasus DRC / antenna | LVS | LEC g2g | CoreMark (mW / EPI pJ) | EDP (pJ·ns) |
| --- | --- | ---: | --- | --- | ---: | --- | --- | --- | --- | --- | --- | ---: |
| **V2-13** (reference) | orig | 6.667 | −0.143 / +0.007 | −0.112 / +0.011, at 6.8 ns **+0.021 / +0.011** | 147.5, signoff **147.1** | 82,852 | 82/82, 82/82 | 57 / 27 | MATCH | 0 non-eq | 1.329 / 15.0 | **115** |
| `p48` | orig | 4.8 | −1.818 / −0.231 | −1.776 / −0.530 | 152.1 | 109,627 (+32.3%) | bench 3/3, min not run | 51 / 43 | MATCH | 0 non-eq | 1.909 / 21.5 | 160 |
| `p52` | orig | 5.2 | −0.635 / −0.096 | −0.537 / −0.092 | 174.3 | 106,145 (+28.1%) | 81/82, 81/82 | 52 / 39 | MATCH | 0 non-eq | 1.835 / 20.7 | 134 |
| `opt46` | opt | 4.6 | −1.581 / −0.229 | −1.501 / −0.530 | 163.9 | 113,297 (+36.7%) | bench FAIL, min not run | TBD | TBD | TBD | TBD | TBD |
| `opt48` | opt | 4.8 | −1.913 / −0.198 | −1.898 / −0.418 | 149.3 | 106,562 (+28.6%) | bench 3/3, min not run | 74 / 67 | MATCH | 0 non-eq | 1.798 / 20.3 | 153 |
| `opt50` | opt | 5.0 | −1.584 / −0.147 | −1.558 / −0.250 | 152.5 | 107,146 (+29.3%) | bench 3/3, min not run | 62 / 43 | MATCH | 0 non-eq | 1.720 / 19.4 | 144 |
| `opt52` | opt | 5.2 | −0.667 / −0.133 | −0.620 / −0.175 | 171.8 | 104,819 (+26.5%) | 82/82, 82/82 | 55 / 44 | MATCH | 0 non-eq | 1.656 / 18.7 | 123 |

How to read the table:
- Genus "orig" is `synth_soc.tcl`, "opt" is `synth_soc_opt.tcl`. Genus reports WNS 0 for all seven variants.
- Estimated f = 1 / (target period − Tempus `base` setup). This considers setup only, not hold, so for the six V2-F variants it is not a signoff frequency.
- Tempus `base` runs 4 views with the uncertainty of `soc.sdc`. With uncertainty reduced to jitter only (`unc`), setup improves by 0.10 ns and hold by 0.05 ns, and the hold of all six variants is still negative.
- The script `pick2.sh` ranks the variants by the Innovus post-route slack (V2-13 is −0.143 ns by Innovus). That figure is only used to pick variants, and the f in the table is computed from Tempus.
- The six V2-F variants use a core of 202,464 µm² and macros of 64,000 µm². Density outside macros ranges from 75.7% (`opt52`) to 81.8% (`opt46`), and V2-13 is 73.5%.
- Innovus after route has 0 antenna in all six variants and 0 DRC in five of them (`p48`, `opt50` after ECO). `opt46` still has 1 spacing error after ECO. The Pegasus column is the full rule deck count. All Pegasus DRC belong to the `VIAk` rule group, same as V2-13.
- LEC of the RTL against the Genus netlist of five variants was run: 0 non-equivalent, 115 abort, the same as V2-12.
- GLS `bench` is CoreMark, Dhrystone and `accel_bench` at the max corner. `p52` fails `spi_pwm` at both corners (`docs/implementation/gate_level_simulation.md` section 10.2). `opt46` times out at 2,000,000 cycles with both CoreMark and Dhrystone and has timing violations, then the job chain was cut at the 8-hour limit (rc=124), so there is no power, Pegasus or LEC.
- CoreMark is post-layout power with the SAIF of GLS with SDF, clock 10 ns (`docs/implementation/power_results.md` section 10). EDP = EPI × CPI × period, with the period taken from the estimated f, and for V2-13 taken as 6.8 ns.
- Static IR (activity 0.1): `p52` and `opt52` drop about 2 mV, V2-13 is 1.47 mV.
- Reports are in `appendix/v2f_survey/<variant>/`.

**Conclusion: keep V2-13.**

- Hold is negative in all six variants. The two fastest variants, `p52` and `opt52`, have an estimated f 17 to 19% higher than V2-13, but the Tempus hold is −0.09 and −0.18 ns. The other four are worse, from −0.25 to −0.53 ns. Innovus reports −0.10 to −0.23 ns. Hold does not depend on the period, so lowering the frequency does not fix it. Signoff would require a hold ECO.
- Standard cell area is 27 to 37% larger. The CoreMark EPI is 25% higher (`opt52`), 38% (`p52`) and up to 44% (`p48`).
- EDP is worse: `opt52` about 123, `p52` about 134, against 115 pJ·ns for V2-13. The speed gain does not offset the extra energy.

Remarks:
- Genus reports WNS 0 but after route Innovus loses 0.6 to 1.9 ns. At these periods Genus is too optimistic, because the clock is still ideal and there are no real wires. A shorter Genus period does not give a faster layout: the two 5.2 ns variants are faster than every 4.6 to 5.0 ns variant.
- In five variants other than `p52`, the worst Tempus hold is in view `av_hold_slow`. With view `av_hold`, the two tools differ by no more than 4 ps. The worst paths all go to `if_pc_q`, from the BTB `target_q` or from `ex_pc_q`.

### 10.3. Critical paths

Two groups of paths limit the period, both starting from the IMEM macro output:
- IMEM → branch compare → PC select (`if_pc_q`).
- IMEM → multiplier/divider (`p_lo_q`, `p_hi_q` of `rv32_muldiv`).

These are also the critical path groups of V2-13 (`docs/implementation/timing_results.md` section 10.7). They cannot be relaxed with the SDC, the reason is in `report/core_qa.md` question 66.

### 10.4. Instruction count, EPI and EDP

Cycle and instruction counts come from RTL simulation with the hex set of 09 Dec, configuration M1W1:

| Testcase | Cycles | Instructions | CPI |
| --- | ---: | ---: | ---: |
| `coremark_rv32im` | 1,040,708 | 922,375 | 1.128 |
| `dhrystone_rv32im` | 378,276 | 305,018 | 1.240 |
| `accel_bench_rv32im` | 186,673 | 133,787 | 1.395 |

EPI (pJ/instruction) = P (mW) × 10 ns × cycles / instructions. 10 ns is the clock period of the GLS that recorded the SAIF, not the signoff period of the layout.

Power and EPI of V2-13 (layout `_v2_12`, slow corner, measurement clock 10 ns). The official figures use the SAIF of GLS with SDF. The zero-delay figures are for reference only:

| Testcase | SAIF | P (mW) | Energy (µJ) | EPI (pJ/instruction) |
| --- | --- | ---: | ---: | ---: |
| `coremark_rv32im` | **With SDF** | **1.329** | 13.832 | **15.0** |
| `dhrystone_rv32im` | **With SDF** | **1.179** | 4.461 | **14.6** |
| `coremark_rv32im` | Zero delay | 1.041 | 10.834 | 11.7 |
| `dhrystone_rv32im` | Zero delay | 0.925 | 3.499 | 11.5 |

EPI is measured at 10 ns. Leakage is only 1.5% (0.0204 mW), so at the signoff period of 6.8 ns the CoreMark EPI is almost unchanged, about 14.9 pJ (calculated).

EDP (pJ·ns) = EPI × CPI × signoff period, computed for CoreMark, CPI 1.1283. V2-13 at 6.8 ns is 7.67 ns/instruction:

| Variant | Signoff period (ns) | SAIF | EPI (pJ) | EDP (pJ·ns) |
| --- | ---: | --- | ---: | ---: |
| V2-13 | 6.8 | Zero delay | 11.75 | 90.1 |
| V2-13 | 6.8 | With SDF | 15.0 | **115** |

- Reports are in `appendix/power_soc_v2_12/`.
