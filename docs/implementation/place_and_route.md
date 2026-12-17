# PnR tracking for `soc_top`

PnR task list after the lab sessions of 29-30 Oct. Updated 26 Nov. The floorplan and detailed numbers are in `docs/design/floorplan.md`, how to run is in `docs/implementation/flow_guide.md`.

## 1. Status of each item

| # | Issue | Status | Done or remaining |
| --- | --- | --- | --- |
| 1 | GDS, SPEF and post-PnR netlist of `soc_top` were pushed to the public repo (commit of 29 Oct) | Done 31 Oct | Removed from the repo and from the Git history. `.gitignore` blocks these files in every directory including `appendix/`. See section 2 |
| 2 | The `soc_top` netlist changed after the PnR run of 29 Oct (a version keeping flops for LEC, with a reset-network buffered version coming) | Done 12 Nov | `make synth-soc` was re-run on 31 Oct and 12 Nov (commit `eced27a`, with DMA, SPI, PWM, I2C): flops kept, reset network buffered, 0 `CLKBUFX2` (`docs/implementation/timing_results.md` section 1). `make pnr-soc` ran on the 12 Nov netlist, results in section 4 |
| 3 | `run_all.tcl` did not call `soc_floorplan.tcl`, macros were placed by Innovus itself | Done 31 Oct | `make pnr-soc` runs `run_all.tcl` with `TOP=soc_top` and calls `soc_floorplan.tcl` |
| 4 | 1220 `CLKBUFX2` cells in the PnR netlist | Done 31 Oct | `CLKBUFX2` is marked don't-use right after `init_design`, before any optimisation step. The 11 remaining cells from Genus are gone since 31 Oct, because `CLKBUFX2` is in `DONT_USE_CELLS` of `config.tcl` |
| 5 | `run_all.tcl` was hard-coded to `soc_top`, `make pnr-accel` broken | Done 31 Oct | The block is selected with the variable `TOP`. `make pnr-accel` uses `TOP=accel_wrapper` as before |
| 6 | Hold before CTS: 1081 violating paths, worst −0.147 ns at the CEN pin of the IMEM macro. Removal before layout had only 6 ps margin (Tempus, 31 Oct) | Done 13 Nov | `run_all.tcl` fixes hold after CTS and after route, with margin `holdTargetSlack 0.020` (4 Nov). Run of 12 Nov: hold +0.020 ns (after CTS) and +0.019 ns (after route), removal +0.029 ns (Tempus). Only `slack_summary.txt` shows `n/a` for hold and removal, because Innovus reports these two only in hold mode (error TCLCMD-1045). `slack_reports` in `run_all.tcl` was fixed (it switches to `setAnalysisMode -checkType hold` when measuring hold and removal). Checked on `DBS/route.enc` on 12 Nov: setup −0.027, hold +0.019, recovery +17.869, removal +0.026 ns. Re-ran `make pnr-soc` on 13 Nov (commit `7715481`): `slack_summary.txt` now shows hold +0.020 and removal +0.023 ns after CTS, hold +0.019 and removal +0.028 ns after route |
| 7 | No timing or DRC reports of `soc_top` in the repo. The layout image has 5 white X marks | Done 12 Nov | Reports are in `appendix/pnr_soc/` (commit `7691865`). The 12 Nov image has 12 X marks in a line on the top edge of the IMEM macro ring. They are 12 zero-length VDD Metal7 wire segments (see section 4), not DRC errors |
| 8 | Real logic area 53,408 µm², core computed from the old number | Done 31 Oct | The correct core is 394 × 395 µm at 70% density, enlarged to 397 × 400 µm on 7 Nov with SPI, PWM, then 402 × 404 µm the same day when DMA was enabled, and 405 × 405 µm on 10 Nov when I2C was merged (4 new pins). The 524 × 523 µm core of the 29 Oct run was computed wrongly (the total including macros was entered into `--std-area`) |
| 9 | `appendix/macro_check/sram_2k_macro_20261030.txt` was still on the server | Done 12 Nov | Committed in `7691865`. The macro orientation no longer depends on this file: `soc_floorplan.tcl` reads the signal-pin edge from the LEF itself (31 Oct). The Innovus log prints the VDD/VSS pin layer to check the ring layer |

## 2. Copyrighted files in the repo (31 Oct)

The repo stays public, `.gitignore` was fixed and the PDK-derived files were removed:

- `pnr/out_soc/soc_top.gds`, `soc_top.spef`, `soc_top_pnr.v` were removed from the repo, then from the history with `git filter-repo` (rewriting only the commits from the afternoon of 29 Oct onwards) and `main`, `feat/nhan-core-signoff` were force pushed.
- Commits before 16:04 on 29 Oct keep their hashes. The 19 commits after that have new hashes but keep their content, author, date and message. The commit that contained only those 3 files (`576960e`) no longer exists.
- The repo on GitHub went from about 16 MB to 2 MB.

Anyone who still has an old clone (home machine or server) must run once:

```sh
git fetch origin
git reset --hard origin/main
```

Do not push from an old clone that has not been reset, because that would bring the GDS back to GitHub.

`.gitignore` now blocks in every directory: libraries (`.lib`, `.lef`, `.gds`, `.cdl`...), SPEF, SDF, `*_netlist.v`, `*_pnr.v`, `*_pnr_pg.v`, Innovus databases. These lines are at the end of the file so `!appendix/**` cannot re-open them. Do not use `git add -f` for flow output.

## 3. Tasks for the 12 Nov lab session (completed 13 Nov)

Synthesis, PnR, saving reports and the path for Tempus are all done. Results are in sections 4 and 5. The post-layout Tempus path is in `docs/implementation/flow_guide.md`.

## 4. Results of the 12 Nov run

Netlist `eced27a` (DMA, SPI, PWM, I2C), clock 20 ns, Innovus 21.19, Tempus 23.14.

| Item | Result |
| --- | --- |
| Macros | 8 macros in the right places: DMEM bottom row (R0), IMEM top row (MX) |
| Standard cells | 68,227 µm², density 68.1% outside macros. About 16% more than the 58,843 µm² after synthesis (CTS and hold fixing) |
| Hold | +0.020 ns after CTS, +0.019 ns after route, 0 violating paths |
| Setup | Innovus −0.024 ns (1 path), Tempus +0.007 ns. Genus stops optimising at 20 ns so there is no margin, see `docs/implementation/timing_results.md` section 1 |
| Recovery, removal | Recovery +17.92 ns, removal +0.029 ns (Tempus) |
| CTS | 0 transition violations, skew 0.115 ns (target 0.080 ns) |
| DRC, antenna, PDN | Clean |
| Connectivity | 12 IMPVFC-94 warnings: zero-length VDD Metal7 wires at the start of the VDD strip of the macro ring, top edge. Not present in the 29 Oct run. Fixed in the final check if still present (the `_p9` version is in section 6) (done 26 Nov, section 8). VDD IR drop ran on 20 Nov, drop about 1 to 2 mV (`docs/implementation/ir_drop.md`) |
| Fanout | 190 nets exceed `set_max_fanout 32`: 27 clock nets and 163 other nets (about 61 reset tree nets, 102 data nets). The constraint is kept because Genus needs it to buffer the reset network (`docs/implementation/timing_results.md` section 1). Max_cap 0, max_tran 3 nets (worst −0.069 ns, for example `n_5552`) need fixing |
| Power | 1.261 mW, default activity 0.2, not testcase-based |
| GDS | File written. Warning IMPOGDS-1176: 26 empty cells because of missing map rules, which cells is unknown |

Running Tempus after route must use absolute paths, because the script runs in `sta/run_soc`:

```sh
make sta-soc SPEF=$PWD/pnr/out_soc/soc_top.spef NETLIST=$PWD/pnr/out_soc/soc_top_pnr.v SDC=$PWD/syn/out_soc/soc_top_synth.sdc
```

## 5. Trial runs of three core sizes (13 Nov)

Same netlist `eced27a`, clock 20 ns. Each size is run with `make pnr-soc TAG=<tag> CORE_W=<w> CORE_H=<h>`, results in `pnr/out_soc<tag>/`, reports in `appendix/pnr_soc<tag>/`.

| Core (µm) | Directory | Standard cells (µm²) | Density outside macros | Setup after route | Hold after route | Removal after route | DRC |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 405 × 405.3 | `pnr_soc` | 68,227 | 68.1% | −0.024 | +0.019 | +0.028 | 0 |
| 412 × 413.8 | `pnr_soc_u75` | 68,116 | 64.0% | +0.016 | +0.019 | +0.034 | 1, ECO fixed to 0 |
| 420 × 420.7 | `pnr_soc_u70` | 67,988 | 60.3% | +0.165 | +0.013 | +0.032 | 1, ECO fixed to 0 |
| 430 × 429.2 | `pnr_soc_u65` | 67,978 | 56.4% | +0.190 | +0.017 | +0.029 | 0 |

The timing numbers are from Innovus, in ns. A larger core increases setup, with the biggest jump at 420 µm. The two DRC errors are the same Metal1 `ParallelRunLength` type, the fix is in `docs/implementation/flow_guide.md` section "DRC remaining after route". The official core size is fixed together with the clock period in the timing sign-off step, because setup after route depends on both. If the official version uses `TAG`, the post-route Tempus command changes `pnr/out_soc` to `pnr/out_soc<tag>`.

The four rows in the table above are for the old netlist `eced27a` at 20 ns, kept for comparison.

## 6. Official layout `_p9` (18 Nov)

Official timing sign-off netlist (RTL `e60437a`, Genus 9 ns, `docs/implementation/timing_results.md` section 5), `make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7`, 9 ns SDC written by Genus. Reports are in `appendix/pnr_soc_p9/` (pre-ECO version) and `appendix/pnr_soc_p9/eco/` (after ECO).

| Item | Result |
| --- | --- |
| Core, standard cells | 420 × 420.7 µm, 71,800 µm², density 63.7% outside macros. 0 `BUFX2`, 0 `CLKBUFX2`, 8 macros |
| CTS | Skew 0.112 ns (target 0.080 ns) |
| Innovus timing before ECO | Setup after route -0.043 ns at 9 ns, hold +0.020, recovery +6.355, removal +0.025 |
| DRC | 5 errors after route, `fix_drc_boxes` reduces to 1 (Metal1 `ParallelRunLength` between `FE_OFN1608_inc_u_core_u_csr_add_258_50_n_29` and `n_9957`), ECO reduces to 0 |
| max_tran | 1 net (2 points, worst -0.025 ns, for example `n_5414`) before ECO, 0 after ECO |
| After ECO (Innovus, 9 ns) | Setup -0.047, hold +0.020, max_cap 0, max_tran 0, antenna clean |
| Connectivity | 19 messages, present before ECO (the pre-ECO version and the post-ECO version are the same). 2 `VSS` gaps (IMPVFC-200) at the power ring corner, (8.5, 8.5) and (21.6, 327.5). 17 zero-length `VSS` Metal7 wires (IMPVFC-94) at the macro ring edge, y = 328.26 and 418.26, the same type as the 12 `VDD` segments of 12 Nov. Fixed in the final check (section 8) |
| Fanout | 134 nets exceed `set_max_fanout 32`, as in earlier runs |
| Power | 3.235 mW (Innovus, default activity, 9 ns) |
| Tempus sign-off 10 ns | Setup +0.977, hold +0.020, recovery +7.434, removal +0.023 (`docs/implementation/timing_results.md` section 6), 100 MHz chosen |

ECO (18 Nov, scripts `eco_p9.tcl` and `eco_out_p9.tcl` in `appendix/pnr_soc_p9/eco/scripts/`):

1. Restore `DBS/route_drcfix.enc`, remove fillers, `optDesign -postRoute -drv` for max_tran.
2. `editDelete -net n_9957` then `ecoRoute`. Innovus 21.19 has no `deleteRoute`, typing this command makes Innovus guess `deleteRouteBlk` and report an error.
3. Re-insert fillers, save `DBS/route_eco.enc`, check DRC, connectivity, antenna, `timeDesign` setup and hold.
4. Re-export the netlist, PG netlist, SPEF, SDF, GDS into `pnr/out_soc_p9/` with exactly the commands of `run_all.tcl`. The original pre-ECO output is moved into `pnr/out_soc_p9/pre_eco/`.

LEC and SDF-annotated GLS use the files in `pnr/out_soc_p9/`, not `pre_eco/`.

## 7. Three core sizes on the official netlist (26 Nov)

Same official netlist, clock 9 ns. The numbers come from the automatic flow, before any manual ECO. Reports are in `appendix/pnr_soc_p9_412/`, `appendix/pnr_soc_p9/`, `appendix/pnr_soc_p9_430/`.

| Item | `_p9_412` | `_p9` | `_p9_430` |
| --- | --- | --- | --- |
| Core (µm) | 412 × 413.8 | 420 × 420.7 | 430 × 429.2 |
| Core area (µm²) | 170,494 (-3.5%) | 176,677 | 184,560 (+4.5%) |
| Standard cells (µm²) | 71,441 | 71,800 | 71,714 |
| Density outside macros | 67.1% | 63.7% | 59.5% |
| Setup after route (ns) | -0.062 | -0.043 | -0.039 |
| Hold (ns) | +0.020 | +0.020 | +0.019 |
| Recovery (ns) | +6.891 | +6.355 | +6.712 |
| Removal (ns) | +0.023 | +0.025 | +0.085 |
| DRC before and after auto fix | 2, left 0 | 5, left 1 | 7, left 0 |
| Connectivity | Clean | 2 gaps, 17 extra wires | Clean |
| Antenna | Clean | Clean after ECO | Clean |

Density drops as the core grows, while setup improves by only 23 ps from 412 to 430. `_p9` is kept as the official version because it already has the ECO, Tempus 100 MHz sign-off, LEC, GLS and power. The 420 size was chosen from the 13 Nov trial on the old netlist (section 5). On the new netlist, the other two sizes give clean DRC and connectivity directly from the flow.

## 8. Final check and GDS export (26 Nov)

Done on `DBS/route_eco.enc` of `_p9`, the final version is `DBS/route_trim.enc`. `route_eco.enc` is left unchanged. Two steps: remove the floating segment (`route_vssfix.enc`, report in `appendix/pnr_soc_p9/vssfix/`), then trim the extra ends (report in `appendix/pnr_soc_p9/trim/`).

| Item | Result |
| --- | --- |
| `VSS` gap | One floating Metal7 stripe segment at (21.625, 327.51) - (23.125, 329.01). Removed with `editDelete`, after which no gap remains |
| Extra `VSS` wires | After removing the floating segment, 15 IMPVFC-94 remain on Metal7. `editTrim -nets VSS -layers Metal7` leaves 1 on Metal8, `editTrim -nets VSS -layers Metal8` clears it |
| Final check | No connectivity issues, DRC 0, antenna 0 |
| Clock tree skew | Slow corner 0.131 ns (target 0.080 ns, not met), fast corner 0.050 ns. After CTS it was 0.112 ns. Report `appendix/pnr_soc_p9/trim/skew_final.rpt` |
| GDS | `pnr/out_soc_p9/soc_top_final.gds`, Metal1-Metal9, merged with `gsclib045.gds`. Only `sram_2k_macro` is missing (the macro does not need a GDS) |

GDS files exported before 26 Nov lack Metal7 and above because they used `streamOut.map` in `PDK_DIR`, which is no longer used. `config.tcl` now points to the map of PDK GPDK045 v6.0 (commit `09c7b46`).

The fix commands run only on net `VSS` (recorded in `pnr/scripts/pd08_vss_fix.tcl`). The netlist exported from `route_trim.enc` is the same as the post-ECO version, only the header differs. The SDF is identical apart from the date and time line, and the SPEF changes only the total capacitance of 2 of 27,329 nets (at most 0.049%). The power wires in the GDS go from 935 to 933. STA was re-run on the final layout (`docs/implementation/timing_results.md` section 6). SDF, GLS and power are not re-run. LEC (`docs/implementation/equivalence_checking.md` section 4) and IR drop (`docs/implementation/ir_drop.md` section 7) were re-run on the final layout.

The skew of the final layout exceeds the CTS target by 0.051 ns. Setup +0.977 ns and hold +0.020 ns at Tempus 10 ns are still met (re-measured on the final layout), so the clock tree is left unchanged.

Final layout images (captured on 26 Nov from `route_trim.enc`):

| Image | Content |
| --- | --- |
| `figures/soc_top_layout.png` | Whole chip |
| `figures/soc_top_floorplan.png` | Floorplan: 8 SRAM macros, cell area and power grid |
| `figures/soc_top_zoom.png` | Zoom: standard cells, signal wires, `VDD`/`VSS` stripes |
| `figures/soc_top_cts.png` | Clock tree, `dc_slow` corner, skew 0.131 ns |

## 9. 3-stage core at 150 MHz (2 Dec)

Genus netlist at 6.667 ns of tag `v1-signoff` (`docs/implementation/timing_results.md` section 7), `make pnr-soc TAG=_v2_p6p667 CORE_W=420.0 CORE_H=420.7 SKEW=0.050`. Uses `run_all.tcl` of `main`, which has `FIX_FANOUT` (default on) and `SKEW`. Reports are in `appendix/pnr_soc_v2_p6p667/`, Tempus in `appendix/sta_soc_v2_p6p667/`.

| Item | V1 (9 ns) | V2 (6.667 ns) |
| --- | --- | --- |
| Setup after CTS | | +0.003 ns |
| Setup after route (Innovus) | -0.043 ns | -0.044 ns |
| Hold after route | +0.020 ns | +0.019 ns |
| Recovery, removal after route | +6.355 ns, +0.025 ns | +4.325 ns, +0.024 ns |
| Tempus 4 views (setup, hold, recovery, removal) | +0.977, +0.020, +7.434, +0.023 ns (10 ns) | **-0.038**, +0.022, +4.428, +0.029 ns |
| `max_fanout` | 134 violations | **0** |
| `max_cap` | 0 | 0 |
| `max_tran` | 1 net (-0.025 ns) before ECO | 4 nets (8 points), worst -0.198 ns |
| DRC after route | 5 errors, auto fix leaves 1, ECO leaves 0 | 1 error, `ecoRoute` leaves 0 |
| Antenna | Clean | Clean |
| Connectivity | 2 `IMPVFC-200` and 17 `IMPVFC-94` | Exactly 2 and 17 |
| Skew after CTS | 112 ps | 115 ps, 79.4% of endpoints in the 50 ps window |

- Tempus at 6.667 ns is short by 38 ps, so the old core closes at about 6.70 ns after layout, i.e. about **149 MHz**. To be clean at 150 MHz, synthesis must be tighter (about 6.5 ns) to compensate for the loss at the route step.
- The critical path in Tempus ends at `u_muldiv.p_hi_q` and `p_lo_q`. At synthesis, this path starts from `CLK` of the IMEM macro.
- `max_fanout` drops to 0 thanks to `setOptMode -fixFanoutLoad true` and `set_ccopt_property max_fanout`.
- The 50 ps CTS target is in effect (`explicit *0.050`) but the largest skew is still 115 ps. The two extreme endpoints are `u_muldiv.dvs_q_reg[4]` (0.353 ns) and `g_i2c.u_i2c.sda_reg_reg` (0.468 ns), neither of which is on the critical path.
- Connectivity shows the same `VSS` grid errors as V1 before the final check (section 8). Not fixed. No ECO was run for `max_tran`.

### 182 MHz trial (5.5 ns)

- Core 420 × 420.7 µm: `place_opt_design` does not converge. WNS before CTS hovers around -0.4 to -0.7 ns for eight iterations, density rises to 91%, then jumps to -21.8 ns. Stopped after about 40 minutes.
- Core 450 × 450 µm: lower density (58 to 81%) but WNS before CTS still oscillates between -0.3 and -4.7 ns. After 58 minutes it has not passed placement (V1 ran the whole flow in 49 minutes).
- Conclusion: with the current flow the 3-stage core **cannot close 182 MHz after layout**, even though synthesis succeeds.

### Two fixes for the next PnR run (3 Dec)

Based on the Pegasus results on the 6.667 ns fallback layout. The next PnR run uses the new `run_all.tcl`.

| Problem | Fix | Check |
| --- | --- | --- |
| GDS lacks wires on Metal10 and Metal11, LVS reports 3 opens | `TOP_LAYER` default 9 (`setNanoRouteMode -routeTopRoutingLayer`, `setRouteMode -earlyGlobalMaxRouteLayer`). `TOP_LAYER=11` keeps the old behaviour | The `NR-eGR` log must show `layer range [2, 9]`. Not run yet |
| 137 pins tied directly to the VSS grid, the Pegasus deck reports 396 antenna errors (about 274 on VSS) | `setTieHiLoMode` and `addTieHiLo` after `timeDesign -preCTS` | Tried on `DBS/placement.enc` of `_v2_p6p667`: 1 TIEHI and 137 TIELO inserted, 0 errors |

Innovus reports 0 antenna violations on both layouts, so the two tools differ on the antenna rules.

### Pegasus stacked-via DRC errors (3 Dec)

- All 50 errors belong to rule `VIAk.X.3_VIAk.X.4`: a via stack from Metal1 up to Metal6 must have at least 2 cuts on every level. By rule: 33, 10, 6, 1, about 39 distinct locations, all in the standard cell area (y from 133 to 320 µm). The failing stacks have a single M2_M1 via as the lowest level. Innovus does not report it because the tech LEF has no such rule.
- Tried `pnr/scripts/via_opt_eco.tcl` on `route_drcfix` (Innovus, 1 CPU, 2 minutes): `-drouteUseMultiCutViaEffort high` then `routeDesign -viaOpt`.

| Item | Original | After `-viaOpt` |
| --- | --- | --- |
| Single vias | 22,064 (10.5%) | 14,570 (7.0%) |
| Single vias Metal1 (M2_M1) | 16,252 | 12,961 |
| Innovus setup WNS | -0.048 ns (control, restore without fix) | -0.061 ns |
| `max_tran` | 4 nets, -0.198 ns | 5 nets, -0.218 ns |
| Connectivity | 2 and 17 | 2 and 17 |

- Pegasus on `route_viaopt.enc` (4 Dec): `VIAk` DRC **55** errors (33, 11, 9, 2), previously 50 (33, 10, 6, 1), 0 errors at macros. Antenna 396, LVS MATCH, static IR 0.967 and 2.42 mV, LEC g2g PASS (4078 Equivalent, 0 Non-eq), all unchanged. The chip-wide count of single M2_M1 vias is not the error count, because the rule only catches stacks that go up to Metal6.
- Conclusion: `routeDesign -viaOpt` after route cannot fix these via stacks, and it makes setup worse by 13 ps. Enabling multi-cut vias during route was tried in the three runs below and also did not help.
- This layout was made from `route_drcfix`, before `3978e11`, has no TIE cells and still routes up to Metal10 and 11. The final submitted version must be fully re-run through PnR after the RTL freeze.

### Three full PnR runs comparing via options (4 Dec)

Same netlist of 2 Dec, core 420 x 420.7 µm, `SKEW=0.050`, per `3978e11` (TOP_LAYER 9, TIE cells). Only the via option differs. Pegasus is run with `pnr/run_pv_*.sh`, each step under 2 minutes.

| Run | Option | Sign-off database | `VIAk` DRC | Antenna | LVS |
| --- | --- | --- | ---: | ---: | --- |
| `_ctrl` | none | `route.enc` | **40** (27, 11, 2) | 49 | MATCH |
| `_via_high` | `VIA_EFFORT=high` (commit `9fb2cfc`) | `route.enc` | 108 (61, 34, 12, 1) | 49 | MATCH |
| `_via_res` | `VIA_EFFORT=high` and `VIA_RESERVE=1` (commit `99c7111`) | `route_drcfix.enc` | 130 (76, 46, 7, 1) | 49 | MATCH |

- All three have 0 errors at macros, all errors are in the standard cell area. Innovus reports 0 DRC in all three (`_via_res` alone has 2 errors before ECO, 0 after ECO).
- Each configuration was run once, the run-to-run variation of Innovus is not checked.
- Innovus `postroute_async` setup: `_ctrl` -0.048, `_via_high` -0.014, `_via_res` -0.055 ns. It is not clear which groups the "async" path includes, so it is not used for timing comparison. Official setup must come from Tempus 4 views.
- Antenna drops from 396 (old V2 run) to 49 in all three runs, so it comes from `3978e11` (TIE cells), not from the via option.
- Earlier numbers for the same rule: V1 32, old V2 50, `route_viaopt` 55.
- Conclusion: the via options increase `VIAk` errors instead of reducing them. `_ctrl` is chosen as the V2 layout. The final PnR run after the RTL freeze runs without `VIA_EFFORT` and `VIA_RESERVE`. Both variables remain in `run_all.tcl`, off by default. About 40 `VIAk` errors remain, close to V1, to be noted in the report.

## 10. V2 layout `_v2_12` (10 Dec)

> Superseded: the submitted layout is `s63eco3` at 150 MHz (`docs/evaluation/ppa_results.md` section 0). This section is kept as history.

Frozen V2 netlist `31de447` (Genus 6.667 ns, one core, 8 macros), core 420.0 × 420.7 µm, `SKEW=0.050`, `VIA_EFFORT` and `VIA_RESERVE` not set, per `3978e11`. Database `pnr/run_soc_v2_12/DBS/route.enc.dat`. Reports are in `appendix/pnr_soc_v2_12/`, `appendix/pv_signoff_v2_12/`, `appendix/ir_drop_v2_12/`, `appendix/sta_soc_v2_12/`.

| Item | `_v2_12` | `_ctrl` | V1 |
| --- | --- | --- | --- |
| Standard cells (µm²), cell count | 82,852, 29,680 | 78,307 | |
| Innovus setup after route (ns) | -0.143 | -0.048 | |
| Tempus 4 views per `soc.sdc` (ns) | -0.112 at 6.667 ns (estimated 147.5 MHz), **+0.021 at 6.8 ns (147 MHz, sign-off)** | -0.053 | +0.977 at 10 ns |
| Tempus jitter only (ns) | -0.012 (about 149.7 MHz) | +0.047 | |
| Tempus hold, recovery, removal (ns) | +0.011, +3.966, +0.027 | +0.013, +4.110, +0.099 | |
| Pegasus DRC (VIAk) | 57 | 40 | 32 |
| Pegasus antenna | 27 | 49 | 23 |
| LVS | MATCH | MATCH | MATCH |
| LEC g2g | PASS, 0 Non-eq | PASS, 0 Non-eq | |
| Static IR A / B (mV) | 1.47 / 3.01 | 1.30 / 3.41 | 1.69 (A) |
| Dynamic IR A / B (mV) | 17.9 / 20.4 | 11.0 / 14.8 | |
| Skew slow corner (ps) | 100 | 122 | 131 |
| `max_tran` after route | 5 nets, -0.109 ns | 7 nets, -0.103 ns | 0 |

- The `_v2_12` numbers were cross-checked against the files committed in `appendix/` on 12 Dec. Only LEC g2g was not re-checked against the original report.
- All 57 VIAk errors are in the standard cell area, 0 at macros. The 27 antenna errors are 6 near macros and 21 in the standard cell area.
- The V2 netlist adds SYSCTRL, CRC32, interrupts, spinlock and mailbox, so standard cells grow 5.0% over V1 and setup is 59 ps worse than `_ctrl` per `soc.sdc`.
- Per `soc.sdc`, `_v2_12` signs off at 6.8 ns (147 MHz) with setup +0.021 and hold +0.011 ns (Tempus 4 views, 14 Dec, `appendix/sta_soc_v2_12_p68/`). At exactly 6.667 ns (150 MHz) it is not clean. The 6.78 ns (147.5 MHz) figure is an estimate from the WNS at 6.667 ns.
- The `_v2_12` version still had 5 `max_tran` nets. The ECO of 14 Dec (`v212eco`) brought them to 0 (`docs/evaluation/ppa_results.md` section 10). Still open: skew 100 ps (target 50 ps), VIAk 57, antenna 27. There are also 19 special-route warnings on the VSS Metal7 grid (0 signal nets).

## 11. Final layout `s63eco3` (17 Dec)

Sign-off numbers are in `docs/evaluation/ppa_results.md` section 0.

![Floorplan: die 450 x 450.68 µm, 8 SRAM macros](../figures/s63eco3_floorplan_drawn.png)

*Floorplan: die 450 x 450.68 µm, 8 SRAM macros.*

![Floorplan in Innovus](../figures/s63eco3_floorplan.png)

*Floorplan in Innovus.*

![Routed layout](../figures/s63eco3_layout.png)

*Routed layout.*

![Cells coloured by block](../figures/s63eco3_blocks_drawn.png)

*Cells coloured by block.*

![Cells coloured by block, Innovus view](../figures/s63eco3_blocks.png)

*Cells coloured by block, Innovus view.*

![Innovus view with the block legend](../figures/s63eco3_blocks_legend.png)

*Innovus view with the block legend.*

![Clock tree](../figures/s63eco3_clock_tree.png)

*Clock tree.*

![Clock tree levels](../figures/s63eco3_clock_tree_drawn.png)

*Clock tree levels.*

![Clock tree with legend](../figures/s63eco3_clock_tree_legend.png)

*Clock tree with legend.*
