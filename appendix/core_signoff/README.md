# `rv32_core` core sign-off

Genus, Conformal LEC and Xcelium GLS reports of the core (`ENABLE_M=1`, 8-entry BTB, clock gating on), copied from the server. How to run it and the server fixes are in `docs/implementation/core_synthesis.md` sections 6 and 7, and D-042 in `docs/design/core_decisions.md`.

## Main results

| Step | Result |
| --- | --- |
| Genus | 20 ns clock, WNS +320.7 ps, TNS 0. 9974 cells (2221 sequential), area 30226 µm². Power 0.219 mW |
| LEC | 2199 Equivalent, 0 Non-equivalent, 68 Abort (DFFs of the multiplier and divider, no Ultra license) |
| GLS | 49/49 PASS (rv32ui and rv32um) on the netlist with SDF, 20 ns clock |

The Genus reports were generated on 28 Oct, the synthesis run that already had the 5 flop-keeping attributes (D-042). LEC and GLS ran on 30 Oct on the netlist of that run.

The LEC table 2199/0/68 is in the full log [`lec/lec.txt`](lec/lec.txt), copied from `syn/out_core/lec.txt` on the server.

## File list

`synthesis/` (Genus 21.10, `slow_vdd1v0`, PVT 0.9 V 125 °C):

| File | Content |
| --- | --- |
| `run_info.txt` | Run parameters: period, clock gating, BTB, WNS |
| `qor.rpt` | Summary of slack, cell count, area |
| `area.rpt` | Area per instance |
| `gates.rpt` | Count and area of each cell type |
| `power.rpt` | Leakage, internal and switching power per group |
| `clock_gating.rpt` | Clock gating statistics |
| `timing.rpt` | Critical path |
| `timing_paths.rpt` | More timing paths to see the slack distribution |
| `timing_lint.rpt` | SDC constraint check (input, output, clock) |
| `post_syn_design_lint.rpt` | `check_design` after synthesis |

`lec/` (Conformal 24.1):

| File | Content |
| --- | --- |
| `lec_verification.rpt` | Verification report. Compare Results says ABORT because of 68 abort points, no Non-equivalent |
| `lec_unmapped.rpt` | Unmapped points, which are unreachable ICG latches |
| `lec.txt` | Full log of `make lec-core`: key point mapping, Compared points table (2199 Equivalent, 68 Abort), run time |

`gls/` (Xcelium 24.03, 2 logs picked out of 49 tests):

| File | Content |
| --- | --- |
| `rv32ui-p-add.log` | `add` test on the netlist with SDF, PASS |
| `rv32um-p-mul.log` | `mul` test on the netlist with SDF, PASS |

No netlist, SDF or any GPDK45 file is included.
