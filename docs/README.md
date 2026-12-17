# Documentation

## Specifications

| File | Content |
| --- | --- |
| `spec/requirements.md` | Course requirements and where each is met |
| `spec/soc_spec.md` | Clock, reset, bus, address map, memory, interrupts, fixed decisions |
| `spec/periph.md` | Registers of Timer, UART, GPIO, IRQC, DMA, SPI, PWM, I2C, CRC32, SYSCTRL, boot ROM, external pins of `soc_top` |
| `spec/accel.md` | Matrix accelerator: registers, firmware flow, core integration |
| `spec/v2_map.md` | V2 addresses, APB slots, interrupts and memory, two-core bus plan |
| `spec/core.md` | RV32I core: pipeline, CSRs, interrupts, bus interface |
| `spec/core5.md` | 5-stage core `rv32_core5`: pipeline, timing contract, configuration |

## Design notes

| File | Content |
| --- | --- |
| `docs/design/core_decisions.md` | Core design decision log |
| `docs/design/bus_and_memory.md` | System bus, SRAM wrapper, boot ROM |
| `docs/design/soc_top_integration.md` | `soc_top` wiring, reset synchroniser, DMA, SDC |
| `docs/design/boot_rom_and_loader.md` | UART bootloader in the boot ROM: strap pin, protocol, loading and tests |
| `docs/design/sram_macro_flow.md` | SRAM macro through each flow step |
| `docs/design/floorplan.md` | Die estimate, macro placement, pin plan, power plan |
| `docs/implementation/flow_guide.md` | Running the Cadence flow on the server, acceptance criteria, common errors |

## Implementation results

| File | Content |
| --- | --- |
| `docs/implementation/core_synthesis.md` | Genus, Conformal and GLS for `rv32_core`, clock period sweep for F_max |
| `docs/implementation/timing_results.md` | Tempus results of every `soc_top` run |
| `docs/implementation/place_and_route.md` | Innovus runs of `soc_top`: core size comparison, final checks, GDS |
| `docs/implementation/ir_drop.md` | IR drop with Voltus: method, results, 45 mV limit |
| `docs/implementation/equivalence_checking.md` | Conformal LEC of `soc_top` and `apb_bridge` |
| `docs/implementation/physical_verification.md` | Pegasus DRC, antenna and LVS, SRAM macro without GDS |
| `docs/implementation/power_results.md` | `soc_top` power from SAIF before and after layout |
| `docs/implementation/gate_level_simulation.md` | Gate-level simulation of `soc_top`: zero delay, with SDF, two corners |
| `ban_giao_s63eco3/` | Final numbers, PPA charts and layout figures of the submitted layout `s63eco3` |

## Verification and evaluation

| File | Content |
| --- | --- |
| `docs/verification/regression.md` | riscv-tests and assembly test results for the core |
| `docs/verification/riscof.md` | riscv-arch-test through RISCOF |
| `docs/verification/regression.md` | Lint procedure, waivers and results |
| `docs/verification/regression.md` | `make regress` targets, `soc_top` coverage, RTL freeze check |
| `docs/design/firmware_tests.md` | C firmware on `soc_top` |
| `docs/evaluation/benchmarks.md`, `docs/evaluation/benchmarks.md` | Dhrystone and CoreMark on the core and on `soc_top`, accelerator speedup |
| `docs/design/branch_prediction.md`, `docs/design/branch_prediction.md` | Branch prediction experiments, 8 vs 16 BTB entries |
| `docs/evaluation/core_comparison.md` | Comparison with PicoRV32, Ibex and SERV |
| `docs/evaluation/ppa_results.md` | Official PPA table of `soc_top` and `rv32_core` |
| `docs/evaluation/evaluation.md` | Evaluation against the requirements, limits and future work |
| `docs/evaluation/performance_comparison.md` | MIPS, MIPS/mm2 and energy per instruction against other designs |
| `docs/evaluation/ppa_survey.md` | PPA survey of V2 synthesis and layout points |
| `docs/evaluation/benchmark_flags.md` | `-O3` and word-wise `strcpy` effect on the benchmarks |
| `docs/design/performance_counters.md` | Performance counters of the 5-stage core |
| `docs/verification/dual_core_tests.md` | Two-core tests: bus contention, spinlock, watchdog, boot |
| `docs/verification/trace_comparison.md` | Retired-instruction trace comparison of the 3-stage and 5-stage cores |
| `docs/evaluation/accelerator_energy.md` | Energy of a 16 x 16 matrix multiply in each accelerator mode |

`report/` holds the draft chapters of the project report and `figures/` the figures with their drawing scripts.
