# Post-layout performance, area and energy comparison

Written on 16 Dec. This table converts the project results into four metrics: MIPS, MIPS/mm², MIPS/mW and pJ/instruction, and places them next to PicoRV32 and Ibex. The kGE area and CoreMark/MHz of the two reference cores are taken from `docs/evaluation/core_comparison.md`. Every project number comes from reports already in `appendix/`, with no tool re-run.

The final column uses the submitted layout `s63eco3` (17 Dec, `docs/evaluation/ppa_results.md` section 0).

## 1. Method

| Metric | Formula | Note |
| --- | --- | --- |
| MIPS | f / CPI | f is the sign-off frequency. CPI is taken from CoreMark on `soc_top` |
| MIPS/mm² | MIPS / area | Three area levels: die, core (core box), standard cells only |
| pJ/instruction | P × CPI / f_measured | P is measured at a 10 ns clock, so f_measured = 100 MHz |
| MIPS/mW | 1000 / (pJ/instruction) | Equals instructions per nJ, almost independent of frequency |

- **CoreMark CPI** = 1,040,707 cycles / 922,375 instructions = **1.128** (`docs/evaluation/ppa_results.md` section 4, GLS `soc_top`, rv32im). V1 and V2 use the same 3-stage core, so the CoreMark cycle counts are the same (`appendix/gls_soc_v2_12_sdf/bench/summary.txt`: 1,040,708 cycles).
- **Power at 100 MHz versus 150 MHz.** To keep the comparison with V1 on the same clock window, the main 100 MHz rows use a 10 ns clock (`f_measured = 100 MHz`). For `s63eco3`, CoreMark power was also measured directly at the 150 MHz sign-off frequency (`6.666 ns`, SDF SAIF): 2.097 mW and 15.77 pJ/instruction (63.4 MIPS/mW), matching the 100 MHz energy per instruction (15.85 pJ) within 0.5% because leakage is only about 0.02 mW (under 1.5% of total power).
- **One core.** The submitted build does not enable the second core (`CORE1=0`).
- **The die area includes 8 SRAM macros (32 KB) and the boot ROM.** Die = core 420.0 × 420.7 µm plus 15 µm per side for the power ring, which is 450.0 × 450.7 µm = 0.2028 mm². The 8 macros take 64,000 µm², about 32% of the die.

## 2. Project table (V1 and final layout)

| Metric | V1 (`route_trim`) | Final (`s63eco3`) |
| --- | ---: | ---: |
| Sign-off frequency | 100 MHz (10 ns) | 150 MHz (6.667 ns) |
| CoreMark CPI | 1.128 | 1.128 |
| **MIPS** | **88.6** | **132.9** |
| Die (mm²) | 0.2028 | 0.2028 |
| Core (mm²) | 0.1767 | 0.1767 |
| Standard cells after layout (mm²) | 0.0718 | 0.0870 |
| **MIPS/mm², by die** | **437** | **656** |
| MIPS/mm², by core | 502 | 753 |
| MIPS/mm², standard cells only | 1,234 | 1,529 |
| CoreMark power, zero-delay SAIF (mW) | 0.907 | Not measured |
| CoreMark power, SAIF with SDF, 100 MHz (mW) | Not available | 1.405 |
| CoreMark power, SAIF with SDF, 150 MHz (mW) | Not available | 2.097 (`s63g`: 2.113) |
| **pJ/instruction**, zero delay (100 MHz) | **10.23** | Not measured |
| pJ/instruction, with SDF (100 MHz / 150 MHz) | | **15.85** / **15.77** (`s63g`: 15.89 at 150 MHz) |
| **MIPS/mW**, zero delay (100 MHz) | **97.7** | Not measured |
| MIPS/mW, with SDF (100 MHz / 150 MHz) | | 63.1 / 63.4 (`s63g`: 62.9, computed as 1000 / 15.89) |

Sources:
- Frequency: `docs/report/soc.md` sections Y.14.6 and Y.14.7, `appendix/signoff_s63eco3/sta_p6p667/` (`setup +0.022 ns`, `hold +0.019 ns` at 6.667 ns).
- Standard cell area: V1 `docs/implementation/place_and_route.md` section 6, `s63eco3` `appendix/signoff_s63eco3/pnr/area.rpt` (151,000.7 µm² total minus 64,000 µm² macros = 87,000.7 µm²).
- V1 power: `docs/implementation/power_results.md` section 9.
- `s63eco3` power: `appendix/signoff_s63eco3/gls_power/power_100mhz/summary.md` (1.405 mW, 14.6220 µJ / 922,375 = 15.85 pJ) and `appendix/signoff_s63eco3/gls_power/power_150mhz/summary.md` (2.097 mW, 14.5482 µJ / 922,375 = 15.77 pJ), also summarized in `docs/final_results/tables/official_numbers.xlsx`.

Notes:

- `s63eco3` raises MIPS by 50% over V1 through frequency, with CPI unchanged. The die is unchanged, so MIPS/mm² by die also rises by 50%.
- **The energy figures are not like for like.** V1 was measured with a zero-delay SAIF and `s63eco3` with an SDF-annotated SAIF, which includes glitches (`docs/implementation/power_results.md` section 10.3).
- Power is measured at the slow corner (0.9 V, 125 °C), Innovus, SAIF from GLS. This is the most pessimistic corner for timing, not a typical corner for power.

## 3. Versus PicoRV32 and Ibex

The two reference cores have no published frequency and power figures in the same technology and under the same conditions as this project. The table below therefore compares **per MHz** and **core only** (no SRAM, bus or peripherals), the only part that is comparable.

| Core | ISA | Core area (kGE) | CoreMark/MHz | DMIPS/MHz | MIPS/MHz (= 1 / CPI) | CoreMark/MHz / kGE | Source |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| **`rv32_core`** (this project) | RV32IM | **29.46** | **3.21** (`soc_top`) | **0.88** (`soc_top`) | **0.887** (CoreMark) | **0.109** | Genus GPDK45, `appendix/core_signoff/` |
| PicoRV32 IM | RV32IM | 28.78 | Not published | 0.516 | 0.244 (Dhrystone, CPI 4.1) | | Same Genus flow as this project, CPI from README |
| Ibex small | RV32IMC | 26.60 (about 24) | 2.47 | | Not published | 0.093 (0.103) | Ibex README, Yosys (commercial estimate) |
| Ibex maxperf | RV32IMC | 32.48 (about 30) | 3.13 | | Not published | 0.096 (0.104) | as above |

- At the same frequency, `rv32_core` executes about 3.6 times more instructions than PicoRV32 (0.887 versus 0.244 instructions per cycle) with nearly the same area. PicoRV32 needs about 4 cycles per instruction on average.
- The CoreMark/MHz of `rv32_core` is on par with Ibex maxperf and higher than Ibex small. Performance per kGE is on par with or slightly above Ibex. Details and limits are in `docs/evaluation/core_comparison.md` sections 4 and 5.
- **MIPS/mW and pJ/instruction of PicoRV32 and Ibex: no figures under the same conditions.** Published power measurements use other technologies (22 nm, 130 nm) and other voltages. Comparing them with the 45 nm numbers of this project would be off by several times, so the table is left empty instead of converting.

## 4. Limits

- The submitted `s63eco3` layout leaves 22 ps of setup slack and 19 ps of hold slack at 150 MHz (`6.667 ns`, 4-view Tempus base). The MIPS above are MIPS at the sign-off frequency, not F_max.
- CoreMark ran only 3 iterations (`docs/evaluation/benchmarks.md`), so the CPI belongs to this measurement and is not an official CoreMark score.
- MIPS is computed from the RISC-V instructions of CoreMark, not DMIPS. Other programs give a different CPI: Dhrystone 1.240, `soc_fw` 1.142 (`docs/evaluation/ppa_results.md` section 4).
- The die area includes all 8 SRAM macros. A design with less SRAM would have a higher MIPS/mm² by die without a better core. When comparing with another design, use the standard-cells-only column or the core kGE.
- The PDK has only slow and fast libraries, no typical one. Power is at the slow corner.
