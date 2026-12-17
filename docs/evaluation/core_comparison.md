# Comparison with other RISC-V cores

Compares `rv32_core` with three open-source RV32 cores: PicoRV32, Ibex and SERV. PicoRV32 was run through the same Genus flow as this project (19 Nov). The Ibex and SERV figures are published numbers, converted to the same unit (kGE).

**Status (25 Nov):** done. The numbers in this table feed the PPA table and the evaluation and comparison write-up.

## 1. Conversion method

- **kGE** = standard cell area / NAND2X1 area / 1000. In GPDK45 (`slow_vdd1v0`), NAND2X1 = 1.026 µm² (410.4 µm² for 400 cells in `appendix/core_signoff/synthesis/gates.rpt`). Same calculation as `scripts/ppa_table.py`.
- **Performance:** CoreMark/MHz and DMIPS/MHz, both per-MHz figures that do not depend on frequency.
- **Performance per area:** CoreMark/MHz divided by kGE (or DMIPS/MHz divided by kGE).
- `rv32_core` figures: Genus 28 Oct (`appendix/core_signoff/`), IM configuration, 8-entry BTB. CoreMark and Dhrystone on `tb_core` (zero-wait-state memory, `docs/evaluation/benchmarks.md` line 42) and on `soc_top`.

## 2. Comparison table

| Core | Configuration | ISA | Area (kGE) | Area source | CoreMark/MHz | DMIPS/MHz | CPI |
|-----|----------|-----|----------------:|-----------------|-------------:|----------:|----:|
| **`rv32_core`** | 3-stage, 8-entry BTB, multiply and divide | RV32IM | **29.46** | Genus 21.1, GPDK45, 20 ns | **3.22** (tb_core), 3.21 (soc_top) | **0.93** (tb_core), 0.88 (soc_top) | 1.09 (CoreMark, soc_top) |
| PicoRV32 | default | RV32I | 17.54 | Genus, same flow | - | - | about 4 |
| PicoRV32 | I (barrel shifter, IRQ) | RV32I | 20.72 | Genus, same flow | - | - | about 4 |
| PicoRV32 | IM (fast multiply, divide) | RV32IM | 28.78 | Genus, same flow | - | 0.516 | 4.1 (Dhrystone) |
| Ibex | micro | RV32EC | 16.85 (about 15) | Ibex README: Yosys (commercial estimate) | 0.904 | - | - |
| Ibex | small, 3-cycle multiply | RV32IMC | 26.60 (about 24) | as above | 2.47 | - | - |
| Ibex | maxperf, 1-cycle multiply, branch target ALU, writeback stage | RV32IMC | 32.48 (about 30) | as above | 3.13 | - | - |
| Ibex | maxperf-pmp-bmfull, adds B and 16 PMP regions | RV32IMCB | 66.02 (about 61) | as above | 3.13 | - | - |
| SERV | minimal, bit-serial | RV32I (M, C optional) | 2.1 | SERV README: "typical CMOS" | - | - | about 32 to 64 |

Notes:
- PicoRV32: DMIPS/MHz and CPI are from the PicoRV32 README (with `ENABLE_FAST_MUL`, `ENABLE_DIV`, `BARREL_SHIFTER`, using the look-ahead interface). Without look-ahead it drops to 0.305 DMIPS/MHz, CPI 5.232. The README has no CoreMark figure.
- Ibex: CoreMark/MHz measured on Ibex Simple System. The Yosys area uses a latch-based register file. The numbers in brackets are lowRISC estimates for a commercial flow.
- SERV: the README gives area only, no performance. CPI comes from SERV measurement papers: a single-phase instruction takes about 32 cycles plus fetch time, a two-phase instruction about 64 cycles, and a store was measured at about 69 cycles.

## 3. Performance per area

| Core | CoreMark/MHz / kGE | DMIPS/MHz / kGE |
|-----|-------------------:|----------------:|
| **`rv32_core`** (IM) | **0.109** | **0.032** (tb_core), 0.030 (soc_top) |
| Ibex small (IMC) | 0.093 (Yosys), 0.103 (commercial) | - |
| Ibex maxperf (IMC) | 0.096 (Yosys), 0.104 (commercial) | - |
| Ibex micro (EC) | 0.054 | - |
| PicoRV32 IM | - | 0.018 |

## 4. Observations

- **Versus PicoRV32 (same flow, directly comparable):** same RV32IM, nearly the same area (29.46 versus 28.78 kGE, 2.4% larger). DMIPS/MHz is about 1.7 times higher (0.88 to 0.93 versus 0.516) because the CPI is about 1.1 versus about 4. Performance per area is about 1.7 times higher.
- **Versus Ibex (published numbers, approximate comparison):** `rv32_core` has CoreMark/MHz (3.22) on par with Ibex maxperf (3.13) and higher than Ibex small (2.47). Its area of 29.46 kGE lies between small and maxperf. Performance per area is on par with or slightly above Ibex (0.109 versus 0.093 to 0.104).
- **Versus SERV:** SERV is about 14 times smaller (2.1 kGE) but each instruction takes about 32 to 64 cycles, so it is about 30 to 60 times slower at the same clock. SERV suits simple control, not computation.
- Most of the `rv32_core` area is flops: 2163 `DFFRHQX1` flops take 13,254 µm² (44% of the core). The register file alone has 992 flops, about 6 kGE. Converting the register file to latches as Ibex does is the largest area reduction available.

## 5. Limits of the comparison

- Only PicoRV32 ran through the same flow and library. The Ibex and SERV numbers come from other flows and libraries, so the kGE values are comparable only approximately (the difference can be 10 to 20%, like the gap between the Yosys and commercial figures of Ibex).
- Ibex has the compressed C extension and `rv32_core` does not. C instructions make code smaller but affect CoreMark/MHz little.
- CoreMark depends on the compiler and flags. This project uses GCC 16 (`docs/evaluation/benchmarks.md`), while Ibex Simple System uses the lowRISC toolchain.
- `rv32_core` uses a flop register file with reset, Ibex uses latches. The lower Ibex area is therefore partly due to the register file style, not only the architecture.
- Power is not compared, because the sources do not publish power under the same conditions. The `soc_top` power per testcase is in `docs/implementation/power_results.md`.

## 6. Sources

- PicoRV32: `ref/picorv32` commit `ef203c2`, Genus in `appendix/synth_picorv32/`, `docs/implementation/timing_results.md` section 3. README: https://github.com/YosysHQ/picorv32
- Ibex README (configuration table): https://github.com/lowRISC/ibex
- SERV README (resource table): https://github.com/olofk/serv
- SERV CPI: arXiv 2304.05837 (per-instruction CPI measured on the compliance tests), arXiv 2509.08193 (32 cycles for a single-phase instruction, about 64 for a two-phase one).
