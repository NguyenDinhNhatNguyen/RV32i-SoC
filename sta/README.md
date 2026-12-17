# STA (Tempus)

Tempus scripts for `soc_top`. They run only on the university server. The `run*/` folders are ignored.

| File | Content |
| --- | --- |
| `scripts/sta_soc.tcl` | STA of `soc_top` on the Genus netlist (before layout) or on the post-route netlist with SPEF. Corners follow `pnr/scripts/mmmc.view`, checks setup, hold, recovery and removal |
| `scripts/sdf_soc.tcl` | Write the hold-corner (`av_hold`) and setup SDF of the post-layout netlist from the netlist and SPEF, for two-corner gate-level simulation (`make sdf-soc-hold`, `docs/implementation/gate_level_simulation.md` section 9) |

Run: `make sta-soc` (after `make synth-soc`), or `make sta-soc SPEF=<file> NETLIST=<file> SDC=<file>` for the post-route version, all paths absolute. Reports go to `sta/run_soc/pre/` or `sta/run_soc/spef/`, or to `STA_OUT=<absolute folder>` so the previous run is not overwritten. The command deletes the old `summary.txt` before it runs. The 100 MHz sign-off uses `soc.sdc` with `SOC_PERIOD` 10 ns, created as described in `docs/implementation/flow_guide.md` (line "Sign-off at another period"). After layout, `UNC_SETUP` and `UNC_HOLD` (ns) replace the clock uncertainty of `soc.sdc` with a jitter-only value, because a propagated clock already carries the real skew (empty keeps the V1 value, and `summary.txt` records the value used). Add `VIEWS=cross` for a cross-corner check: setup and recovery are also checked on the fast library, hold and removal also on the slow library, and `summary.txt` takes the worst value of all views. Results are in `docs/implementation/timing_results.md` sections 1, 5 and 6. How to run and the criteria: `docs/implementation/flow_guide.md` section 2, results are recorded in `docs/implementation/timing_results.md`.
