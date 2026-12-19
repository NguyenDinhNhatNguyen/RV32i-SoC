# Documentation

Specifications first, then design notes, implementation results, verification and evaluation. `report/` holds the chapters of the project report and `figures/` the figures with their drawing scripts. `final_results/` holds the numbers, charts and tables of the submitted layout `s63eco3`.

## Specifications (`spec/`)

| File | Content |
| --- | --- |
| [requirements.md](spec/requirements.md) | Course requirements and where each is met |
| [soc_spec.md](spec/soc_spec.md) | Clock, reset, bus, address map, memory, interrupts, fixed decisions |
| [periph.md](spec/periph.md) | Registers of Timer, UART, GPIO, IRQC, DMA, SPI, PWM, I2C, CRC32, SYSCTRL, boot ROM, external pins of `soc_top` |
| [accel.md](spec/accel.md) | Matrix accelerator: registers, firmware flow, core integration |
| [v2_map.md](spec/v2_map.md) | V2 addresses, APB slots, interrupts and memory, two-core bus plan |
| [core.md](spec/core.md) | RV32I core: pipeline, CSRs, interrupts, bus interface |
| [core5.md](spec/core5.md) | 5-stage core `rv32_core5`: pipeline, timing contract, configuration |

## Design notes (`design/`)

| File | Content |
| --- | --- |
| [core_decisions.md](design/core_decisions.md) | Core design decision log |
| [bus_and_memory.md](design/bus_and_memory.md) | System bus, SRAM wrapper, boot ROM |
| [timing_bus.md](timing_bus.md) | System bus timing diagrams: SRAM read and write, SB and SH, APB wait state, error, fetch stall |
| [soc_top_integration.md](design/soc_top_integration.md) | `soc_top` wiring, reset synchroniser, DMA, SDC |
| [boot_rom_and_loader.md](design/boot_rom_and_loader.md) | UART bootloader in the boot ROM: strap pin, protocol, loading and tests |
| [sram_macro_flow.md](design/sram_macro_flow.md) | SRAM macro through each flow step |
| [floorplan.md](design/floorplan.md) | Die estimate, macro placement, pin plan, power plan |
| [branch_prediction.md](design/branch_prediction.md) | Branch prediction experiments, 8 versus 16 BTB entries |
| [performance_counters.md](design/performance_counters.md) | Performance counters of the 5-stage core |
| [firmware_tests.md](design/firmware_tests.md) | C firmware on `soc_top` |

## Implementation results (`implementation/`)

| File | Content |
| --- | --- |
| [flow_guide.md](implementation/flow_guide.md) | Running the Cadence flow on the server, acceptance criteria, common errors |
| [core_synthesis.md](implementation/core_synthesis.md) | Genus, Conformal and GLS for `rv32_core`, clock period sweep for F_max |
| [timing_core.md](timing_core.md) | Home timing of `rv32_core` with Yosys and OpenSTA on Nangate45: D-cycle sweep, rejected optimisations, clock gating |
| [yosys_compare.md](yosys_compare.md) | Yosys area of `rv32_core` against PicoRV32 |
| [timing_results.md](implementation/timing_results.md) | Tempus results of every `soc_top` run |
| [place_and_route.md](implementation/place_and_route.md) | Innovus runs of `soc_top`: core size comparison, final checks, GDS |
| [ir_drop.md](implementation/ir_drop.md) | IR drop with Voltus: method, results, 45 mV limit |
| [equivalence_checking.md](implementation/equivalence_checking.md) | Conformal LEC of `soc_top` and `apb_bridge` |
| [physical_verification.md](implementation/physical_verification.md) | Pegasus DRC, antenna and LVS, SRAM macro without GDS |
| [power_results.md](implementation/power_results.md) | `soc_top` power from SAIF before and after layout |
| [gate_level_simulation.md](implementation/gate_level_simulation.md) | Gate-level simulation of `soc_top`: zero delay, with SDF, two corners |

## Verification (`verification/`)

| File | Content |
| --- | --- |
| [regression.md](verification/regression.md) | `make regress` targets, riscv-tests results, lint procedure and status, `soc_top` coverage, RTL freeze check |
| [riscof.md](verification/riscof.md) | riscv-arch-test through RISCOF |
| [dual_core_tests.md](verification/dual_core_tests.md) | Two-core tests: bus contention, spinlock, watchdog, boot |
| [dual_core.md](dual_core.md) | Two-core configuration D9 against the one-core S8: RTL results, `dual_work` speedup, layout status |
| [trace_comparison.md](verification/trace_comparison.md) | Retired-instruction trace comparison of the 3-stage and 5-stage cores |

## Evaluation (`evaluation/`)

| File | Content |
| --- | --- |
| [benchmarks.md](evaluation/benchmarks.md) | Dhrystone and CoreMark on the core and on `soc_top`, accelerator speedup |
| [v2_cpi_estimate.md](v2_cpi_estimate.md) | CPI estimate of a 5-stage core from 3-stage traces (`scripts/cpi5_estimate.py`) |
| [core_comparison.md](evaluation/core_comparison.md) | Comparison with PicoRV32, Ibex and SERV |
| [ppa_results.md](evaluation/ppa_results.md) | Official PPA table of `soc_top` and `rv32_core` |
| [evaluation.md](evaluation/evaluation.md) | Evaluation against the requirements, limits and future work |
| [performance_comparison.md](evaluation/performance_comparison.md) | MIPS, MIPS/mm² and energy per instruction against other designs |
| [ppa_survey.md](evaluation/ppa_survey.md) | PPA survey of V2 synthesis and layout points |
| [benchmark_flags.md](evaluation/benchmark_flags.md) | `-O3` and word-wise `strcpy` effect on the benchmarks |
| [accelerator_energy.md](evaluation/accelerator_energy.md) | Energy of a 16 x 16 matrix multiply in each accelerator mode |
