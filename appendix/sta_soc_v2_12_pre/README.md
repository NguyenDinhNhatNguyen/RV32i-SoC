# Pre-layout Tempus of the V2 netlist (09 Dec, Phát, V2-12)

Tempus 4 views (`VIEWS=cross`), ideal clock, the SDC is the `soc_run.sdc` of each Genus run (6.667 ns). The analysis is in `docs/implementation/timing_results.md` section 10.2.

| Directory | Netlist | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `c3` | V2-12 single core (`appendix/synth_soc_v2_12/`, `31de447`) | -0.036 | -0.144 | +5.188 | -0.041 |
| `core1` | Phúc's dual core `CORE1=1` (9 macros, `b3f4b25`) | -0.065 | -0.151 | +5.060 | -0.042 |

Negative hold and removal are normal before CTS.
