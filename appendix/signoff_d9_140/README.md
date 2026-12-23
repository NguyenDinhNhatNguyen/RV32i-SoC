# D9: two cores, 140 MHz

All numbers below are read from the reports in this folder.

| Check | Result |
| --- | --- |
| Tempus with SI, setup / hold (ns) | 0.052 / 0.001 |
| Tempus with SI, recovery / removal (ns) | 5.071 / 0.022 |
| Pegasus DRC / antenna / LVS | 0 / 0 / MATCH |
| GLS with SDF, max | 96 passed, 0 failed |
| GLS with SDF, min | 96 passed, 0 failed |
| LEC, RTL to Genus mapped netlist | 6600 equivalent, 0 non-equivalent, 0 abort, PASS |
| LEC, mapped netlist to layout | 6600 equivalent, 0 non-equivalent, 0 abort, PASS |
| IR drop VDD static / dynamic (mV) | 1.78 / 21.20 |
| IR drop VSS static / dynamic (mV) | 1.79 / 21.50 |

Power (SAIF from GLS with SDF, mW and uJ):

| Case | Cycles | Leakage | Internal | Switching | Total | Energy |
|------|-------:|--------:|---------:|----------:|------:|-------:|
| `dual_work_one` | 335680 | 0.03054327 | 1.48777324 | 1.57576978 | 3.09408629 | 7.4187 |
| `dual_work_wfi` | 336245 | 0.02348140 | 1.47581337 | 1.59739429 | 3.09668906 | 7.4375 |
| `dual_work_two` | 184225 | 0.03123786 | 2.20627190 | 2.41253034 | 4.65004010 | 6.1190 |
| `dual_work_dma` | 177620 | 0.03132878 | 2.20537669 | 2.34214072 | 4.57884618 | 5.8092 |
| `dhrystone_rv32im` | 382281 | 0.03144903 | 1.11381126 | 1.12906417 | 2.27432446 | 6.2102 |
| `coremark_rv32im` | 1114217 | 0.03075256 | 1.17802538 | 1.20822530 | 2.41700324 | 19.2362 |

Innovus verifyConnectivity: 15 IMPVFC-94 warnings, zero-length VDD wires on Metal7 at the top macro ring edge, no open net. Pegasus DRC 0 and LVS MATCH on the same layout.

Limits: OCV and EM are not checked, the SRAM is a black box in LVS and LEC with one timing corner.
check_timing:  uncons_endpoint Unconstrained signal arriving at end point 968. SDF annotation: `gls/*/sdf_annotate.txt`.

SI: Tempus log lines in `sta_si/si_log.txt`. `SI=1` with `sta/scripts/sta_soc.tcl` turns the same option on.

![D9 blocks](../../docs/figures/d9_140_blocks_legend.png)

![D9 routed layout](../../docs/figures/d9_140_layout.png)

The 15 white crosses at the top edge are IMPVFC-94 warnings: zero-length VDD wires on Metal7.
