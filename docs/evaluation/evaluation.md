# Results evaluation and future directions

> This evaluation describes the V1 baseline layout (100 MHz). The submitted layout is `s63eco3` at 150 MHz with Pegasus DRC 0, antenna 0 and LVS MATCH (`docs/evaluation/ppa_results.md` section 0).

Evaluation of the final `soc_top` results against the course requirements, comparison with similar designs, and future directions. Figures are taken from the existing result documents, no tool was re-run. Each figure names its source file and section. Dated 26 Nov.

## 1. Summary

- **100 MHz signoff** on the final `route_trim` layout: Tempus 4 views, setup +0.977 ns, hold +0.020 ns, recovery +7.434 ns, removal +0.023 ns, 0 violations (`docs/implementation/timing_results.md` section 6).
- **F_max** about 200 MHz after synthesis and about 110.8 MHz after layout (minimum period 9.023 ns). The two figures are measured on two different netlists and must not be compared directly (section 6). The 100 MHz signoff has about 10% margin (`docs/implementation/timing_results.md` sections 4 and 6).
- **Area:** standard cells 58.66 kGE after synthesis, 69.98 kGE after layout, plus 64,000 µm² of SRAM macros. Chip core 420 × 420.7 µm, density 63.7% outside the macros. `rv32_core` alone is 29.46 kGE (`docs/evaluation/ppa_results.md` sections 1 and 2).
- **Post-layout power** over 8 testcases: 0.580 to 0.965 mW, EPI 8.69 to 11.59 pJ/instruction. CoreMark 0.907 mW and 10.23 pJ/instruction (`docs/implementation/power_results.md` section 9, `docs/evaluation/ppa_results.md` section 4).
- **Performance:** CPI 1.094 on CoreMark, 3.210 CoreMark/MHz, 0.882 DMIPS/MHz. At 100 MHz that is 321 CoreMark and 88.2 DMIPS (`docs/evaluation/benchmarks.md`, `docs/evaluation/ppa_results.md` section 1).
- **Clean signoff:** LEC 0 Non-equivalent, GLS with SDF 71/71 PASS at both the max and min corners, DRC 0, antenna 0, connectivity clean, largest IR drop 1.69 mV against a 45 mV limit (section 2).

## 2. Mandatory requirements check

The requirement list follows `spec/requirements.md`.

| Requirement | Result | Evidence |
| --- | --- | --- |
| Required architecture: RV32I core, SRAM hard macro, accelerator, interconnect, Timer, UART, GPIO | Pass. 3-stage RV32IM core, 8 `sram_2k_macro` macros (16 KB IMEM, 16 KB DMEM), 4 × 4 accelerator over APB, Timer, UART, GPIO | `rtl/`, `docs/evaluation/ppa_results.md` section 1. Testcase `soc` (UART, GPIO, timer, interrupt) PASS at gate level (`docs/implementation/power_results.md` section 2, `docs/implementation/gate_level_simulation.md` section 5.1) |
| GPDK 45 nm, minimum frequency 50 MHz | Pass, 100 MHz signoff (2 times the requirement) | `docs/implementation/timing_results.md` sections 5 and 6 |
| RTL design and functional verification | Pass. `isa-core` 472/472, `fw-soc` 131/131, `fw-soc-c` 2/2 | `docs/design/branch_prediction.md` section 7, `docs/implementation/power_results.md` section 6 |
| Design constraints | Pass. `soc.sdc`, the only unconstrained pins are the `SE` pin of the ICGs and the `RN` pin of constant flops, both harmless | `syn/constraints/`, `docs/implementation/timing_results.md` sections 1 and 5 |
| Synthesis, gate-level optimization, reports | Pass. Genus 9 ns, setup +0.7 ps, 4068 flops, 136 ICGs, 0 DRV, 0 latches, 0 scan flops | `docs/implementation/timing_results.md` sections 4 and 5, `appendix/synth_soc_e60437a/` |
| Gate-level check: timing | Pass. Tempus before layout at 10 ns, setup +0.978 ns. Hold −0.141 ns because of the ideal clock, fixed by Innovus after CTS | `docs/implementation/timing_results.md` section 5, `appendix/sta_soc_p9/` |
| Gate-level check: equivalence | Pass with a note. 3965 Equivalent, 1 Non-equivalent (`clk_cnt_reg[15]` of the SPI, proven to be always 0), 112 Abort in the multiplier and divider because of a missing Conformal_Ultra license | `docs/implementation/equivalence_checking.md` section 4, `appendix/lec_soc/run5_seqeff/` |
| Gate-level check: function | Pass. Zero-delay GLS 71/71 PASS | `docs/implementation/gate_level_simulation.md` section 5.1 |
| Physical design, reports | Pass. Layout `_p9`, 420 × 420.7 µm, 71,800 µm² standard cells, density 63.7%, skew 0.112 ns after CTS and 0.131 ns on the final layout (slow corner) | `docs/implementation/place_and_route.md` section 6, `appendix/pnr_soc_p9/` |
| Timing signoff | Pass. 4 views, 10 ns: setup +0.977, hold +0.020, recovery +7.434, removal +0.023 ns | `docs/implementation/timing_results.md` section 6, `appendix/sta_soc_p9_trim/` |
| Equivalence signoff | Pass. Synthesized netlist against the post-ECO netlist and the final layout netlist: 4078 Equivalent, 0 Non-equivalent, 0 Abort, `PASS` | `docs/implementation/equivalence_checking.md` section 4, `appendix/lec_soc/g2g/`, `appendix/lec_soc/g2g_lec05/` |
| Functional signoff (GLS with SDF) | Pass. 71/71 PASS at the max corner (slow, `av_setup`) and the min corner (fast, `av_hold`), cycle count equal to RTL, 0 violations after reset release | `docs/implementation/gate_level_simulation.md` sections 8.5 and 9.4, `appendix/gls_soc_sdf/`, `appendix/gls_soc_sdf_minmax/` |
| Design rule and connectivity signoff | Pass. DRC 0, antenna 0, connectivity has no issues after fixing the `VSS` grid. No LVS (section 7) | `docs/implementation/place_and_route.md` section 8, `appendix/pnr_soc_p9/trim/` |
| Electrical signoff (IR drop) | Pass. Largest VDD drop 0.693 mV (activity 0.1) and 1.69 mV (activity 0.5), limit 45 mV, 0 violations | `docs/implementation/ir_drop.md` section 7, `appendix/ir_drop_trim/` |
| Results evaluation, comparison with similar designs | Pass. PPA table, comparison with PicoRV32, Ibex, SERV, this document | `docs/evaluation/ppa_results.md`, `docs/evaluation/core_comparison.md` |
| CLEAN design, meeting function and frequency | Pass according to the signoff rows above | The rows above |
| Report contains every step, script, report and log in the appendix | Reports and logs of each step are in `appendix/`. The PDF report is in preparation | `appendix/`, `spec/requirements.md` |

## 3. Bonus items

| Item | Measured result or evidence | Source |
| --- | --- | --- |
| PPA optimization (F_max, CPI, IPC, power per testcase, EPI, area, GE, density) | All metrics are available, see the table "Mapping to the PPA bonus items of the requirements" | `docs/evaluation/ppa_results.md` section 7 |
| Core extension: RV32IM | CoreMark/MHz from 1.260 (rv32i) to 3.210 (rv32im) on `soc_top`. riscv-tests rv32um PASS at RTL and GLS | `docs/evaluation/benchmarks.md` (frozen RTL), `docs/implementation/gate_level_simulation.md` section 5.1 |
| Core extension: interrupts | External, timer, software interrupts, WFI sleep (D-024, D-025, D-038). The accelerator irq version receives exactly 64 interrupts | `docs/design/core_decisions.md`, `docs/evaluation/benchmarks.md` section Accelerator speedup |
| Core extension: branch prediction (8-entry BTB) | CoreMark/MHz +7.7%, DMIPS/MHz +7.1% (rv32im, `soc_top`) | `docs/design/branch_prediction.md` section 3 |
| Core extension: UART bootloader | Loads IMEM and DMEM, multiple segments, CRC-32, ROM 143/256 words. `sim-boot` 7/7 PASS | `docs/design/core_decisions.md` D-039, D-040 |
| Extra peripherals: SPI, PWM, I2C | Genus: `spi_apb` 619.4 µm², `pwm_apb` 1,377.6 µm², `i2c_apb` 835.5 µm². Testcases `spi_pwm` and `i2c` PASS at gate level, 0.6919 and 0.6161 mW after layout | `docs/implementation/timing_results.md` section 3, `docs/implementation/power_results.md` sections 2 and 9 |
| DMA | `dma_apb` 2,318.8 µm². Testcase `dma` PASS at gate level, 12,539 cycles, 0.7541 mW after layout | `docs/implementation/timing_results.md` section 3, `docs/implementation/power_results.md` sections 5 and 9 |
| Interrupt-driven accelerator | 16 × 16 matrix multiply: the irq version is 20.60 times faster than software (rv32i) and 1.44 times (rv32im). The core sleeps with WFI while waiting | `docs/evaluation/benchmarks.md` (frozen RTL) |

### 3.1 Three optional extension blocks (`EXTRA=1`)

Added 09 Dec, with area, LEC and the causes of two differences added 11 Dec. Measurements are from 07 and 08 Dec, LEC from 10 Dec. Source files are in `appendix/extra_blocks_v2/` (abbreviated `xb/`), and the run conditions and the RTL source of the netlists are recorded in `xb/README.md`.

**Function.**

| Block | Purpose |
| --- | --- |
| `ipc_fifo_apb` | 4-word queue between two cores, with a threshold interrupt |
| `sha256_apb` | Hardware SHA-256 hashing, used by the boot ROM `boot_sec.S` to check the image at boot (secure boot) |
| `pmu_apb` | Turns off the two blocks above with enable bits, counts the WFI sleep cycles of core 1 |

Details are in `report/core.md` section X.11 and `spec/periph.md` sections 14 to 16. All three are **off by default** (opt-in) and enabled with `EXTRA=1`. The default build keeps the same boot ROM, 12 APB slots and 7 interrupt sources, so the final layout and the figures in sections 1, 2 and 4 are not affected.

**Verification.**

| Level | Result | Source |
| --- | --- | --- |
| RTL | `fw-soc` and `sim-boot` results with `EXTRA=1` | `report/core.md` section X.11 |
| Gate level, full | Zero-delay GLS on the `EXTRA=1` netlist: 79/79 PASS (including riscv-tests, firmware, `soc_fw_rv32im`) | `xb/gls_extra_on_79.txt` |
| Gate level, 3 dedicated tests | `ipc_fifo` 247 cycles, `pmu` 370 cycles, `sha256` 1,667 cycles, all 3 PASS | `xb/gls_extra_on_saif3.txt` |
| Netlist against RTL | Conformal LEC of RTL `main` (with `fbf81ab`, `EXTRA=1`) against netlist `out_soc_extra_on`: 5,193 Equivalent (71 PO, 5,114 DFF, 8 BBOX), 0 Non-equivalent, 119 Abort (`u_core` 69, `u_apb` 50). `sha256_apb`, `ipc_fifo_apb`, `pmu_apb` have no Non-equivalent or Abort points | `xb/lec_extra_on/` |

- According to the reflog, these netlists were synthesized from `d7044c2` (branch `extra-features`, `xb/README.md`). LEC shows that netlist `out_soc_extra_on` is equivalent to the frozen RTL when `EXTRA=1`, except for the 119 Abort points. So the 79/79 GLS and the power figures below apply to the frozen RTL.
- The Aborts in the multiplier/divider and `u_apb` also appear in the single-core LEC run (section 10.6 of `docs/implementation/timing_results.md`). LEC has not been run on the off netlist `out_soc_extra_off`.

**Area (Genus `soc_top`, macros included).** Taken from the `soc_top` row in `area.rpt` of each `syn/out_*` (`xb/genus_area_runs.txt`). Percentages are against the off build with the same period and the same core count (calculated).

| Configuration | `syn/` directory | Area (µm²) | Against off build |
| --- | --- | ---: | ---: |
| 1 core, 4.8 ns, off | `out_soc_extra_off` | 135,121 | |
| 1 core, 4.8 ns, all 3 on | `out_soc_extra_on` | 146,982 | +11,862 (+8.8%) |
| 1 core, 4.8 ns, `ipc_fifo_apb` only | `out_only_IPC_FIFO_p4.8` | 136,005 | +884 (+0.7%) |
| 1 core, 4.8 ns, `sha256_apb` only | `out_only_SHA256_p4.8` | 145,084 | +9,963 (+7.4%) |
| 1 core, 4.8 ns, `pmu_apb` only | `out_only_PMU_p4.8` | 134,877 | −244 (−0.2%) |
| 1 core, 6.667 ns, off | `out_off_6667` | 128,419 | |
| 1 core, 6.667 ns, all 3 on | `out_on_6667` | 140,364 | +11,945 (+9.3%) |
| 2 cores (`CORE1=1`), 6.667 ns, off | `out_c1_off_6667` | 171,604 | |
| 2 cores, 6.667 ns, all 3 on | `out_c1_on_6667` | 184,227 | +12,623 (+7.4%) |
| 2 cores, 6.667 ns, IPC and PMU only | `out_c1_ipcpmu_6667` | 174,116 | +2,513 (+1.5%) |

- In the 4.8 ns on build, the 3 blocks alone are `sha256_apb` 9,761, `ipc_fifo_apb` 1,446, `pmu_apb` 351 µm², summing to 11,557 µm² (calculated). The rest of the increase, 305 µm² (calculated), is outside the 3 blocks.
- `out_repeat_on` (a rerun of the on build) gives exactly 146,982.435 µm², the same as `out_soc_extra_on`, so Genus gives the same result for the same inputs.
- The PMU-only build is 244 µm² smaller than the off build, although `pmu_apb` alone takes 348 µm². When the RTL changes, Genus optimizes the rest of `soc_top` differently, so differences of a few hundred µm² cannot be attributed to a single block. Summing the increases of the 3 single-block builds gives 10,603 µm² (calculated), less than the 11,862 µm² of the all-on build.
- With 2 cores, the absolute increase is almost the same as with 1 core but the percentage is lower because the base is larger. `out_c1_ipcpmu_6667` is not in the job-queue log, so its commit is unknown (`xb/README.md`).
- These figures match the table in `spec/periph.md` section 16.1 after rounding.

**Flops and timing (Genus `soc_top`, 1 core).** The Genus summary in `xb/genus_gls_power_runs.txt` has the flop count, ICG count and WNS.

| Configuration, 4.8 ns | Flops | ICG | WNS (ps) |
| --- | ---: | ---: | ---: |
| Off (`soc_extra_off`) | 4,276 | 142 | 0.0 |
| All 3 on (`soc_extra_on`, the rerun `repeat_on` gives the same numbers) | 5,303 | 156 | 0.0 |
| `ipc_fifo_apb` only | 4,453 (+177) | 149 | 0.0 |
| `sha256_apb` only | 5,092 (+816) | 147 | 0.0 |
| `pmu_apb` only | 4,314 (+38) | 144 | 0.0 |
| All 3 on, `SHA_ROUND_CYCLES=2` (`on_rc2`) | 5,336 | 157 | 0.0 |

- Turning on all 3 adds 1,027 flops (+24.0%, calculated). The blocks individually sum to 1,031 flops (calculated). `sha256_apb` accounts for most of it.
- `on_rc2` has 33 more flops than the normal build, matching the 32-bit `t1_q` and the 1-bit `ph_q` (`rtl/periph/sha256_apb.v`).
- At 6.667 ns both builds pass: off WNS 0.1 ps, on WNS 0.1 ps.

Genus period sweep, WNS (ps):

| Period (ns) | 1 core, off | 1 core, on | 2 cores (`CORE1=1`), off | 2 cores, on |
| --- | ---: | ---: | ---: | ---: |
| 4.4 | −444.4 | −588.1 | −1,035.7 | −931.3 |
| 4.5 | −356.5 | −307.7 | | |
| 4.6 | −168.0 | −224.2 | −878.4 | −791.0 |
| 4.7 | −69.1 | −126.2 | | |
| 4.8 | 0.0 | 0.0 | −826.7 | −533.5 |
| 6.667 | 0.1 | 0.1 | 0.0 | 0.1 |

- With 1 core, both builds pass at 4.8 ns. Below 4.8 ns the on build is sometimes worse and sometimes better (4.5 ns), so the difference is within the run-to-run variation of Genus. With 2 cores, the on build is even better at all 3 points.
- At 4.4 ns, `SHA_ROUND_CYCLES=2` (`e1rc2_p4.4`) gives −595.1 ps, not better than the 1-cycle build (−588.1 ps). Splitting the SHA `T1` path in two does not improve WNS, so `sha256_apb` is not on the critical path.
- 2 cores at 6.667 ns: off 6,589 flops, on 7,616 flops.
- The `_hvt` runs are discarded because `hvt_cells=0` makes them invalid (`xb/README.md`).

Source: `xb/genus_gls_power_runs.txt`.

**Whole-SoC power (Genus, slow corner, 10 ns, SAIF from GLS).** CoreMark and Dhrystone do not use the 3 blocks, so the increase is the cost of the 3 blocks while idle.

| Benchmark | Build | Cycles | Leakage (mW) | Total (mW) | Energy (µJ) |
| --- | --- | ---: | ---: | ---: | ---: |
| CoreMark rv32im | Off | 1,121,245 | 0.0199 | 0.5539 | 6.2108 |
| CoreMark rv32im | On | 1,121,256 | 0.0201 | 0.5611 | 6.2918 |
| Dhrystone rv32im | Off | 387,778 | 0.0207 | 0.4874 | 1.8900 |
| Dhrystone rv32im | On | 387,789 | 0.0210 | 0.4960 | 1.9233 |

- CoreMark increases by 0.0072 mW (+1.3%, calculated), Dhrystone by 0.0086 mW (+1.8%, calculated). Energy increases by +1.3% and +1.8% (calculated).
- The on build runs 11 more cycles in both benchmarks. The cause is the boot ROM, not the 3 blocks. Checked on 11 Dec with `make bench-soc` on RTL `main` (`bbb72c7`) on a local machine, with `EXTRA=0` and `EXTRA=1`. The CoreMark and Dhrystone hex files are identical between the two builds. All 6 runs PASS and the on build takes exactly 11 more cycles and 8 more instructions:

| Run on RTL | Cycles, off | Cycles, on | instret, off | instret, on |
| --- | ---: | ---: | ---: | ---: |
| `coremark_rv32im` M1W1 | 1,121,246 | 1,121,257 | 1,009,597 | 1,009,605 |
| `dhrystone_rv32im` M1W1 | 387,779 | 387,790 | 313,352 | 313,360 |
| `coremark_rv32i` M0W1 | 2,569,548 | 2,569,559 | 2,320,433 | 2,320,441 |
| `dhrystone_rv32i` M0W1 | 388,467 | 388,478 | 332,409 | 332,417 |
| `accel_bench_rv32im` M1W1 | 184,611 | 184,622 | 130,184 | 130,192 |
| `accel_bench_rv32i` M0W1 | 668,892 | 668,903 | 597,182 | 597,190 |

- Instruction count in the ROM (disassembling both ROMs). With strap 0, `boot.S` jumps to `run_imem` and runs 1 instruction (`li t0, 0`) then enters `handoff`. `boot_sec.S` jumps to `boot_imem` and runs 9 instructions: `li s8`, `li s0`, `lw` of the first IMEM word, `lui` and `addi` loading `SECB_MAGIC`, `bne` to `boot_go` (no magic), `beqz s0` to `boot_jump`, `mv t0, s8`, `j handoff`. That is 8 more instructions and 3 more jumps. Each jump decided in EX is penalized 1 cycle (`spec/core.md` section 4.4), and the BTB does not yet have these branches. Total 8 + 3 = 11 cycles, matching the simulation.
- On RTL, the off CoreMark rv32im build is 1,121,246 cycles and GLS is 1,121,245. Dhrystone: RTL 387,779, GLS 387,778. GLS has 1 cycle fewer than RTL in both builds, so the 11-cycle difference is the same at both levels.
- Source: `xb/genus_gls_power_runs.txt`, entries `POWER .../out_pwr_e0` and `out_pwr_e1`. These are pre-layout figures and must not be compared directly with the post-layout figures in section 1.

Three tests of the extension blocks, on the on netlist (`xb/power_extra_on_tests.md`):

| Test | Cycles | Leakage | Internal | Switching | Total (mW) | Energy (µJ) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `sha256` | 1,667 | 0.0188 | 0.4047 | 0.1183 | 0.5418 | 0.0090 |
| `ipc_fifo` | 247 | 0.0173 | 0.2830 | 0.0785 | 0.3788 | 0.0009 |
| `pmu` | 370 | 0.0172 | 0.2750 | 0.0755 | 0.3678 | 0.0014 |

**Per-block power** (Genus report by hierarchy of the 3 tests above, converted from W to mW, `xb/block_power_hier.txt`):

| Block | Cell count | Active (mW) | Idle (mW) |
| --- | ---: | ---: | --- |
| `sha256_apb` | 3,274 | 0.0848 (test `sha256`) | 0.0032 (test `ipc_fifo`). Test `pmu` does use SHA: 0.0100 |
| `ipc_fifo_apb` | 382 | 0.0052 (test `ipc_fifo`) | 0.0028 (test `sha256`). Test `pmu` does use the FIFO: 0.0033 |
| `pmu_apb` | 123 | 0.0018 (test `pmu`) | 0.0014 (test `sha256`), 0.0012 (test `ipc_fifo`) |

- While idle, the 3 blocks together take about 0.007 mW (0.0032 + 0.0028 + 0.0012 to 0.0014, calculated), roughly the 0.0072 mW increase when running CoreMark.
- Only `sha256_apb` costs significantly when in use, about 0.085 mW. Of this, internal is 0.0746 mW, switching 0.0101 mW, leakage 0.0002 mW.
- In test `pmu`, `sha256_apb` takes 0.0100 mW, higher than the 0.0032 mW idle figure in test `ipc_fifo`. The cause: `fw/tests/soc/pmu.S` uses SHA in step 3. The test writes `CTRL.INIT` (loads the IV into the eight 32-bit registers `a..h` in 8 cycles), turns off `EN_SHA256`, tries 2 accesses to receive `PSLVERR`, turns it back on and reads `DIGEST` 8 times. Each IV load or `DIGEST` read shifts all 8 registers (`work_sh_en` in `rtl/periph/sha256_apb.v`). Test `ipc_fifo` does not access `0x2000_B000`. The hierarchy report agrees: the switching of `sha256_apb` is 1.08e-06 W in test `pmu` against 8.83e-08 W in test `ipc_fifo` (`xb/block_power_hier.txt`). So 0.0100 mW is the SHA level under light activity (no block hashed) in a 370-cycle test, not the idle level.
- Similarly, `pmu.S` uses the IPC FIFO in step 2 (push 1 word, turn off and on, read it back), so the 0.0033 mW of `ipc_fifo_apb` in test `pmu` is also not an idle level.
- The % column in the Genus report (10.25%, 1.20%, 0.39%) is the % of cells in `soc_top`, not the % of power.

## 4. Optimizations done and measured effect

| Optimization | Before | After | Improvement | Source |
| --- | --- | --- | --- | --- |
| Clock gating, area (Genus 9 ns) | CG=0: 66,337 µm² | CG=1: 60,188 µm² | −9.3% | `docs/implementation/timing_results.md` section 5 |
| Clock gating, power (Genus, default activity) | 2.062 mW | 0.817 mW | −60.4% | `docs/implementation/timing_results.md` section 5 |
| 8-entry BTB, CoreMark rv32im on `soc_top` | CPI 1.158, 2.755 CoreMark/MHz | CPI 1.076, 2.967 CoreMark/MHz | CPI −7.1% (calculated), performance +7.7% | `docs/design/branch_prediction.md` section 3 |
| 8-entry BTB, Dhrystone rv32im on `soc_top` | CPI 1.286, 0.800 DMIPS/MHz | CPI 1.201, 0.857 DMIPS/MHz | CPI −6.6% (calculated), performance +7.1% | `docs/design/branch_prediction.md` section 3 |
| 9 ns synthesis period instead of 10 ns (Tempus 10 ns, before layout) | 10 ns netlist: setup −0.009 ns | 9 ns netlist: setup +0.978 ns, still +0.977 ns after layout | About 1 ns of margin, standard cells grow only 0.95% | `docs/implementation/timing_results.md` sections 4, 5 and 6 |
| Core size (9 ns) | 412 × 413.8 µm: density 67.1%, setup −0.062 ns | 420 × 420.7 µm: 63.7%, −0.043 ns. 430 × 429.2 µm: 59.5%, −0.039 ns | Setup improves by only 23 ps from 412 to 430. Keep 420 | `docs/implementation/place_and_route.md` section 7 |
| Accelerator, 16 × 16 matrix multiply, rv32i | Software 513,282 cycles | Poll 21,825 cycles | 23.52 times | `make bench-soc` rerun on 19 Dec (frozen RTL) |
| Accelerator, 16 × 16 matrix multiply, rv32im | Software 35,218 cycles | Poll 21,896 cycles | 1.61 times | `docs/evaluation/benchmarks.md` (frozen RTL) |

Notes:
- The BTB figures were measured on 26 Oct (GCC 13.2). The BTB cost is about 4,313 µm² (+15% of the core with RV32M, Nangate45, local flow) (`docs/design/branch_prediction.md` section 4).
- The BTB CPI of 1.076 was measured with GCC 13.2 before the RTL freeze. The official figure 1.094 was measured on 12 Nov with GCC 16.1 on the frozen RTL (`docs/evaluation/benchmarks.md`). The two measurements use different compilers and must not be compared directly.
- The BTB area has not been measured separately in GPDK45. An estimate of the flop part is about 480 flops × 5.472 to 6.156 µm² ≈ 2,600 to 3,000 µm² (calculated).
- The clock gating comparison uses default activity and has no real clock tree. After CTS, clock gating also saves power in the clock tree behind the ICGs (`docs/implementation/timing_results.md` section 5).
- With rv32im, about 95% of the time of each accelerator block is data transfer over APB, so the speedup is low (`docs/evaluation/benchmarks.md` section Accelerator speedup).

## 5. Comparison with similar designs

Condensed from `docs/evaluation/core_comparison.md` sections 2 and 3. Only PicoRV32 was run through the same Genus flow and the same library. The Ibex and SERV figures are published numbers from other flows, so they are only approximate comparisons.

| Core | ISA | kGE | CoreMark/MHz | DMIPS/MHz | CoreMark/MHz / kGE | Source of figures |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| **`rv32_core`** | RV32IM | **29.46** | **3.22** | **0.93** | **0.109** | Genus same flow, measured on `tb_core` |
| PicoRV32 IM | RV32IM | 28.78 | - | 0.516 | - | Genus same flow, DMIPS from README |
| Ibex small | RV32IMC | 26.60 | 2.47 | - | 0.093 | Published figure |
| Ibex maxperf | RV32IMC | 32.48 | 3.13 | - | 0.096 | Published figure |
| SERV | RV32I | 2.1 | - | - | - | Published figure, CPI about 32 to 64 |

Remarks:
- Against PicoRV32 IM (directly comparable): 2.4% larger area but about 1.7 times higher DMIPS/MHz, thanks to a CPI of about 1.1 against about 4.
- Against Ibex: CoreMark/MHz is on par with Ibex maxperf (3.22 against 3.13), and the area lies between small and maxperf. Performance per area is slightly better (0.109 against 0.093 to 0.104).
- SERV is about 14 times smaller but about 30 to 60 times slower at the same frequency. SERV suits simple control, not computation.
- Ibex uses a latch register file and has the C extension, so part of the area difference comes from the register file approach. Details and limits are in `docs/evaluation/core_comparison.md` sections 4 and 5.

## 6. Overall assessment

Strengths:
- High performance per MHz for a 3-stage core: CPI 1.094, 3.210 CoreMark/MHz, on par with Ibex maxperf and about 1.7 times PicoRV32 IM in DMIPS/MHz (section 5).
- Clean signoff on every required item: 0 timing violations in 4 views, LEC 0 Non-equivalent, GLS with SDF 71/71 at both corners, DRC 0, antenna 0 (section 2).
- Good electrical margin: largest IR drop 1.69 mV, about 4% of the 45 mV limit (calculated from `docs/implementation/ir_drop.md` section 7).
- Clock gating gates 95.4% of the flops, reducing area by 9.3% and Genus power by 60.4% (`docs/implementation/timing_results.md` section 5).
- All chosen bonus items are done: RV32IM, interrupts, BTB, SPI, PWM, I2C, DMA, interrupt-driven accelerator (section 3).

Weaknesses:
- Post-layout F_max is only about 110.8 MHz, about 10% above the 100 MHz signoff. The critical paths are IMEM → branch compare → `if_pc_q` and IMEM → multiplier (`docs/implementation/timing_results.md` sections 4 and 6). The roughly 200 MHz figure after synthesis was measured on a different netlist (synthesized separately at 5 ns, ideal clock, no wires, macro `.lib` typical), so the two figures must not be used to compute the degradation caused by layout (`docs/evaluation/ppa_results.md` section 3).
- The core is expensive in flops: 2163 flops take 44% of the core area, and the register file alone is about 6 kGE (`docs/evaluation/core_comparison.md` section 4). Most of the register file area is in the 2 read muxes of 32:1, not only in the flops.
- The accelerator is only 1.61 times faster than rv32im software, because about 95% of the time is data transfer over APB (`docs/evaluation/benchmarks.md` section Accelerator speedup).
- Post-layout power is 1.90 to 2.02 times the pre-layout power. The increase is mostly in combinational logic (56 to 75%), and the clock tree accounts for 24 to 41%. The clock tree costs about 0.17 mW, 18 to 28% of the total (`docs/implementation/power_results.md` section 9.1). The clock tree skew at the slow corner is 0.131 ns, above the 0.080 ns target (`docs/implementation/place_and_route.md` section 8).
- The macro has no byte-write pin, so every SB/SH costs 1 extra cycle. Dhrystone is 4.9% slower for this reason (`docs/evaluation/benchmarks.md` section Explaining the difference).

## 7. Measurement limits

- **Power has a slow corner of 0.580 to 0.965 mW and a fast corner of 0.879 to 1.452 mW** (RC typical, `docs/evaluation/ppa_results.md`). There is no typical corner because the PDK has no typical library for the standard cells (`docs/implementation/power_results.md` sections 1 and 9).
- **The post-layout power run uses `route_eco`, not `route_trim`.** The SPEF of the final layout changes the total capacitance on only 2 of 27,329 nets (at most 0.049%), so it was not rerun (`docs/implementation/place_and_route.md` section 8).
- **SRAM power may be lower than in reality.** The dynamic part of all 8 macros is only 0.017 to 0.021 mW, about 0.2 pJ per cycle, even though IMEM is read almost every cycle. This figure comes from the course-provided `sram_2k_macro.lib` and could not be verified (`docs/implementation/power_results.md` section 9.1).
- **The power split by group between the two tools is only an estimate.** Genus splits into `register`, `logic`, `clock`, `bbox`, while Innovus splits into `Sequential`, `Combinational`, `Clock`, `Macro`. The two splits do not fully coincide (`docs/implementation/power_results.md` section 9.1).
- **IR drop analyzes static VDD only.** VSS only has a connectivity check, clean after the design rule signoff (`docs/implementation/ir_drop.md` section 7). The pads are an assumption (12 points on the ring) (`docs/implementation/ir_drop.md` section 8).
- **No EM analysis**, because the requirements ask for "electrical" signoff and do not mention EM (`docs/implementation/ir_drop.md` section 7). Voltus has a `CURRENT DENSITY ANALYSIS` section but does not compute J/Jmax (`docs/implementation/ir_drop.md` section 8).
- **No LVS**, because the `sram_2k_macro` macro has no GDS and CDL (`docs/design/sram_macro_flow.md` section 3.7, `docs/implementation/place_and_route.md` section 8).
- **Dynamic power by toggle rate:** Innovus on `route_trim` gives 1.182 mW at activity 0.1 and 2.567 mW at activity 0.5 (`docs/implementation/ir_drop.md` section 7). The old figure of 1.975 mW at activity 0.1 is from `route_eco`, does not match the load line, and is not used. There are also 8 testcases with real SAIF before and after layout (`docs/implementation/power_results.md` sections 5 and 9). The per-testcase figures reflect the real activity of the SoC, while activity 0.5 is only a worst-case scenario.
- GLS with SDF does not check the recovery/removal of the reset pins and has no timing at the macros. These two parts are checked by STA (`docs/implementation/gate_level_simulation.md` section 9.4).
- CoreMark runs only 3 iterations, so it is not an official CoreMark score (`docs/evaluation/benchmarks.md` section Measurement limits).

## 8. Future directions

The benefits below are expected, not measured.

| Direction | Expected benefit |
| --- | --- |
| Register file using latches or SRAM | Calculated from `slow_vdd1v0_basiccells.lib`: DFFRHQX1 (flop with reset, currently used) 6.156 µm², DFFHQX1 (no reset) 5.472 µm², TLATX1 (latch) 5.472 µm². A latch is not smaller than a flop without reset. Converting 992 bits to latches or dropping the reset saves only about 0.684 × 992 ≈ 679 µm², about 0.66 kGE (2.2% of the 30,226 µm² core, calculated). A latch also needs an extra write-data buffer register and an ICG, so the gain is smaller. The cheapest approach is to remove the reset of the register file. A larger reduction needs a 2-read-port SRAM register file, which the course PDK does not have. |
| Compressed C instructions | Expected to make code smaller and free more IMEM (CoreMark rv32i has only about 1.1 KB left, `docs/evaluation/benchmarks.md`). CoreMark/MHz is expected to change little. |
| Cache or prefetch for memory with wait states | Expected to keep CPI near the current level (about 1.1) when using memory slower than the on-chip SRAM. |
| Clock tree and combinational logic optimization after layout | The clock tree costs about 0.17 mW (18 to 28% of the total) and combinational logic accounts for most of the post-layout increase (`docs/implementation/power_results.md` section 9.1). Expected to reduce the 1.90 to 2.02 times increase, and to bring skew close to the 0.080 ns target. |
| Add fast and typical corners for power | The fast corner exists. The typical corner is missing because the PDK has no typical .lib. |
| EM and VSS analysis | Expected to complete the electrical signoff for both power grids. |
| Multi-Vt or power gating | Expected to reduce leakage and standby power. Leakage is currently only about 2 to 3% of the total at 100 MHz (`docs/evaluation/ppa_results.md` section 1), so the benefit is mainly in standby mode. About 91% of the leakage is from the SRAM macros (`docs/implementation/power_results.md` section 9.1), so multi-Vt on standard cells helps little, while power gating of the SRAM helps more. |
