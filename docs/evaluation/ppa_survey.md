# V2 PPA survey

Collects every `soc_top` run point into one table to choose the design point for G2 (11 Dec). Numbers come from reports in `appendix/`, with no tool re-run. Dated 04 Dec. Rows 16 to 20 were added on 09 Dec, row 21 on 11 Dec, rows 22 to 28 on 15 Dec, row 29 on 18 Dec.

## 1. Measurement conditions

- Synthesis: Genus 21.10, slow corner (0.9 V, 125 °C), clock gating on, `soc.sdc` with the period of each row.
- Standard cells = Genus area minus the 64,000 µm² of the 8 SRAM macros. kGE = standard cells / 1.026 µm² (NAND2X1, `docs/evaluation/ppa_results.md` section 2).
- Synthesis power is Genus vectorless (default toggle), used only for relative comparison between rows. The per-testcase power of V1 is in `docs/implementation/power_results.md`.
- Performance = f × CoreMark/MHz on `soc_top` (rv32im): 3-stage core 3.210, 5-stage core 2.725 (`docs/evaluation/benchmarks.md`). This is the CoreMark/s the chip would reach if it ran at exactly the frequency of that row.
- Two RTL versions: **V1** is the tag `v1-signoff` (4068 flops). **main** is the 03 Dec RTL with CRC32, GPIO interrupt and SPI added (4193 flops with the 3-stage core, 5674 with the 5-stage core). No SYSCTRL and no second core yet. **freeze** is commit `31de447` (RTL freeze of 07 Dec, default configuration, 4276 flops with one core, 6,589 flops with two cores).

## 2. Survey table

A negative WNS means timing failed at that period.

| # | Step | RTL | Core | Library | Period (ns) | f (MHz) | WNS | Standard cells (µm²) | kGE | Tool power (mW) | µW/MHz | CoreMark/s | Report |
| --- | --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | Synthesis | V1 | 3-stage | Standard, CG=0 | 9.0 | 111 | +1.6 ps | 66,337 | 64.7 | 2.062 | 18.6 | 357 | `synth_soc_cg0_p9/` |
| 2 | Synthesis | V1 | 3-stage | Standard | 9.0 | 111 | +0.7 ps | 60,187 | 58.7 | 0.817 | 7.4 | 357 | `synth_soc_e60437a/` (official V1 netlist) |
| 3 | Synthesis | V1 | 3-stage | Standard | 6.667 | 150 | +0.2 ps | 61,363 | 59.8 | 1.066 | 7.1 | 482 | `synth_soc_v2_sweep/p6.667/` |
| 4 | Synthesis | V1 | 3-stage | Standard | 5.5 | 182 | +0.2 ps | 62,807 | 61.2 | 1.207 | 6.6 | 584 | `synth_soc_v2_sweep/p5.5/` |
| 5 | Synthesis | V1 | 3-stage | Standard | 5.0 | 200 | 0.0 | 65,698 | 64.0 | 1.353 | 6.8 | 642 | `synth_soc_v2_sweep/p5/` |
| 6 | Synthesis | main | 3-stage | Standard | 5.8 | 172 | 0.0 | 64,427 | 62.8 | 1.212 | 7.0 | 553 | `synth_soc_v2_c3_p5p8/` |
| 7 | Synthesis | main | 3-stage | Standard | 4.5 | 222 | **-295 ps** | 72,272 | 70.4 | 1.875 | 8.4 | (failed) | `synth_soc_v2_core_compare/core3_p4.5/` |
| 8 | Synthesis | main | 3-stage | LVT | 4.5 | 222 | 0.0 | 63,659 | 62.0 | 1.610 | 7.2 | 713 | `synth_soc_v2_lvt/c3_p4p5/` |
| 9 | Synthesis | main | 3-stage | LVT | 4.0 | 250 | 0.0 | 64,847 | 63.2 | 1.785 | 7.1 | 803 | `synth_soc_v2_lvt/c3_p4p0/` |
| 10 | Synthesis | main | 3-stage | LVT | 3.6 | 278 | -5 ps | 67,533 | 65.8 | 1.989 | 7.2 | (about 889 at 3.61 ns) | `synth_soc_v2_lvt/c3_p3p6/` |
| 11 | Synthesis | main | 5-stage | Standard | 4.5 | 222 | 0.0 | 82,690 | 80.6 | 2.770 | 12.5 | 606 | `synth_soc_v2_core_compare/core5_p4.5/` |
| 12 | Synthesis | main | 5-stage | Standard | 4.0 | 250 | **-549 ps** | 84,243 | 82.1 | 2.981 | 11.9 | (failed) | `synth_soc_v2_core_compare/core5_p4/` |
| 13 | Synthesis | main | 5-stage | LVT | 4.0 | 250 | 0.0 | 75,978 | 74.1 | 2.614 | 10.5 | 681 | `synth_soc_v2_lvt/c5_p4p0/` |
| 14 | **Post-layout** | V1 | 3-stage | Standard | 10 (sign-off) | 100 | +0.977 ns | 71,800 | 70.0 | 3.235 | 29.1 | 321 | `pnr_soc_p9/`, `sta_soc_p9_trim/` |
| 15 | **Post-layout** | V1 | 3-stage | Standard | 6.667 | 150 | -0.038 ns, **+0.062 ns** when uncertainty is jitter only | 78,210 | 76.2 | 4.808 | 32.1 | 482 | `pnr_soc_v2_p6p667/`, `sta_soc_v2_unc/` |
| 16 | Synthesis | freeze | 3-stage | Standard | 6.667 | 150 | +0.1 ps | 64,419 | 62.8 | 1.092 | 7.3 | 482 | `synth_soc_v2_12/` (V2 netlist) |
| 17 | Synthesis | freeze | 3-stage | HVT, `SYN_LEAKAGE=1` | 6.667 | 150 | 0.0 | 69,068 | 67.3 | 0.888 | 5.9 | 482 | `synth_soc_v2_vt/hvt_p6p667/` |
| 18 | Synthesis | freeze | 3-stage | LVT | 6.667 | 150 | +0.4 ps | 62,288 | 60.7 | 1.139 | 7.6 | 482 | `synth_soc_v2_vt/lvt_p6p667/` |
| 19 | **Post-layout** | V1 | 3-stage | Standard | 6.667 | 150 | -0.053 ns, **+0.047 ns** when uncertainty is jitter only | | | | | 482 | `sta_soc_v2_ctrl/` (`_ctrl` layout) |
| 20 | **Post-layout** | freeze | 2 cores, 3-stage (`CORE1=1`) | Standard | 6.667 | 150 | **-0.372 ns** (reaches about 142 MHz) | | | | | | `sta_soc_v2c2/` |
| 21 | **Post-layout** | freeze | 3-stage | Standard | 6.667 | 150 | -0.112 ns (estimated 147.5 MHz), -0.012 ns when uncertainty is jitter only. Sign-off at 6.8 ns (147 MHz): **+0.021 ns** | 82,852 | 80.8 | | | about 472 (at 147 MHz) | `sta_soc_v2_12/`, `sta_soc_v2_12_p68/`, `pnr_soc_v2_12/` (final V2 layout `_v2_12`) |
| 22 | **Post-layout** | freeze | 3-stage | Standard | 6.8 (sign-off) | 147 | **+0.022 ns** | 82,859 | 80.8 | | | 472 | `v2_13_eco/` (V2 ECO `max_tran`) |
| 23 | **Post-layout** | freeze | 3-stage | Standard | 4.8 | 208 | -1.776 ns (estimated 152.1 MHz from setup) | 109,627 | 106.8 | | | (negative hold) | `v2f_survey/p48/` |
| 24 | **Post-layout** | freeze | 3-stage | Standard | 5.2 | 192 | -0.538 ns (estimated 174.3 MHz from setup) | 106,145 | 103.5 | | | (negative hold) | `v2f_survey/p52/` |
| 25 | **Post-layout** | freeze | 3-stage | Standard | 4.6 | 217 | -1.501 ns (estimated 163.9 MHz from setup) | 113,297 | 110.4 | | | (negative hold) | `v2f_survey/opt46/` |
| 26 | **Post-layout** | freeze | 3-stage | Standard | 4.8 | 208 | -1.898 ns (estimated 149.3 MHz from setup) | 106,562 | 103.9 | | | (negative hold) | `v2f_survey/opt48/` |
| 27 | **Post-layout** | freeze | 3-stage | Standard | 5.0 | 200 | -1.558 ns (estimated 152.5 MHz from setup) | 107,146 | 104.4 | | | (negative hold) | `v2f_survey/opt50/` |
| 28 | **Post-layout** | freeze | 3-stage | Standard | 5.2 | 192 | -0.620 ns (estimated 171.8 MHz from setup) | 104,819 | 102.2 | | | (negative hold) | `v2f_survey/opt52/` |
| 29 | **Post-layout** | freeze | 3-stage | Standard | 6.667 (sign-off) | 150 | **+0.022 ns**, hold +0.019 ns | 87,001 | 84.8 | | | 482 | `signoff_s63eco3/` (submitted layout) |

Notes:
- Rows 14 and 15: power is Innovus with default toggle on the layout, µW/MHz computed from the PnR period (9 ns and 6.667 ns). The per-testcase post-layout power of V1 is 0.580 to 0.965 mW (`docs/implementation/power_results.md` section 9). Density outside the macros: 63.7% (row 14) and 69.4% (row 15). Row 15 reaches about 149 MHz with the SDC uncertainty and is clean at 150 MHz with jitter-only uncertainty (`docs/implementation/timing_results.md` section 9.1).
- Row 21: the V2 layout `_v2_12` (run on 10 Dec) on the row 16 netlist. Density outside the macros 73.5%. Standard cells grew 28.6% compared with synthesis (row 16), close to the 27% of rows 3 and 15. Setup is 59 ps worse than the `_ctrl` layout (row 19). Tempus with `soc.sdc` is clean at 6.8 ns (147 MHz, setup +0.021, hold +0.011 ns), which is the sign-off frequency. The 147.5 MHz figure is an estimate from the WNS at 6.667 ns (`docs/implementation/timing_results.md` section 10.7). CoreMark/s is computed at the 147 MHz sign-off frequency.
- Row 22: row 21 after changing 5 driver cells from X1 to X2, `max_tran` from 5 nets down to 0. PnR at 6.667 ns, sign-off at 6.8 ns. This layout still has 57 `VIAk` errors and 27 Pegasus antenna errors and was replaced by row 29 (`docs/implementation/timing_results.md` section 10.8).
- Row 29: the submitted layout `s63eco3`. The netlist was synthesised again at 6.3 ns and placed and routed at 6.667 ns. Pegasus DRC 0, antenna 0, LVS MATCH. Standard cells are 5.0% larger than row 22. Reports in `appendix/signoff_s63eco3/` (`docs/implementation/timing_results.md` section 10.10).
- Rows 23 to 28: six V2 frequency-survey layouts, core 450 × 450 µm. The WNS in the column is Tempus `base` at the Genus and PnR period. Hold is negative in all six (from -0.092 to -0.530 ns), so CoreMark/s is not given (`docs/implementation/timing_results.md` section 10.9).
- Tool power for rows 21 to 28 is left empty. CoreMark power measured with SAIF and SDF is in `docs/evaluation/ppa_results.md` section 10.
- Row 10: 3.6 ns fails by 5 ps, so the ceiling of the 3-stage core with LVT is about 3.61 ns.
- Row 11: the 5-stage core at 4.5 ns has a ceiling of about 4.52 ns (`docs/implementation/timing_results.md` section 8.2).
- LVT raises leakage by about 46% (0.0114 to 0.0166 mW at 4.5 ns), under 1% of the total tool power.
- Rows 16 to 18: same freeze RTL and same 6.667 ns, only the library differs (`docs/implementation/timing_results.md` section 10.5). HVT lowers total tool power by 18.7% but leakage only by 3.8%, because leakage is mostly in the SRAM macros. LVT has no benefit at this period.
- Rows 19 and 20: 4-view Tempus numbers with the `soc.sdc` uncertainty. Post-layout area and power are not recorded because the Innovus reports of these two layouts have not been collected. Row 19 is the `_ctrl` layout with the V1 netlist. Row 20 still has a hold violation of -0.084 ns and is not clean (`docs/implementation/timing_results.md` section 10.4).

## 3. Observations

1. **Clock gating** (rows 1 and 2): at the same period, standard cells shrink 9.3% and tool power drops 60%. All other rows have CG on.
2. **3-stage core, standard library** (rows 2 to 7): area grows slowly up to 5 ns (+9% versus 9 ns), then grows fast and fails at 4.5 ns. µW/MHz is almost constant over 111 to 200 MHz.
3. **LVT** (rows 8 to 10): at 4.5 ns, the area is 12% smaller than the standard library (row 7) and the power 14% lower, because cells do not need to be upsized. The synthesis ceiling reaches about 277 MHz.
4. **5-stage core** (rows 11 to 13): at the same frequency, performance is about 15% lower than the 3-stage core (CoreMark/MHz 2.725 versus 3.210), standard cells are about 14 to 19% larger at the same library and period (row 11 versus 7, row 13 versus 9, `docs/implementation/timing_results.md` section 8.1), and µW/MHz is about 50% higher. No 5-stage row lies on the Pareto front.
5. **From synthesis to layout** (rows 3 and 15): same RTL and period, standard cells grow 27% (clock tree, hold-fix buffers and DRV fixes), and the achievable period loses about 40 ps. At 182 MHz PnR does not converge (`docs/implementation/place_and_route.md` section 9).
6. **Pushing frequency with the standard library** (rows 22 to 28): the two fastest layouts are estimated at 172 to 174 MHz, 17 to 19% above the submitted one, but standard cells are 27 to 28% larger, hold is not clean and EDP is worse (123 and 134 versus 115 pJ·ns). The survey layouts were therefore not used. The submitted layout is row 29.

## 4. Pareto front and proposed points for G2

Points that no other point beats in both performance and area (synthesis, 3-stage core): rows 2, 3, 4, 8, 9, 10. The standard library stops at row 5 (200 MHz). The LVT library continues to about 277 MHz with almost no area increase.

| Option | Point | Performance versus V1 sign-off | Condition |
| --- | --- | --- | --- |
| Safe | Row 15, 3-stage core, standard library, 150 MHz | **1.5x** (482 versus 321 CoreMark/s) | The layout already exists. Requires accepting jitter-only uncertainty, or tighter synthesis at about 6.5 ns followed by a new PnR |
| Ambitious | 3-stage core, LVT, synthesis at 4.0 to 4.5 ns, PnR at about 5.0 to 6.0 ns | About 1.7 to 2.0x if the layout reaches 167 to 200 MHz | The flow must be adapted for LVT (mmmc, LEF, GDS map, CDL) and PnR must succeed. Whether LVT is permitted by the course requirements must be confirmed |

Outcome (14 Dec): the safe option was followed, but with the V2 netlist and sign-off against `soc.sdc` at 6.8 ns (row 22). Performance is 472 versus 321 CoreMark/s, about 1.47x V1. The LVT option was not pursued.

Outcome (17 Dec): the netlist was synthesised again at 6.3 ns and the layout `s63eco3` signs off at 6.667 ns (row 29). Performance is about 482 versus 321 CoreMark/s, 1.5x V1.

Both options use the 3-stage core, consistent with the decision of 03 Dec. The 5-stage core is kept as analysis material in the report.

## 5. Remaining items

- Post-layout point of the single-core V2 netlist: available (row 21, completed 11 Dec). Tempus at the 6.8 ns sign-off period is available (14 Dec). The Innovus power of this layout is still missing.
- Per-testcase power for V2: CoreMark, Dhrystone and `accel_bench` on the layout are available (completed 14 Dec, `docs/implementation/power_results.md` section 10 and `appendix/v2_13_eco/gls_power/`). Other testcases are not measured.
- Two-core version: synthesised (WNS 0 ps at 6.667 ns) and a `_v2c2` layout exists (row 20); timing needs fixing if it is used.
- Innovus area and power of rows 19 and 20.
- Final submitted layout after the Pegasus fixes: row 29 (completed 18 Dec).
