# Place and route

Innovus scripts. They run only on the lab server.

| File | Content |
| --- | --- |
| `scripts/config.tcl` | PDK paths, libraries, power net names |
| `scripts/mmmc.view` | Slow and fast corners for MMMC |
| `scripts/run_all.tcl` | Full flow: floorplan, power, place, CTS, route, checks. Select the block with the `TOP` variable (`accel_wrapper` or `soc_top`) |
| `scripts/soc_floorplan.tcl` | SoC floorplan: default core 405 × 405 µm (override with `CORE_W`, `CORE_H`), 8 SRAM macros, pin plan, power plan. A ninth macro `u_core1_imem` (if present) is placed at the end of the IMEM row, and the script stops with `ERROR` when the core is narrower than the macro row |
| `scripts/estimate_die.py` | Die size estimate |
| `run_signoff_reports.sh`, `scripts/signoff_reports.tcl` | Write the 8 sign-off reports (design, clock trees, QoR, constraint violations, power, DRC, connectivity, antenna) from the final layout database, read-only. On the server: `bash pnr/run_signoff_reports.sh` |
| `scripts/pd08_vss_fix.tcl` | Record of the `VSS` grid fix commands applied to `_p9` on 26 Nov. Re-running it saves to a new database and does not overwrite `route_trim.enc` |
| `run_pv_stream.sh`, `scripts/pv_stream.tcl` | Write the GDS for Pegasus from the routed database, read-only: `streamOut -outputMacros`, a map without the macro `LEFOBS` lines, plus Metal10, Metal11, Via9, Via10 |
| `run_pegasus.sh` | Pegasus DRC (`PV_FLOW=drc`) or antenna (`PV_FLOW=ant`) with the PDK PVL deck, prints a per-rule summary |
| `run_pv_lvs.sh`, `scripts/pv_lvs_netlist.tcl` | Pegasus LVS with the SRAM macro as a black box, source netlist written from the database |
| `run_pv_nets.sh`, `scripts/pv_nets.tcl` | Look up the net at each Pegasus DRC and antenna error box, print the antenna and via rules of the tech LEF |
| `pv_drc_report.py` | Read the Pegasus ASCII result file, count errors per rule, separate errors at the macro edge. On the server run `env -u LD_LIBRARY_PATH python3 -I` |
| `scripts/via_opt_eco.tcl` | Try replacing single vias with multi-cut vias on a routed database for the Pegasus rule `VIAk.X.3_VIAk.X.4` (3 Dec). Reads `VIA_DB`, writes to `VIA_OUT`, leaves the source database untouched (`docs/implementation/place_and_route.md` section 9) |

Run: `make pnr-accel` or `make pnr-soc`. The `run*/` and `out*/` folders are ignored. The netlists, SPEF, SDF and GDS in `out*/` are built from the university library and are never committed. Copy only text reports into `appendix/`. Guide: `docs/implementation/flow_guide.md`, SoC floorplan: `docs/design/floorplan.md`, Pegasus: `docs/implementation/physical_verification.md`.

Official layout (18 Nov): `make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7` on the STA netlist, results and ECO steps in `docs/implementation/place_and_route.md` section 6. The final layout (26 Nov) is `pnr/run_soc_p9/DBS/route_trim.enc` after the sign-off fixes, GDS `pnr/out_soc_p9/soc_top_final.gds` (`docs/implementation/place_and_route.md` section 8).

Running at another core size: for example `make pnr-soc TAG=_p9_412 CORE_W=412.0 CORE_H=413.8` (run of 26 Nov on the official netlist, compared in `docs/implementation/place_and_route.md` section 7). Results go to `pnr/out_soc_p9_412` and `pnr/run_soc_p9_412`, the default run is not touched. Copy reports with `make save-pnr-soc TAG=_p9_412`. The core size for a given utilization is computed by `pnr/scripts/estimate_die.py`.

Environment variables for V2 (28 Nov): `SKEW` (CTS skew target, default 0.080 ns), `FIX_FANOUT` (default 1: `setOptMode -fixFanoutLoad true` and `set_ccopt_property max_fanout`, so Innovus fixes max fanout like Genus, `0` keeps the old `_p9` behaviour), `MAX_FANOUT` (default 32, equal to `soc.sdc`). The `_p9` layout has 134 max-fanout violations, all on buffers inserted by Innovus (`FE_OFC*`, reset tree, ICG outputs, CTS buffers), while the Genus netlist has none.

`UNC_SETUP`, `UNC_HOLD` (2 Dec, default empty): replace the clock uncertainty of `soc.sdc` after CTS with a jitter-only value, because a propagated clock already carries the real skew. Empty keeps 0.15 / 0.08 ns as in V1. Same meaning in `sta/scripts/sta_soc.tcl`. Tried on the 150 MHz layout on 3 Dec (0.05 / 0.03 ns): setup went from -0.038 to +0.062 ns (`docs/implementation/timing_results.md` section 9.1).

`TOP_LAYER` (3 Dec, default 9): highest metal layer the router may use (`setNanoRouteMode -routeTopRoutingLayer`, `setRouteMode -earlyGlobalMaxRouteLayer`). The PDK stream-out map only reaches Metal9, so wires on Metal10 and Metal11 are lost in the GDS and LVS reports opens. `TOP_LAYER=11` keeps the old behaviour. Check in the log: the line `NR-eGR ... layer range [2, 9]`.

Tie cells (3 Dec, always on): `setTieHiLoMode` and `addTieHiLo` after `timeDesign -preCTS`. Pins tied to a constant (for example the `SE` pin of the clock gating cells) go through `TIEHI` and `TIELO` instead of connecting straight to the power grid, because the Pegasus antenna deck counts pins tied straight to `VSS` as errors (`docs/implementation/place_and_route.md` section 9).
