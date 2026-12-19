# Genus `soc_top` with the LVT library (03 Dec, Phát, V2-20)

`synth_soc.tcl` with `SYN_EXTRA_LIBS` set to `gsclib045_lvt/timing/slow_vdd1v0_basicCells_lvt.lib` (same 0.9 V, 125 °C corner as the standard library). Run in a separate clone at commit `1f52040`, one directory per run. The analysis is in `docs/implementation/timing_results.md` section 9.2.

| Directory | Core | Period (ns) | WNS (ps) | With macros (µm²) | Total Genus power (mW) |
| --- | --- | --- | --- | --- | --- |
| `c3_p4p5` | 3-stage | 4.5 | 0.0 | 127,659 | 1.610 |
| `c3_p4p0` | 3-stage | 4.0 | 0.0 | 128,847 | 1.785 |
| `c3_p3p6` | 3-stage | 3.6 | -5.0 | 131,533 | 1.989 |
| `c5_p4p0` | 5-stage (`CORE5=1`) | 4.0 | 0.0 | 139,978 | 2.614 |

The non-LVT reference on the same RTL is in `appendix/synth_soc_v2_core_compare/` and `docs/implementation/timing_results.md` section 8. Power is Genus vectorless, for relative comparison only.
