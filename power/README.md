# Power and IR drop analysis (Voltus)

| File | Content |
| --- | --- |
| `ir_static.tcl` | Static IR drop of `soc_top` in Innovus/Voltus, following the course lab section 3.2 |
| `run_ir.sh` | Run `ir_static.tcl` with `innovus -batch` and summarise the result. `IR_EM=1` also enables average-current EM (the PDK has no EM limit, `docs/implementation/ir_drop.md` section 9) |
| `ir_dyn.tcl` | Vectorless dynamic IR drop (`dynamic_vectorless`, `era_dynamic`) of `soc_top` |
| `run_ir_dyn.sh` | Run `ir_dyn.tcl` with `innovus -batch`, reusing the source files of `run_ir.sh` |
| `voltus_collect.sh` | Read-only: collect database, library and QRC paths on the server |
| `run_power_post.sh`, `power_post.tcl` | Post-layout power per testcase (layout SPEF, SAIF from gate-level simulation). Run `bash power/run_power_post.sh`, the table is in `power/run_post/summary.md` |

How to run, the results of 20 Nov, sign-off on the final layout of 26 Nov, dynamic IR drop (section 10) and limits: `docs/implementation/ir_drop.md`. Power per testcase uses SAIF from gate-level simulation, see `docs/implementation/power_results.md`. The `run*/` folders are ignored.
