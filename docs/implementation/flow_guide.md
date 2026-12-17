# Cadence flow on the lab server

How to run the Genus → Conformal → GLS → Innovus flow on the lab server, the acceptance criteria for Labs 01-05, and the problems met so far. The original Lab documents are not part of the public repo.

The Cadence tools run only on the lab server. RTL work, simulation and the open-source flow are done elsewhere. Prepare scripts beforehand so that the server sessions are used for Cadence runs only.

## 1. Server and PDK

| Item | Value |
| --- | --- |
| Tools | Genus 21.1, Innovus 21.1, Conformal_Asic 24.1 (no Conformal_Ultra license), Xcelium, Tempus and Voltus 23.1 |
| PDK | `~/PDK_GPDK45` (the Lab copy in each user's home) |
| Libraries | `lib/slow_vdd1v0_basicCells.lib` (setup), `lib/fast_vdd1v0_basicCells.lib` (hold), `lef/gsclib045_tech.lef`, `lef/gsclib045_macro.lef` |
| Site and supply | `CoreSite`, nets `VDD` and `VSS` |
| SRAM macro | `sram_2k_macro`, with LEF, `.lib` and a `.v` model. No GDS and no CDL, which are not required (confirmed 22 Oct). Details in `docs/design/sram_macro_flow.md` |
| GitHub | The server can reach GitHub, so use `git pull` directly |

`pnr/scripts/config.tcl` uses `~/PDK_GPDK45` automatically. Set `export PDK_DIR=...` only when the PDK is somewhere else.

## 2. Running the whole accelerator flow

```bash
cd ~/RV32i-SoC && git pull
( make synth-accel && make lec-accel && make gls-accel && make pnr-accel ) > full_run.txt 2>&1 &
grep -E 'Genus done|Compare Results|PASS|Innovus done|ERROR' full_run.txt   # follow the progress
```

Each step on its own:

| Command | What it does | Result |
| --- | --- | --- |
| `make synth-accel` | Genus, with clock gating | `syn/out_accel/` (netlist, SDC, `reports/`) |
| `CG=0 make synth-accel` | Genus without clock gating, for the power comparison | Rename `syn/out_accel` to `syn/out_accel_cg0` before running the CG=1 version |
| `make lec-accel` | Conformal with `lec/accel_rtl2gate.do` | `syn/out_accel/lec.txt` |
| `make gls-accel` | Xcelium runs `tb_accel_wrapper.v` on the netlist, no SDF | `syn/out_accel/gls/xrun.log` |
| `make pnr-accel` | Innovus with `pnr/scripts/run_all.tcl` | `pnr/out_accel/`, database `DBS/*.enc` in `pnr/run_accel/` |
| `make pnr-soc` | Innovus for `soc_top`, floorplan from `pnr/scripts/soc_floorplan.tcl`. Run after `make synth-soc` | `pnr/out_soc/`, database in `pnr/run_soc/` |

Trial synthesis of each SoC block, one Genus run per block:

```bash
make synth-blocks > synth_blocks.txt 2>&1 &      # all 13 blocks, a failing block does not stop the later ones
make synth-block B=sys_bus                       # one block
make synth-block B=sram_wrap1                    # sram_wrap with 1 macro, to practise the macro flow
```

| Item | Content |
| --- | --- |
| Blocks | `sys_bus`, `apb_bridge`, `dma_apb`, `imem_port`, `sram_wrap`, `timer_apb`, `uart_apb`, `gpio_apb`, `irqc_apb`, `spi_apb`, `pwm_apb`, `i2c_apb` (the last three were added on 11 Nov and run on the server on 12 Nov), `accel_apb`. The `rv32_core` core is synthesised separately with `make synth-core` (`docs/implementation/core_synthesis.md`). Since 19 Nov there are also `picorv32`, `picorv32_I` and `picorv32_IM` (the reference core `ref/picorv32`, three configurations as in `make synth-ref-yosys`) for comparison with this project's core. They are not part of `make synth-blocks` |
| Parameters | Defaults of each block (`sys_bus` with 1 master, 16 KB per memory). Since 07 Nov `soc_top` uses a 2-master `sys_bus`, which is synthesised in `make synth-soc` |
| SDC | One auto-generated file per block: 20 ns clock on the block's clock port, uncertainty and IO delay by the Lab ratios, false path from the reset port |
| SRAM macro | `imem_port` and `sram_wrap` also read `~/PDK_GPDK45/lib/sram_2k_macro.lib` |
| No scan flops | `SDFF*` is `dont_use` and `use_scan_seqs_for_non_dft = false`. After synthesis the `SDFF*` cells in the netlist are counted, and a non-zero count is an `ERROR` |
| Keep flops | Flop merging is off, and constant flops and flops without load are kept, as in `synth_core.tcl` (D-042), so that LEC maps 1:1 to the RTL. Present since 30 Oct, earlier runs do not have it |
| Results | `syn/out_blocks/<block>/` (netlist, SDC, `reports/`, `summary.txt`), the overall summary in `syn/out_blocks/summary.txt`, logs in `syn/run_blocks/<block>/genus.log` |

The criteria are the same as in section 3 (0 unresolved, 0 latch, 0 unconstrained endpoint, slack >= 0 at 20 ns), plus 0 scan flops. Copy `reports/` and `summary.txt` of each block into `appendix/synth_blocks/` (not the netlist or SDF) and record the numbers in `docs/implementation/timing_results.md` section 3.

Synthesis of the whole `soc_top` with `syn/constraints/soc.sdc`, which provides the netlist for `pnr/scripts/soc_floorplan.tcl`:

```bash
make synth-soc > synth_soc.txt 2>&1 &
```

| Item | Content |
| --- | --- |
| Parameters | `soc_top` defaults: `ENABLE_M = 1`, `ENABLE_WFI_SLEEP = 1`, `ENABLE_DMA = 1`, the core has an 8-entry BTB |
| SRAM macro | Also reads `~/PDK_GPDK45/lib/sram_2k_macro.lib`. The netlist must contain exactly 8 macros, any other count is an `ERROR` |
| No scan flops, keep flops | Same as `synth-blocks` |
| Reset network | `ideal_seq_async_pins false` on the design (31 Oct), so that Genus buffers `rst_n_sync` according to `set_max_fanout` in `soc.sdc` |
| Results | `syn/out_soc/` (`soc_top_netlist.v`, `soc_top_synth.sdc`, `soc_top.sdf`, `reports/`, `summary.txt`), log in `syn/run_soc/genus.log` |

The criteria are the same as for `synth-blocks`. Copy `reports/` and `summary.txt` of `syn/out_soc/` into `appendix/` (not the netlist or SDF) and record one line in `docs/implementation/timing_results.md` section 1. Genus checks only setup at the slow corner. Hold, recovery and removal are checked with Tempus.

Period sweep to find F_max, then Tempus on the Genus netlist:

```bash
make synth-soc-sweep > sweep_soc.txt 2>&1 &      # PERIODS="6 5.5 5 4.5" (default, around F_max)
make synth-soc PERIOD=15                         # one period, written to syn/out_soc/
make sta-soc                                     # Tempus on syn/out_soc/
```

| Item | Content |
| --- | --- |
| Period | `synth_soc.tcl` replaces the `set SOC_PERIOD` line of `soc.sdc` with `PERIOD`, and the input and output max delays follow (24% and 20% of the period). The SDC actually used by each run is `soc_run.sdc` in the result directory |
| Sweep results | `syn/out_soc_sweep/p<period>/` and the table `syn/out_soc_sweep/summary.md` (WNS, smallest period, estimated F_max, area). F_max = 1 / (period - WNS), which is only an estimate from the worst path |
| Tempus | `sta/scripts/sta_soc.tcl`, corners from `pnr/scripts/mmmc.view`: slow for setup and recovery, fast for hold and removal. Reports in `sta/run_soc/pre/`, summary in `summary.txt`. Run on the server on 30-31 Oct (Tempus 23.14) |
| After route | `make sta-soc SPEF=$PWD/pnr/out_soc/soc_top.spef NETLIST=$PWD/pnr/out_soc/soc_top_pnr.v SDC=$PWD/syn/out_soc/soc_top_synth.sdc`: reads the SPEF and uses the real clock, reports in `sta/run_soc/spef/`. The paths must be absolute because Tempus runs inside `sta/run_soc/`. The SDC is the file written by Genus, the same one Innovus reads |
| Tempus log | `sta/run_soc/tempus.log`, with stdout and stderr (including `ERROR` lines) in `sta/run_soc/tempus.out` (since 12 Nov) |
| Separate result directory | Add `STA_OUT=<absolute path>` so that `pre/` and `spef/` are not overwritten. Since 16 Nov `make sta-soc` deletes the old `summary.txt` before running and prints the file in `STA_OUT`, so a failed Tempus run reports `ERROR` instead of printing the numbers of the previous run |
| After CTS | In `pnr/run_soc<tag>`, Innovus restores `DBS/cts.enc`, then runs `saveNetlist`, `extractRC` and `rcOut -spef ... -rc_corner rc_typ` into a separate directory (the 19 Nov run used `sta/run_soc/cts_p9/`). Then run `make sta-soc` with that netlist and SPEF. Do not write into `pnr/out_soc<tag>/` |
| Multiple corners | Add `VIEWS=cross`: besides slow for setup and fast for hold as in `mmmc.view`, Tempus also checks setup at fast and hold at slow. There is only one RC corner (`rc_typ`) because the Lab QRC file cannot be read, and `sram_2k_macro.lib` has only the typical corner |
| Signoff at another period | Create an SDC from `soc.sdc` with the `set SOC_PERIOD` line changed to the signoff period, then pass it with `SDC=`. Example on 14 Nov: the 9 ns Genus netlist checked at 10 ns (`docs/implementation/timing_results.md` section 5, `appendix/sta_soc_e60437a/soc_10ns.sdc`) |

To see the trend before using the server, run `make sta-soc-nangate STA_PERIOD=<ns>` (Yosys, Nangate45, OpenSTA with `soc.sdc`; the SRAM macro is a black box, so paths through the macro are not counted). The first synthesis takes about 11 minutes, and later runs only rerun OpenSTA. Numbers from this run are recorded in `docs/implementation/timing_results.md` section 2 and are not put into the report.

Before layout there is no SPEF, so Tempus does not account for wire delay and the numbers are optimistic. The sweep results are recorded in `docs/implementation/timing_results.md` section 4, the Tempus results in section 1, and the text reports are copied into `appendix/`.

Viewing the layout and taking screenshots for the report:

```bash
cd pnr/run_accel && innovus
# Inside Innovus:
source DBS/cts.enc      # or floorplan.enc, placement.enc, route.enc
```

Capture the floorplan and power grid, the placement, the clock tree (CCOpt Clock Tree Debugger), and the timing table.

## 3. Acceptance criteria

### After synthesis (`syn/out_accel/reports/`)

| Report | Pass when |
| --- | --- |
| `audit/pre_syn_unresolved.rpt`, `audit/pre_syn_design_lint.rpt` | 0 unresolved, 0 latch, 0 loop, 0 multi-driven |
| `audit/post_syn_design_lint.rpt` | 0 floating input, no assign left |
| `audit/pre_syn_timing_intent.rpt` | 0 unconstrained endpoint |
| `synthesis/timing.rpt` | Slack >= 0 at 20 ns |
| `synthesis/clock_gating.rpt` (CG=1 version) | Most flops are gated |
| `synthesis/power.rpt` | Compare the CG=0 and CG=1 versions |
| `lec.txt` | 0 non-equivalent |
| `gls/xrun.log` | A `PASS` line, same as the RTL simulation |

### Per Lab step

| Step | Main commands (per Lab) | Criteria | Script |
| --- | --- | --- | --- |
| Pre-synthesis checks | `check_design -unresolved`, `check_design -all`, `check_timing_intent -verbose` | As in the table above | `syn/scripts/synth_accel.tcl` |
| Synthesis | `syn_generic`, `syn_map`, `syn_opt` (effort medium), `lp_insert_clock_gating` (before elaborate), `lp_clock_gating_min_flops 4` | WNS >= 0, 0 max_transition, 0 max_capacitance | as above |
| Post-synthesis checks | `remove_assigns` attribute, `check_design -all`, `write_hdl -mapped` | No assign left, 0 floating input | as above |
| LEC | `lec -nogui -dofile ...` | 0 non-equivalent | `lec/accel_rtl2gate.do` |
| Floorplan | `floorPlan -site CoreSite -r 1.0 <util> 15 15 15 15`, `editPin` | | `pnr/scripts/run_all.tcl` step 2 |
| Power plan | `addRing` M7/M8, `addStripe` M8 vertical and M7 horizontal, `sroute`, `verifyGeometry` | 0 violations | step 3 |
| Placement | `setPlaceMode`, `place_opt_design`, `checkPlace`, `checkCongestion`, `timeDesign -preCTS` | 0 unplaced, overlap, off-grid. Overflow < 0.5%. WNS >= 0 | step 4 |
| CTS | `setDontUse CLKBUFX2`, X3-X16 buffers and inverters, `target_skew 0.080`, `target_max_trans 0.150`, OCV and CPPR, 2W2S NDR for clk, `ccopt_design`, `optDesign -postCTS [-hold]` | Skew <= 80 ps, latency < 0.8 ns, setup and hold WNS >= 0 | step 5 |
| Route and signoff | `routeDesign`, `optDesign -postRoute`, `verify_drc`, `verifyConnectivity`, `verifyProcessAntenna` | 0 DRC, 0 connectivity errors, 0 antenna | step 6 onward |

Databases are saved under the Lab names: `DBS/floorplan.enc`, `DBS/placement.enc`, `DBS/cts.enc`, `DBS/route.enc`.

## 4. Saving results into the repo

Copy only the text reports. Netlists, SPEF, SDF, GDS and databases are built from the GPDK45 library of the lab and must not be put into the public repo:

```bash
mkdir -p appendix/synth_accel
cp -r syn/out_accel/reports/* appendix/synth_accel/
make save-pnr-accel         # copies only the PnR text reports into appendix/pnr_accel
make save-pnr-soc           # same for soc_top, into appendix/pnr_soc
git status --short          # no .lib .lef .gds .spef .sdf, no *_netlist.v, *_pnr.v
git add appendix && git commit -m "Add accelerator synthesis and P&R reports" && git push
```

- Never copy `.lib`, `.lef`, `.gds`, SRAM macro files or any other GPDK45 file off the server.
- Do not use `git add -f`. `.gitignore` blocks these files in every directory, including `appendix/`, and `-f` bypasses that rule. This is how the GDS, SPEF and netlist of `soc_top` ended up in the repo on 29 Oct (removed from the repo and its history on 31 Oct).
- Layout screenshots (PNG) may go into `docs/figures/`, because they are only pictures of the screen.

## 5. Lessons from the 21 Oct session

- Genus reads the RTL in Verilog-2001 mode: do not declare `localparam` inside `generate`.
- `lp_insert_clock_gating` must be placed before `elaborate`. The `remove_assigns` command is gone, use the attribute of the same name.
- The LEC dofile generated by Genus requires Conformal_Ultra and cannot run. Use `lec/accel_rtl2gate.do` (based on `run_lec_cg.do` of Lab 1) with `set flatten model -gated_clock` and `set compare effort high`.
- The fast library is named `fast_vdd1v0_basicCells.lib` (capital C). The Lab file `qrc/gpdk045.tch` cannot be read.
- `BUFX2` of gsclib045 is a double-height cell and must be forbidden in both Genus and Innovus. Since 31 Oct `DONT_USE_CELLS` in `pnr/scripts/config.tcl` also contains `CLKBUFX2`, so Genus does not use this cell as a data buffer either.
- Innovus 21.1 renamed many options (`setPlaceMode -place_...`, `add_ndr`, `verifyGeometry` has no `-type`).
- Genus and Innovus do not overwrite logs but create `genus.log1`, `genus.log2`. `make` deletes the old logs before each run.

Results of 21 Oct (the old accelerator core): LEC PASS, GLS PASS, DRC, connectivity and antenna 0 errors, setup +7.68 ns, hold +0.005 ns. Skew of 113 ps still exceeds 80 ps because 4 control flops do not go through clock gating. The core has since moved to Lab 2, so the whole flow must be rerun.

## 6. Common problems

| Symptom | Cause | Fix |
| --- | --- | --- |
| Innovus reports IMPSP-9099 | The netlist has scan flops (SDFF*) | The Genus script does not insert scan. If it still appears, forbid SDFF with `set_dont_use` |
| LEC non-equivalent after clock gating | The dofile does not know the gating cell | See `syn/out_accel/lec.txt`, compare the gating cell in the netlist with the `.v` library |
| Hold violations after CTS | Only setup was optimised | `optDesign -postCTS -hold` with the fast view |
| Large skew | CLKBUFX2 is used, or flops do not go through clock gating | `setDontUse CLKBUFX2 true` before `ccopt_design`. Try reducing `lp_clock_gating_min_flops` |
| PDK not found | The PDK is not at `~/PDK_GPDK45` | `export PDK_DIR=<path>` or edit `pnr/scripts/config.tcl` |
| Genus produces no netlist | Error while reading the RTL | See `syn/run_accel/genus.log`, look for the `Error` line |
| `verify_drc` still reports errors after route | Small spacing errors that the router cannot see | See "Remaining DRC" right below |

### Remaining DRC after route

The 0.75 run of 13 Nov still had 1 `MetSpc` error on Metal1 (`drc.rpt`: `SPACING ( ParallelRunLength Spacing )`). `ecoRoute -fix_drc` without a region cannot fix it. It only rechecks about 54% of the area and reports 0 errors. A box around the error must be given so that it rechecks 100% of the area.

`run_all.tcl` does this automatically after `verify_drc` (proc `fix_drc_boxes`, result in `reports/drc_after_eco.rpt`). Do it by hand only when `drc_after_eco.rpt` still has errors.

Manual method (Innovus 21.19, in the `pnr/run_soc` or `pnr/run_soc<TAG>` directory):

1. Open `reports/drc.rpt` and take the `Bounds : ( x0, y0 ) ( x1, y1 )` line of the error.
2. Open Innovus, load `DBS/route.enc`, run ECO with a box enlarged by 1 to 2 µm on each side around the error, then recheck:

    ```tcl
    source DBS/route.enc
    ecoRoute -fix_drc {198.0 231.5 201.0 234.5}     ;# replace with the error coordinates, enlarged by about 1.5 µm
    verify_drc -report $env(HOME)/drc_fixed.rpt
    ```

3. Pass when `drc_fixed.rpt` says `No DRC violations were found`.

Example of 13 Nov: `Bounds` was `(199.540, 232.985) (199.660, 233.310)`, with the box above, it took 9 seconds, and `verify_drc` went from 1 error to 0.

The 0.70 run of the same day: `Bounds` was `(204.540, 261.830) (204.660, 262.155)`, box `{203.0 260.3 206.2 263.7}`, which also went to 0 errors. The two errors are of the same kind and size (0.12 × 0.325 µm) and both lie between `FE_OFN` wires added by the optimisation step, so they will likely repeat in the official run.

Notes:

- Innovus Tcl does not expand `~` to the home directory, so use `$env(HOME)`.
- ECO slightly changes the routing (the via count changes). For a run used as the main result, `saveDesign`, rerun `timeDesign` for setup and hold, then export the SPEF, SDF and GDS again.
- A box covering the whole die has not been tried for the case of many simultaneous errors.
- The region option is in `ecoRoute -help` (the `<area>` argument).

## 7. PPA sweeps for the Lab challenges

| Lab | Swept parameter | Variable in the script |
| --- | --- | --- |
| 01 | Clock period, with or without clock gating | `create_clock -period` in the SDC and `CG=0 make synth-accel` |
| 02 | Core utilization 55 / 70 / 85% | `UTIL` in `run_all.tcl` |
| 03 | Stripe pitch 15 / 30 / 60 µm | `STRIPE_P` |
| 04 | Density screen, cell padding | Add `createDensityScreen`, `specifyCellPad` after step 4 |
| 05 | Target skew 20 / 80 / 150 ps, OCV derate, useful skew | `SKEW` and `set_timing_derate -early 0.90 -late 1.10 -cell_delay` |

For each sweep, save the reports in `appendix/<step>/<configuration>/` to build the PPA table in the report.
