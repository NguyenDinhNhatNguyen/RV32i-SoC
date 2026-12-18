# Physical sign-off with Pegasus: DRC, antenna and LVS

The course requirements state that Geometry DRC and Antenna must be checked with Pegasus/PVS, with 0 violations. Before this, the project had only `verify_drc` and `verifyProcessAntenna` from Innovus (0 errors). LVS had never been run. This page describes how to run Pegasus on the GDS of `soc_top`, how to handle the SRAM macro that has no GDS and CDL, and the results on the final V1 layout (`route_trim`, 26 Nov). DRC and antenna were run on 1 Dec, LVS on 2 Dec.

## 1. Tools and decks

| Item | Value on the server |
| --- | --- |
| Pegasus | 24.10-p017, `/home/eda/cadence/PEGASUS241/bin/pegasus` |
| DRC deck | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlDRC.rul` (PVL, 562 rules with the default switches) |
| Antenna deck | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlAnt.rul` (37 rules when every `CHECK_*` switch is on) |
| LVS deck | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlLVS.rul` (used as is, section 4.3) |
| Standard-cell CDL | `/home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/cdl/gsclib045.cdl` |

The decks are PDK content and are not copied into the repo. The scripts only point to the decks on the server.

The deck hard-codes `layout_path "CELLNAME.gds"`, `layout_primary "CELLNAME"`, `results_db "CELLNAME.db"`. The scripts override them with the command-line options `-gds`, `-top_cell`, `-ascrdb` (the Pegasus log shows `Cmd-line override`). The antenna deck turns off most rules with `#ifdef`, leaving only `CHECK_CONT_ANT_3` on. The script reads every `#ifdef CHECK_*` switch in the deck and `#define`s all of them in a wrapper file `rules.pvl` before the `include` line of the deck.

## 2. Scripts

| File | Job |
| --- | --- |
| `pnr/run_pv_stream.sh`, `pnr/scripts/pv_stream.tcl` | Opens the route database read-only, runs `streamOut` with the same settings as the final stream-out (`-merge gsclib045.gds`, `-units 2000`, `-mode ALL`) plus `-outputMacros`, using a copy of the PDK map with the `LEFOBS` lines removed (section 3) and with Metal10, Metal11, Via9, Via10 added (section 6) |
| `pnr/run_pegasus.sh` | Creates `rules.pvl`, checks syntax with `pegasus -p`, runs DRC (`PV_FLOW=drc`) or antenna (`PV_FLOW=ant`), prints a summary |
| `pnr/pv_drc_report.py` | Reads the ASCII result file, counts errors per rule, separates errors at the macro edge (macro coordinates are read from the `placeInstance` lines of the Innovus log) from errors in the standard-cell area |
| `pnr/run_pv_nets.sh`, `pnr/scripts/pv_nets.tcl` | Looks up the net at each error box with `dbQuery` on the database (read-only), prints the antenna and via rules of the tech LEF |
| `pnr/run_pv_lvs.sh`, `pnr/scripts/pv_lvs_netlist.tcl` | Writes the source Verilog from the database (read-only), generates empty modules for the macros from the LEF, creates a `rules.pvl` with the black box, runs LVS (section 4.3) |

The run directories are `pnr/run_pv_*`, already in `.gitignore`. Commands for the V1 layout:

```sh
PV_DB=pnr/run_soc_p9/DBS/route_trim.enc.dat PV_TAG=v1pins bash pnr/run_pv_stream.sh
PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins bash pnr/run_pegasus.sh
PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins PV_FLOW=ant bash pnr/run_pegasus.sh
PV_DB=pnr/run_soc_p9/DBS/route_trim.enc.dat PV_TAG=v1pins bash pnr/run_pv_nets.sh
PV_DB=pnr/run_soc_p9/DBS/route_trim.enc.dat \
  PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins bash pnr/run_pv_lvs.sh
```

Each step runs in under 2 minutes (DRC 49 seconds, antenna 31 seconds, LVS 1 minute 52 seconds). On the server, the `LD_LIBRARY_PATH` of the Cadence suite contains the Xcelium libraries, which break `python3` with `_Py_LegacyLocaleDetected`, so the scripts call `env -u LD_LIBRARY_PATH python3`.

## 3. SRAM macro without GDS

The `sram_2k_macro` macro has no GDS and no CDL. For DRC and antenna:

1. The GDS of the final stream-out (`soc_top_final.gds`) only references the cell `sram_2k_macro` with no content, and Pegasus stops immediately: `missing_reference exception for cell "sram_2k_macro"`. Pegasus 24.1 has no option to ignore missing cells.
2. Re-exporting with `streamOut -outputMacros` gives the macro a shape from the LEF (pins and OBS blockage). The PDK map file puts `LEFPIN` and `LEFOBS` of each layer on the same GDS layer, so the Metal1-3 OBS becomes one 80 × 100 µm metal sheet over every Metal3 signal pin of the macro. Pegasus reads this as real metal: DRC reports width and wide-metal spacing errors at the macro edge, and antenna treats all macro pins as connected together through that sheet.
3. The version used for reporting: the map file drops 9 `LEFOBS` lines, so the macro keeps only its pins. Pins are real metal that wires connect to, while OBS is only guidance for the router. The inside of the macro cannot be checked because there is no GDS.

## 4. Results on the final V1 layout (`route_trim`, 26 Nov)

| Check | Innovus | Pegasus, macro with OBS | Pegasus, macro with pins only |
| --- | ---: | ---: | ---: |
| DRC | 0 | 60 (29 at the macro edge) | **32** |
| Antenna | 0 | 737 (630 at the macro edge) | **23** |
| LVS | not available | | **MATCH** (macro is a black box) |

### 4.1 DRC: 32 stacked-via errors

| Rule | Errors | Description in the deck |
| --- | ---: | --- |
| `VIAk.X.3_VIAk.X.4` | 24 | A via stack from Metal1 to Metal6 must have 2 or more vias at every level |
| `VIAk.X.3_VIAk.X.4_2` | 8 | Same rule, second case |

- All 32 error boxes are on signal nets, none on a VDD or VSS via. About half belong to the boot ROM logic (`u_imem_u_rom/...`), the rest are in the core, accelerator and bus.
- Example, net `u_imem_u_rom/n_172`: the upper levels use 2-cut vias (`M3_M2_2x1_VH_E` to `M7_M6_2x1_VH_E`), the lowest level is the single-cut via `M2_M1_HV`.
- Innovus reports 0 because the tech LEF (`gsclib045_tech.lef`) has only a `MINIMUMCUT` rule by wire width and no rule for via stacks. NanoRoute does not know this rule.
- Possible fix (not tried): make NanoRoute prefer multi-cut vias and convert single-cut vias to double-cut vias after route, then re-run Pegasus.

### 4.2 Antenna: 23 errors

| Rule | Errors | Threshold |
| --- | ---: | --- |
| `ANT.4.M5` | 10 | Metal5 area / gate area ≤ 475 |
| `ANT.4.M7` | 9 | Metal7, same threshold |
| `ANT.4.M6` | 4 | Metal6, same threshold |

The nets that have wire on exactly the violating layer in each error box (`nets_filtered.txt`). One box may contain wires of 2-3 nets running in parallel, so the table counts by error box:

| Group | Errors | Nets |
| --- | ---: | --- |
| Output wires of the GPIO synchronizer | 12 | `FE_OFN*_u_gpio_in_s2_*` (bits 0, 2, 4, 5, 7, 8, 9, 11, 12, 14, 18), Metal5 and Metal7 wires 200-300 µm long. Two boxes also have parallel wires of `n_2398`, `n_9211` and `s_wdata_2` |
| Connections to the SRAM macro | 3 | `u_dmem_u_arr_n_35`, `u_dmem_u_arr_n_67`, `u_imem_u_sram_u_arr_n_35` |
| Other signal nets | 8 | `n_4960` and `n_7586` (one shared box), buffer `rst_n_sync_BAR`, `i2c_sda_oe`, `n_7509`, 4 Metal6 nets (`n_2161`, `n_2865`, `n_1550`, `n_2977`) |

- The threshold in the tech LEF (`ANTENNAAREARATIO 475`) equals the deck threshold. The difference between Innovus and Pegasus lies in how gate area and diodes are computed: Innovus takes them from the cell LEF (which has `ANTENNACUMDIFFAREARATIO` by diffusion), Pegasus measures on the shapes in the GDS. This is a hypothesis, not verified.
- The 3 errors connected to the macro are inconclusive: the GDS has only the macro pins and no diffusion inside, so Pegasus cannot see the protection inside the macro.
- Possible fix (not tried): enable NanoRoute antenna fixing (layer jumping, `ANTENNA` diodes), then re-run Pegasus.

### 4.3 LVS: MATCH

How the two compared sides are built:

| Side | Content |
| --- | --- |
| Layout | The pin-only macro GDS of section 3 (`soc_top_pv.gds`), Pegasus extracts transistors and nets |
| Source | `saveNetlist -includePowerGround -includePhysicalInst -excludeLeafCell -excludeCellInst {FILL1 … FILL64}` on the same database, plus an empty Verilog module `sram_2k_macro` generated from the LEF pins, plus `gsclib045.cdl` |
| Rules | A wrapper `rules.pvl`: `layout_path`, `layout_primary`, `lvs_black_box sram_2k_macro -source_layout`, then `include` of the original `pvlLVS.rul` deck |

Pegasus 24.1 reads Verilog directly with `-source_verilog`, so `v2lvs` (not available on the server) is not needed. The black box means Pegasus does not compare the inside of the macro, only the macro pins and the nets connected to each pin.

Result (`soc_top.lvsrpt.cls`):

| Item | Layout | Source | Mismatch |
| --- | ---: | ---: | ---: |
| Transistors after reduction (MP, MN, parallel, series) | 196,713 | 196,713 | 0 |
| `sram_2k_macro` macros (black box, 79 pins) | 8 | 8 | 0 |
| `soc_top` pins | 109 | 109 | 0 |
| Nets | 65,775 | 65,775 | 0 |

Extraction is clean, ERC is empty. Three errors were met on the way to this result, recorded so that V2 does not meet them again:

1. **Missing layout labels.** The deck leaves `layout_path` and `layout_primary` empty, and `pegasus -p` reports `No input layout specified`. The script writes these two lines into `rules.pvl`.
2. **Filler.** The first run mismatched by 0 : 21,058, exactly the total number of FILL1-FILL64 fillers in the source Verilog. Fillers have no transistors, so nothing is extracted on the layout side, while the source side still keeps one instance per filler. The script removes fillers from the source Verilog. Decap, tap and `ANTENNA` diode cells have devices so they are kept, and those devices all match.
3. **Macro buses.** The first version declared the macro stub as a CDL subckt with per-bit pins (`A[0]`...`A[9]`). Innovus connects the macro by whole bus (`.A({...})`), Pegasus could not match them and left the A, D, Q buses of all 8 macros floating (24 warnings `NVN-13267 ... Connection replaced by floating net`). The result still said MATCH but the connections into the macro were not really compared. The script now generates an empty Verilog module with buses (`input [9:0] A`, `input [31:0] D`, `output [31:0] Q`), and prints the number of `NVN-13267` warnings (must be 0) after each run.

The report also has the line `[INFO] Unconnected Corresponding Top Cell Pin(s) Exists`. The only pin not connected to any cell is `i2c_scl_i`: the I2C master does not support clock stretching, so it does not read the SCL level (`rtl/periph/i2c_apb.v`, `rtl/bus/soc_top.v` has `unused_i2c`). The pin exists on both sides and they match, so this is information, not an error.

Limitation: the inside of the macro cannot be checked because there is no GDS and no CDL. LVS only proves that every macro pin connects to the same net as in the netlist.

## 5. Appendix

`appendix/pv_signoff_v1/`:

| Directory | Content |
| --- | --- |
| `drc/` | Main run (macro with pins only): `summary.txt`, `result.sum`, `pegasus.log`, `rules.pvl`, `soc_top.drc.ascii` |
| `ant/` | Antenna: same set of files, `soc_top.ant.ascii` |
| `drc_obs/` | First run (macro with OBS), for comparison: `summary.txt`, `result.sum` |
| `nets/` | `nets_filtered.txt` (nets with wire on the violating layer at each error box), `tech_lef_rules.txt` |
| `lvs/` | `rules.pvl`, `pegasus.log`, `result.sum` (ERC), `soc_top.lvsrpt` (extraction), `soc_top.lvsrpt.cls` (comparison), `soc_top.lvsrpt.cps` |

Not put in the repo: GDS, the LVS source Verilog (netlist), CDL, and the PDK decks.

## 6. V2 layout (150 MHz, `route_drcfix`, 2 Dec)

Database `pnr/run_soc_v2_p6p667/DBS/route_drcfix.enc.dat` (old core, 6.667 ns period), read-only, tag `v2p6667`. Same scripts as above.

| Check | V1 (`route_trim`) | V2 |
| --- | ---: | ---: |
| DRC | 32 | 50, same stacked-via type (`VIAk.X.3_VIAk.X.4` 33, `_2` 10, `_3` 6, `_4` 1), 0 at the macro edge |
| Antenna | 23 | 396, about 274 boxes on the VSS grid (section 6.2) |
| LVS | MATCH | MATCH (after adding layers to the map, section 6.1) |

### 6.1 The PDK map stops at Metal9

`gpdk045_v_6_0/soce/streamOut.map` has no line for Metal10, Metal11, Via9, Via10, so `streamOut` silently drops every shape on those layers. V1 does not route up to Metal10, so this did not show. The V2 router uses Metal10 and Metal11 for some nets (`n_8383` has a 40 µm Metal11 segment, `n_4536`, `n_9599`). The first LVS run reported `Connectivity Mismatches`: transistors and macros all matched, nets mismatched 67,843 : 67,840, exactly 3 `OPEN`s on these 3 nets. Innovus `verifyConnectivity -net` reports 0 errors for all 3, because the database still has all the wires.

The Pegasus deck has all the layers (`pvlLVS.rul`: `layer_def Metal10 1029`, `Metal11 1030`, `Via9 1060`, `Via10 1061`; layer map of the run: GDS 152, 162, 151, 161). `pnr/run_pv_stream.sh` now adds these 4 layers to the map copy, copying the Metal9 and Via8 lines and renaming them with new GDS numbers. With this map LVS gives MATCH, and DRC and antenna do not change.

The official GDS `out_soc_v2_p6p667/soc_top.gds` was written with the PDK map, so it also lacks these wire segments.

### 6.2 Antenna on the VSS grid

V1 has no antenna errors on VSS. In V2, about 274 error boxes have VSS wire on exactly the violating layer (ANT.4.M5 to M9, ANT.5.V4 to V8), for example the outer VSS ring at x = 8.5 and the Metal8 stripes at x = 27.5. The power grids of both builds are made with the same commands (`addRing`, `addStripe`, `sroute`).

Neither build has TIEHI/TIELO cells: 137 constant pins (mostly the `SE` pins of the `TLATNTSCA` clock gating cells) are connected by Innovus straight to VSS with ordinary wires. In V1 these wires reach only Metal3. In V2 one wire goes up to Metal5: pin `RC_CG_HIER_INST118/RC_CGIC_INST/SE` (`TLATNTSCAX3`, pin at (375.54; 104.91)) connects by a Metal3 wire to (373.3; 105.165), then through an `M4_M3` + `M5_M4` via stack into the VSS ring around the macro on Metal5 (error box `ANT.5.V4` (372.5; 8.51) – (373.5; 123.51)). From Metal5 until the Metal8 stripes connect down to the followpin, this part of the VSS grid touches transistor gates without being connected to diffusion, so Pegasus compares the metal area of the whole grid segment with the gate area of one pin.

Possible fix (not tried): insert TIEHI/TIELO cells (`setTieHiLoMode`, `addTieHiLo` after place) so constant pins are not routed directly into the power grid.

### 6.3 Attempts to fix stacked vias, and the new V2 layouts (4 Dec)

Same scripts, reading the databases read-only (`via_opt_run2`, `pnr/run_soc_<tag>`). Macro positions are read from the Innovus log of each run. Three full PnR runs (`_ctrl`, `_via_high`, `_via_res`) use the same 2 Dec 6.667 ns netlist as `route_drcfix`, a 420 × 420.7 µm core, `SKEW` 0.050, following `3978e11` (route below Metal10, TIE cells), and differ only in the via option (`docs/implementation/place_and_route.md` section 9). Pegasus for `_ctrl` was run with these scripts (`pnr/run_pv_{drc,ant,lvs}_ctrl`) and its summary was re-read on 5 Dec.

| Layout | Method | DRC `VIAk` (`_X.4`, `_2`, `_3`, `_4`) | Antenna | LVS |
| --- | --- | ---: | ---: | --- |
| `route_drcfix` (section 6) | Baseline | 50 (33, 10, 6, 1) | 396 | MATCH |
| `route_viaopt`, tag `v2via` | `routeDesign -viaOpt` after route on `route_drcfix` (`pnr/scripts/via_opt_eco.tcl`) | 55 (33, 11, 9, 2) | 396 | MATCH |
| **`_ctrl`** (selected V2 layout) | Full PnR, no via option, database `route.enc` | **40** (`_X.4` 27, `_2` 11, other rules 2) | **49** | MATCH |
| `_via_high`, tag `v2vh` | Full PnR with `VIA_EFFORT=high`, database `route.enc` | **108** (61, 34, 12, 1) | **49** | MATCH |
| `_via_res`, tag `v2vr` | Like `_via_high`, plus `VIA_RESERVE=1` (`-routeReserveSpaceForMultiCut`, `-routeConcurrentMinimizeViaCountEffort high`, `99c7111`), final database `route_drcfix.enc` | **130** (76, 46, 7, 1) | **49** | MATCH |

- `route_viaopt`: the old error stacks remain (for example (24.06; 200.315), (41.66; 212.335)), with 5 more errors. LEC g2g, static IR and dynamic IR of this layout are in `docs/implementation/ir_drop.md` sections 9 and 10.
- `_ctrl` (no via option) has 40 errors, fewer than the 50 of `route_drcfix`. Adding `VIA_EFFORT=high` raises it to 108, and adding `VIA_RESERVE=1` as well raises it to 130. Increasing the multi-cut via effort, or reserving space for multi-cut vias during route, makes the via stack rule worse, because this rule only catches stacks going from Metal1 up to Metal6 that have a single-cut `M2_M1` level, and the router does not know the rule. All errors are in the standard-cell area, 0 at the macro. Each configuration was run only once.
- `_ctrl`, `_via_high` and `_via_res`: antenna 49 in all three (396 before). The errors on the VSS grid of section 6.2 are gone, as expected with TIE cells. For `_via_high`: `ANT.4.M7` 31, `ANT.4.M5` 13, `ANT.4.M3` 3, `ANT.4.M4` 1, `ANT.4.M6` 1, 8 boxes near the macro and 41 boxes in the standard-cell area.
- All three: LVS MATCH. LEC g2g, static IR and dynamic IR of `_ctrl` and `_via_high` are in `docs/implementation/ir_drop.md` section 10, under the layouts following `3978e11`.

Conclusion (4 Dec): the Pegasus DRC, antenna and LVS flow with a black-box macro runs on every layout of the project. LVS is always MATCH. The remaining DRC errors belong to a single via stack rule that the tech LEF does not describe, so NanoRoute cannot avoid it, and the NanoRoute via options make this rule worse. `_ctrl` was selected as the V2 layout, and the final PnR does not set `VIA_EFFORT` or `VIA_RESERVE`. The remaining `VIAk` errors are **40** (V1: 32), recorded in the report.

### 6.4 Still open

- LEC g2g (PASS, 4078 Equivalent), static IR (2.42 mV at activity 0.5) and EM (could not be checked because the PDK lacks EM data) of `route_drcfix`: `docs/implementation/ir_drop.md` section 9.
- The appendix of the V2-13 layout `_v2_12` was added in section 7 and `appendix/pv_signoff_v2_12/`.

## 7. V2-13 layout `_v2_12` (10 Dec)

Database `pnr/run_soc_v2_12/DBS/route.enc.dat` (PnR on the frozen V2 netlist `31de447`, 6.667 ns, 1 core, 8 macros, `_ctrl` configuration: 420.0 × 420.7 µm core, `SKEW=0.050`, `TOP_LAYER=9`, with TIE cells, `VIA_EFFORT` and `VIA_RESERVE` not set). Run with the same script chain `pnr/run_pv_stream.sh`, `pnr/run_pegasus.sh` (DRC and antenna), `pnr/pv_drc_report.py` and `pnr/run_pv_lvs.sh` with `PV_TAG=v2_12`.

| Check | Innovus (`out_soc_v2_12`) | Pegasus `_ctrl` | Pegasus `_v2_12` |
| --- | ---: | ---: | ---: |
| DRC | 0 | 40 (`VIAk`) | **57** (`VIAk`: `_X.4` 37, `_2` 13, `_3` 6, `_4` 1) |
| Antenna | 0 | 49 | **27** (6 near the macro, 21 in the std-cell area) |
| LVS | not available | MATCH | **MATCH** (`ERC Empty`, `Extraction Clean`) |

- **DRC (57 errors):** 0 errors at the macro edge, all 57 errors are in the standard-cell area and all belong to the same via stack rule group `VIAk.X.3_VIAk.X.4` as V1 and `_ctrl` (sections 4.1 and 6.3).
- **Antenna (27 errors):** almost halved from the 49 of `_ctrl`, consisting of `ANT.4.M7` (10), `ANT.4.M5` (8), `ANT.4.M6` (6), `ANT.4.M4` (2), `ANT.4.M3` (1). No errors remain on the VSS grid.
- **LVS (`MATCH`, 1 minute 39 seconds, `soc_top.lvsrpt.cls`):** 0 fillers in the source Verilog, 0 `NVN-13267` warnings, a total of 213,108 elements after reduction matching exactly on both sides:

| Item | Layout | Source | Mismatch |
| --- | ---: | ---: | ---: |
| Transistors after reduction (MP, MN, parallel, series) | 213,100 | 213,100 | 0 |
| `sram_2k_macro` macros (black box, 79 pins) | 8 | 8 | 0 |
| `soc_top` pins | 109 | 109 | 0 |
| Nets | 72,264 | 72,264 | 0 |

- **Filler and well-tap (verified 10 Dec for the V2 PPA table):** the post-route report shows `Density: 85.724% (100.000% with Fillers)` on `_v2_12` (and `81.022% / 100.000%` on `_ctrl`), meaning `FILL1` to `FILL64` fill 100% of every row. Direct inspection of `gsclib045_macro.lef` shows the library has no standalone well-tap cell (only `ANTENNA`, `FILL1..64`, `TIEHI`, `TIELO`), and in `gsclib045.cdl` every standard cell connects the PMOS/NMOS bulk directly to `VDD`/`VSS` (the library integrates the tap in each cell, so `addWellTap` is not needed).
- **Appendix:** the text reports of `_v2_12` are stored in `appendix/pv_signoff_v2_12/` (`drc/`, `ant/`, `lvs/`). GDS, source netlists and PDK files are not put in the repo.

## 8. Submitted layout `s63eco3` (17 Dec)

Same frozen RTL `31de447`. The netlist was synthesized again at 6.3 ns, placed and routed at 6.667 ns, then fixed with ECO rounds for antenna (including the clock net `CTS_60` and `gpio_oe[0]`), `max_tran` and hold. Same Pegasus flow and rule decks as section 7, SRAM macros as black boxes.

| Check | Innovus | Pegasus `_v2_12` (section 7) | Pegasus `s63eco3` |
| --- | ---: | ---: | ---: |
| DRC | 0 | 57 (`VIAk`) | **0** (562 rules checked) |
| Antenna | 0 | 27 | **0** (37 rules checked) |
| LVS | not available | MATCH | **MATCH** (`ERC Empty`, `Extraction Clean`) |

- No waivers are used. 0 results at the macro edge and 0 in the standard-cell area.
- LVS took 1 minute 28 seconds. 2 cells match (`soc_top` with 109 pins and `sram_2k_macro` with 79 pins as a black box), 0 mismatches.
- The layout passes the full Pegasus rule set, which closes the open items of section 7.
- **How the `VIAk` errors were removed:** in the first ECO round (`s63` to `s63eco`, Pegasus DRC from 61 to 0) the ECO script reads the Pegasus DRC results, lists the nets with a via stack error, limits their top routing layer to Metal5 (`VIA_CAP=5`) and reroutes them with `ecoRoute`. A net that stays at Metal5 or below cannot have a Metal1 to Metal6 stack, so `VIAk.X.3_VIAk.X.4` has no result left. Unlike `VIA_EFFORT` and `VIA_RESERVE` (section 6.3), this only changes the layers of the failing nets, not how NanoRoute picks vias in the whole design (`appendix/signoff_s63eco3/pnr/eco_summary.txt`, `docs/final_results/charts/C08_drc_antenna_reduction.csv`).
- **Appendix:** the text reports are in `appendix/signoff_s63eco3/pegasus/` (`drc/`, `ant/`, `lvs/`). GDS, source netlists and PDK files are not put in the repo.

