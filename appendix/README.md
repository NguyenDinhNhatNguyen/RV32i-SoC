# Appendix

Official reports and logs copied from the server for use in the report. One directory per step:

| Directory | Content |
| --- | --- |
| `synth_accel/` | Genus for the accelerator, `cg0` without clock gating and `cg1` with clock gating, with LEC and GLS |
| `synth_accel_v2/` | Genus, LEC and GLS of the self-accumulating accelerator (V2-04, 03 Dec), after flop merging was turned off |
| `power_accel_v2/` | Pre-layout Genus power of the 5 `accel_mode<k>_rv32im` images (V2-04, V2-19, 03 Dec), `docs/evaluation/accelerator_energy.md` |
| `synth_blocks/` | Trial Genus synthesis of each SoC block (STA-02), one directory per block and `summary.txt` |
| `synth_soc/` | Genus for the whole `soc_top` with `soc.sdc`, reports and `summary.txt` (29 Oct) |
| `synth_soc_keepflop/` | Genus `soc_top` keeping every flop for LEC (30 Oct), reset net not yet buffered |
| `synth_soc_sweep/` | Genus period sweep of `soc_top` (STA-03), one `p<ns>` directory per period |
| `sta_soc/` | Pre-layout Tempus of `soc_top` (STA-03): setup, hold, recovery, removal, coverage |
| `synth_soc_reset/`, `sta_soc_reset/` | Genus and Tempus `soc_top` of 31 Oct, buffered reset net |
| `synth_soc_i2c/`, `sta_soc_i2c/` | Genus and Tempus `soc_top` of 12 Nov, with DMA, SPI, PWM, I2C, netlist handed to PnR |
| `synth_soc_sweep_1411/` | Genus period sweep of `soc_top` on 14 Nov on the RTL with DMA, SPI, PWM, I2C (STA-03): 10, 9, 5, 4.5 ns and `summary.md`. `p10`, `p9` also have `post_syn_design_lint.rpt` |
| `synth_soc_cg0_p9/` | Genus `soc_top` without clock gating at 9 ns (STA-04, 14 Nov), to compare with `synth_soc_sweep_1411/p9` |
| `synth_soc_e60437a/`, `sta_soc_e60437a/` | Genus and Tempus of the official STA-04 netlist (14 Nov, RTL `e60437a`): Genus 9 ns, pre-layout Tempus with a 10 ns SDC (`sdc_10`, signoff) and 9 ns (`sdc_9`), with `soc_10ns.sdc` |
| `sta_soc_p9/` | Pre-layout Tempus of 14 Nov (STA-04): 9 ns netlist with 9 ns and 10 ns SDC, 10 ns netlist with 10 ns SDC, combined in `summary.txt` |
| `sta_soc_u70/` | Post-layout Tempus on `pnr/out_soc_u70` (STA-05 trial, 14 Nov), 420 × 420.7 µm core, 20 ns, with `tempus.log` |
| `core_signoff/` | Genus, LEC and GLS for the `rv32_core` core (D-042) |
| `pnr_accel/` | Innovus for the accelerator: per-step timing, DRC, connectivity, antenna, power |
| `pnr_soc/` | Innovus for `soc_top` (PD-04, 12 Nov and 13 Nov), 405 × 405.3 µm core, `slack_summary.txt` and `pd_checks.rpt` |
| `pnr_soc_p9/` | Innovus `soc_top` on the official STA-04 netlist (18 Nov, 420 µm core, 9 ns SDC), `eco/` holds the reports after Phát's ECO |
| `pnr_soc_p9/vssfix/`, `pnr_soc_p9/trim/` | PD-08 (26 Nov): connectivity, DRC and antenna checks after the `VSS` grid fix, final clock tree skew |
| `pnr_soc_p9/eco/scripts/`, `pnr_soc_p9/innovus_p9.log` | ECO scripts of 18 Nov and the Innovus log of the `_p9` run (license lines removed) |
| `pnr_soc_p9_412/`, `pnr_soc_p9_430/` | PD-07 (26 Nov): two other core sizes on the official netlist |
| `power_soc_post/` | PWR-02 (26 Nov): post-layout power of 8 testcases |
| `power_soc_post_fast/` | 27 Nov: post-layout power of 8 testcases at the fast corner (`fast_vdd1v0`, 1.1 V, `route_eco`). The `summary.md` title wrongly says "slow corner", each testcase report correctly says `av_hold` |
| `sta_soc_p9_trim/` | Tempus 4 views at 10 ns on the final layout (26 Nov) |
| `sta_soc_p9_post/` | Post-layout Tempus of `_p9` (after ECO, 18 Nov): `sdc_10` is the 100 MHz signoff, `sdc_9` for comparison, with `tempus.log` |
| `sta_soc_p9_sta05/` | STA-05 on the `_p9` layout (19 Nov): after CTS and after route with 4 views (`VIEWS=cross`), the run before the SDC fix (`route_10_cross_before_fix`), post-layout F_max at 9, 8.5, 8 ns, with the new `soc_10ns.sdc` |
| `synth_picorv32/` | Genus PicoRV32 (`ref/picorv32`, 3 configurations: default, I, IM) with the same flow as the blocks, to compare with `rv32_core` (EVA-02, 19 Nov) |
| `synth_blocks_v2/` | Genus of individual V2 blocks: `sysctrl_apb/` (V2-06, 01 Dec), with `sysctrl_xrun.log` |
| `synth_blocks_e60437a/` | Genus of the `uart_apb`, `spi_apb`, `i2c_apb` blocks on RTL `e60437a` (14 Nov) |
| `pnr_soc_u75/`, `pnr_soc_u70/`, `pnr_soc_u65/` | Innovus `soc_top` at three other core sizes (PD-07, 13 Nov), with `drc_after_eco.rpt` where an ECO fixed DRC |
| `macro_check/` | `sram_2k_macro` macro information read from LEF and `.lib` on the server (29 Oct, 30 Oct) |
| `lec_soc/` | Conformal LEC of `soc_top`: `run2/` (LEC-01, netlist of 12 Nov), `run3/` and `run4_seqfb/` (LEC-02, official netlist of 14 Nov, 20 Nov), `run5_seqeff/` (LEC-02 with `SEQ_EFFORT=high`, 25 Nov), `g2g/` (LEC-03, synthesis netlist against post-layout netlist, 20 Nov). `apb_bridge/` is a block-level LEC (14 Nov) |
| `lec_soc/g2g_lec05/` | LEC-05 (26 Nov): synthesis netlist against the final `route_trim` layout netlist, 4078 Equivalent, `PASS` |
| `pv_signoff_v1/` | Pegasus on the final V1 layout `route_trim` (V2-31, 01 Dec and 02 Dec): `drc/` (32 stacked via violations), `ant/` (23), `drc_obs/` (run with macro OBS, for comparison), `nets/`, `lvs/` (MATCH, black-box macro), `docs/implementation/physical_verification.md` |
| `ir_drop_trim/` | LEC-06 (26 Nov): static VDD IR drop on the final `route_trim` layout, `act0.1/` and `act0.5/`, 0 violations, IR plots and total power |
| `layout_trim_stats/` | 27 Nov: extra data on the final `route_trim` layout (Innovus read-only): wires and vias, slack of 6000 endpoints, area, cell count per block |
| `lint_hal/` | HAL lint of `soc_top` on main `7008da2` (VER-03, 13 Nov): `summary.txt` and `xrun.log` |
| `ver05_regress/` | `make regress` and `make cov-soc` of 17 Nov on `3289802` (VER-05): regression table, per-module coverage, 74 Verilator runs |
| `cov_soc_v2/` | `make cov-soc` of 17 Dec on the V2 RTL (`8e493c4`): per-module coverage, 88 Verilator runs, SVA activation counts, 14 injected faults. `docs/verification/regression.md` |
| `gls_soc/` | `make gls-soc` of 19 Nov on the server (VER-07): Genus STA-04 netlist, Xcelium, zero delay, 71/71 PASS, paths of the 8 macros |
| `gls_soc_sdf/` | `make gls-soc-sdf` of 26 Nov on the server (VER-08): netlist and SDF after the `_p9` ECO, 10 ns, 71/71 PASS, summary of SDF warnings at elaboration |
| `gls_soc_sdf_minmax/` | `make gls-soc-sdf-minmax` of 26 Nov on the server (VER-09): `max/` and `min/` corners, 71/71 PASS each, `tempus_sdf.txt` is the log of the hold SDF write |
| `power_soc_pre/` | Pre-layout Genus power (PWR-01, 26 Nov): one directory per testcase (`power.rpt`, `power_hier.rpt`, `activity.txt`), the `default` case is default toggling, table in `summary.md` |
| `ver06_bench/` | Output of `make bench-core` and `make bench-soc` of 12 Nov (VER-06), run at home in Docker |
| `synth_soc_v2_sweep/` | Genus sweep at 6.667, 5.5 and 5 ns on tag `v1-signoff` (V2-08, 02 Dec), `docs/implementation/timing_results.md` section 7 |
| `synth_soc_v2_core_compare/` | Genus comparison of the 3-stage and 5-stage cores in `soc_top` (V2-12, 03 Dec), `docs/implementation/timing_results.md` section 8 |
| `pnr_soc_v2_p6p667/` | Innovus reports of the old-core 150 MHz layout (V2-09, Nguyên, 02 Dec), `docs/implementation/place_and_route.md` section 9 |
| `sta_soc_v2_p6p667/` | Tempus 4 views on that layout (V2-09, 02 Dec), `docs/implementation/place_and_route.md` section 9 |
| `sta_soc_v2_unc/` | Tempus 4 views on the 150 MHz V2-09 layout with the SDC uncertainty (`base`) and with only post-CTS jitter (`unc`), 03 Dec, `docs/implementation/timing_results.md` section 9.1 |
| `synth_soc_v2_lvt/` | Genus `soc_top` with the LVT library (V2-20, 03 Dec): 3-stage core at 4.5, 4.0 and 3.6 ns, 5-stage core at 4.0 ns, `docs/implementation/timing_results.md` section 9.2 |
| `synth_soc_v2_c3_p5p8/` | Genus `soc_top` 3-stage core at 5.8 ns without LVT (03 Dec), netlist for a 6.0 ns PnR trial |
| `synth_soc_v2_12/` | Genus V2-12 (09 Dec): 3-stage core, 6.667 ns, commit `31de447`, netlist handed to PnR V2-13, `docs/implementation/timing_results.md` section 10.1 |
| `synth_soc_v2_vt/` | Genus V2-12 with HVT (`SYN_LEAKAGE=1`) and LVT at 6.667 ns (V2-20, 09 Dec), `docs/implementation/timing_results.md` section 10.5 |
| `sta_soc_v2_12_pre/` | Pre-layout Tempus 4 views of the V2-12 single-core netlist (`c3`) and Phúc's dual-core netlist (`core1`), 09 Dec, section 10.2 |
| `sta_soc_v2_ctrl/` | Tempus 4 views on the V2-09 `_ctrl` layout with the SDC uncertainty (`base`) and jitter only (`unc`), 09 Dec, section 10.3 |
| `sta_soc_v2c2/` | Tempus 4 views on Phúc's `_v2c2` dual-core layout, 09 Dec, section 10.4 |
| `lec_soc/v2_12/` | LEC of RTL against the V2-12 single-core netlist (09 Dec): 4170 Equivalent, 0 Non-equivalent, 115 Abort in the multiplier/divider and `u_apb`, section 10.6 |
| `gls_soc_v2/` | Zero-delay GLS on the server (09 Dec): V2-12 netlist 79/79 PASS (`c3`), dual-core netlist 85/85 PASS (`core1`), section 10.6 |
| `lec_soc/g2g_v2_12/` | Gate-to-gate LEC V2-10 and V2-13 (10 Dec): V2-12 netlist against the `_v2_12` layout netlist, 4285 Equivalent, 0 Non-eq, 0 Abort, `PASS`, `docs/implementation/equivalence_checking.md` |
| `ir_drop_v2_12/` | Static and vectorless dynamic IR drop V2-10 and V2-13 on the `_v2_12` layout (10 Dec, 6.667 ns): static 1.47 / 3.01 mV, dynamic 17.9 / 20.4 mV, 0 violations, `docs/implementation/ir_drop.md` section 11 |
| `pv_signoff_v2_12/` | Pegasus DRC, antenna and LVS on the final V2 layout `_v2_12` (V2-13, 10 Dec): DRC 57 `VIAk` violations, antenna 27, LVS `MATCH` (213,100 transistors, 8 macros, 72,264 nets), `docs/implementation/physical_verification.md` section 7 |
| `extra_blocks_v2/` | 3 extension blocks `EXTRA=1` (07 Dec to 10 Dec): Genus off and on, area of each run (`genus_area_runs.txt`), GLS 79/79, SAIF-based power, LEC of RTL `main` against the `out_soc_extra_on` netlist (`lec_extra_on/`, 0 Non-equivalent), `docs/evaluation/evaluation.md` section 3.1 |
| `pnr_soc_v2_12/` | Innovus reports of the final V2 layout `_v2_12` (V2-13, run by Phúc on 10 Dec): DRC 0, antenna 0, setup -0.143, hold +0.007, skew 100 ps at the slow corner, max_tran 5 nets, `docs/implementation/timing_results.md` section 10.7 |
| `sta_soc_v2_12/` | Tempus 4 views on the `_v2_12` layout with the SDC uncertainty (`base`, setup -0.112) and jitter only (`unc`, -0.012), 10 Dec, `docs/implementation/timing_results.md` section 10.7 |
| `sta_soc_v2_12_p68/` | Tempus 4 views on the `_v2_12` layout at the 6.8 ns sign-off period (14 Dec): `base` setup +0.021, hold +0.011, `unc` setup +0.121, hold +0.061, `docs/implementation/timing_results.md` section 10.7 |
| `v2_13_eco/` | V2-13 ECO version fixing 5 `max_tran` nets (14 Dec, not the submitted version, which is `signoff_s63eco3/`): Tempus at 6.667 and 6.8 ns (`sta_p6p667/`, `sta_p6p8/`), `pnr/`, `pegasus/`, `lec_g2g/`, `ir/`, ECO log excerpt `eco_log_excerpt.txt`, SDF GLS (max 82/82, min 82/82, benchmarks 3/3) and power with SDF-based SAIF in `gls_power/`, `docs/evaluation/ppa_results.md` section 10 |
| `gls_soc_v2_12_sdf/` | SDF GLS on the `_v2_12` layout with the Stratus model, 10 ns (12 Dec to 14 Dec): `bench/` 2/2, `max/` 82/82, `min/` 82/82 PASS, `docs/implementation/gate_level_simulation.md` section 10 |
| `power_soc_v2_12/` | Post-layout power of `_v2_12` with `MEAS_PERIOD=10` (12 Dec): SDF-based SAIF (`sdf/`, official numbers) and zero delay (`zero_delay/`), `docs/implementation/power_results.md` section 10 |
| `v2f_survey/` | V2-F frequency survey (12 Dec to 14 Dec), one directory per variant: `genus/`, `pnr/`, `sta/`, `gls/`, `power/`, `pegasus/`, `lec_g2g/`, `lec_rtl/`. `p52`, `opt52` also have `ir_gls_run.log` (IR and two-corner GLS). `opt46` lacks power, Pegasus and LEC because the job chain was cut. `opt46_dense` (405 µm core) has only density and slack, `docs/evaluation/ppa_results.md` section 10 |
| `d9/` | D9 dual-core configuration (17 Dec, package based on `1ef79b1`): `make regress` table 20/20 (`summary.txt`), list of 180 `fw-soc` runs and the single-core and dual-core `dual_work` logs. `docs/dual_core.md` |
| `signoff_s63eco3/` | Submitted version `s63eco3` (17 Dec, 150 MHz, netlist resynthesized at 6.3 ns). Tempus 4 views at 6.667 ns with the SDC uncertainty (`sta_p6p667/base/`): setup +0.022, hold +0.019, recovery +4.776, removal +0.032, `max_tran` 0, 142 ICGs with no violation. `pnr/`: Innovus reports, CTS, area, ECO log. `pegasus/`: DRC 0, antenna 0, LVS MATCH. `lec_g2g/` PASS, `lec_rtl/` 115 Abort. `gls_power/`: SDF GLS at 10 ns max and min 82/82, 150 MHz GLS at the max corner (`gls_150mhz_queue.log`) and min corner (`min_150mhz/`) both 82/82, power with SDF-based SAIF at 10 ns and 150 MHz. `ir/`: VDD and VSS IR. `table_1712_comparison.txt`: Nhân's comparison table of the versions. `genus_6p3/`: Genus reports of the 6.3 ns netlist, WNS +0.5 ps, standard cells 64,784 µm². `docs/implementation/timing_results.md` section 10.10 |
| `signoff_s63g/` | Updated one-core version `s63g` (21 Dec, 150 MHz): ECO of `s63eco3`, 4 cells resized to close setup with SI enabled in Tempus. Tempus, Pegasus, LEC, GLS with SDF, IR drop and power reports, summary in its `README.md` |
| `signoff_d9_140/` | Dual-core D9 layout (23 Dec, 140 MHz, 9 SRAM macros): Tempus with SI, Pegasus, LEC, GLS with SDF, IR drop and power reports, summary in its `README.md` |

Only text reports are included. No netlist, SPEF, SDF, database or any GPDK45 file is included.
