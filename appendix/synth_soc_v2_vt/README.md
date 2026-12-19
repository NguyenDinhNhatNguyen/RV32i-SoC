# Genus `soc_top` with HVT and LVT at 6.667 ns (09 Dec, Phát, V2-20)

Same RTL (`31de447`) and period as `appendix/synth_soc_v2_12/` (standard library). The analysis is in `docs/implementation/timing_results.md` section 10.5.

| Directory | Extra library | `SYN_LEAKAGE` | Cells swapped | WNS (ps) | With macros (µm²) | Leakage (mW) | Total Genus (mW) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `hvt_p6p667` | `gsclib045_hvt` slow | 1 | 19,305 HVT | 0.0 | 133,068 | 0.0106 | 0.888 |
| `lvt_p6p667` | `gsclib045_lvt` slow | 0 | 20,715 LVT | +0.4 | 126,288 | 0.0164 | 1.139 |

Standard library reference: 128,419 µm², leakage 0.0110 mW, total 1.092 mW. Power is Genus vectorless, for relative comparison only.
