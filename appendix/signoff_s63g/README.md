# s63g: one core, 150 MHz, ECO of s63eco3 (4 cells, eco_cells.txt)

All numbers below are read from the reports in this folder.

| Check | Result |
| --- | --- |
| Tempus with SI, setup / hold (ns) | 0.001 / 0.005 |
| Tempus with SI, recovery / removal (ns) | 4.702 / 0.029 |
| Pegasus DRC / antenna / LVS | 0 / 0 / MATCH |
| GLS with SDF, max | 87 passed, 0 failed |
| GLS with SDF, min | 87 passed, 0 failed |
| LEC, RTL to Genus mapped netlist | 4285 equivalent, 0 non-equivalent, 0 abort, PASS |
| LEC, mapped netlist to layout | 4285 equivalent, 0 non-equivalent, 0 abort, PASS |
| IR drop VDD static / dynamic (mV) | 1.07 / 18.90 |
| IR drop VSS static / dynamic (mV) | 1.12 / 12.40 |

Power (SAIF from GLS with SDF, mW and uJ):

| Case | Cycles | Leakage | Internal | Switching | Total | Energy |
|------|-------:|--------:|---------:|----------:|------:|-------:|
| `coremark_rv32im` | 1040708 | 0.02041201 | 1.01385048 | 1.07837071 | 2.11263320 | 14.6561 |
| `dhrystone_rv32im` | 378276 | 0.02089074 | 0.90823022 | 0.94121114 | 1.87033210 | 4.7162 |
| `accel_bench_rv32im` | 186673 | 0.02006253 | 0.99708568 | 1.03512845 | 2.05227666 | 2.5538 |

Limits: OCV and EM are not checked, the SRAM is a black box in LVS and LEC with one timing corner.
check_timing:  uncons_endpoint Unconstrained signal arriving at end point 716. SDF annotation: `gls/*/sdf_annotate.txt`.

SI: Tempus log lines in `sta_si/si_log.txt`. `SI=1` with `sta/scripts/sta_soc.tcl` turns the same option on.
