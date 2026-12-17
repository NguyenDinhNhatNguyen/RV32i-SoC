# Post-layout performance, area and energy comparison

Written on 16 Dec. This table converts the project results into four metrics: MIPS, MIPS/mm², MIPS/mW and pJ/instruction, and places them next to PicoRV32 and Ibex. The kGE area and CoreMark/MHz of the two reference cores are taken from `docs/evaluation/core_comparison.md`. Every project number comes from reports already in `appendix/`, with no tool re-run.

**[TBD: final version]** The V2 column uses the V2 ECO layout (14 Dec). If the submitted layout changes, replace this column according to `docs/report/soc.md` section Y.14.6.

## 1. Method

| Metric | Formula | Note |
| --- | --- | --- |
| MIPS | f / CPI | f is the sign-off frequency. CPI is taken from CoreMark on `soc_top` |
| MIPS/mm² | MIPS / area | Three area levels: die, core (core box), standard cells only |
| pJ/instruction | P × CPI / f_measured | P is measured at a 10 ns clock, so f_measured = 100 MHz |
| MIPS/mW | 1000 / (pJ/instruction) | Equals instructions per nJ, almost independent of frequency |

- **CoreMark CPI** = 1,040,707 cycles / 922,375 instructions = **1.128** (`docs/evaluation/ppa_results.md` section 4, GLS `soc_top`, rv32im). V1 and V2 use the same 3-stage core, so the CoreMark cycle counts are the same (`appendix/gls_soc_v2_12_sdf/bench/summary.txt`: 1,040,708 cycles).
- **Power is measured at 100 MHz, not at the sign-off frequency.** pJ/instruction and MIPS/mW are computed at that same 100 MHz. At 147 MHz, dynamic power scales with f, so the energy per instruction stays almost the same. Leakage is only about 0.02 mW (under 2% of the total), so the deviation due to leakage is negligible.
- **One core.** The submitted build does not enable the second core (`CORE1=0`).
- **The die area includes 8 SRAM macros (32 KB) and the boot ROM.** Die = core 420.0 × 420.7 µm plus 15 µm per side for the power ring, which is 450.0 × 450.7 µm = 0.2028 mm². The 8 macros take 64,000 µm², about 32% of the die.

## 2. Project table (V1 and V2)

| Metric | V1 (`route_trim`) | V2 ECO [TBD: final version] |
| --- | ---: | ---: |
| Sign-off frequency | 100 MHz (10 ns) | 147.1 MHz (6.8 ns) |
| CoreMark CPI | 1.128 | 1.128 |
| **MIPS** | **88.6** | **130.3** |
| Die (mm²) | 0.2028 | 0.2028 |
| Core (mm²) | 0.1767 | 0.1767 |
| Standard cells after layout (mm²) | 0.0718 | 0.0829 |
| **MIPS/mm², by die** | **437** | **643** |
| MIPS/mm², by core | 502 | 738 |
| MIPS/mm², standard cells only | 1,234 | 1,573 |
| CoreMark power, zero-delay SAIF (mW) | 0.907 | 1.041 (`_v2_12`, before ECO) |
| CoreMark power, SAIF with SDF (mW) | Not available | 1.333 |
| **pJ/instruction**, zero delay | **10.23** | **11.74** |
| pJ/instruction, with SDF | | **15.04** |
| **MIPS/mW**, zero delay | **97.7** | **85.1** |
| MIPS/mW, with SDF | | 66.5 |

Sources:
- Frequency: `docs/report/soc.md` sections Y.14.6 and Y.14.7.
- Standard cell area: V1 `docs/implementation/place_and_route.md` section 6, V2 `docs/report/soc.md` section Y.14.6.
- V1 power: `docs/implementation/power_results.md` section 9.
- V2 power: `appendix/power_soc_v2_12/` (zero delay, with SDF) and `appendix/v2_13_eco/gls_power/`.

Notes:

- V2 raises MIPS by 47% through frequency, with CPI unchanged. The die is unchanged, so MIPS/mm² by die also rises by 47%.
- **Compare V1 with V2 only with the same kind of SAIF.** With the same zero-delay SAIF, V2 spends about 15% more energy per instruction than V1 (11.74 versus 10.23 pJ), because the standard cells are 15% larger (ECO, a stronger clock tree and drive cells to run at 147 MHz). The 15.04 pJ figure with SDF is higher mainly because of glitches (`docs/implementation/power_results.md` section 10.3), and should not be compared directly with the 10.23 pJ of V1.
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

- The V2 sign-off frequency leaves 22 ps of setup slack and 12 ps of hold slack (`docs/report/soc.md` section Y.14.6). The MIPS above are MIPS at the sign-off frequency, not F_max.
- CoreMark ran only 3 iterations (`docs/evaluation/benchmarks.md`), so the CPI belongs to this measurement and is not an official CoreMark score.
- MIPS is computed from the RISC-V instructions of CoreMark, not DMIPS. Other programs give a different CPI: Dhrystone 1.240, `soc_fw` 1.142 (`docs/evaluation/ppa_results.md` section 4).
- The die area includes all 8 SRAM macros. A design with less SRAM would have a higher MIPS/mm² by die without a better core. When comparing with another design, use the standard-cells-only column or the core kGE.
- The PDK has only slow and fast libraries, no typical one. Power is at the slow corner.
