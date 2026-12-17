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
| `core_decisions.md` | Core design decision log |
| `bus_mem.md` | System bus, SRAM wrapper, boot ROM |
| `soc_top.md` | `soc_top` wiring, reset synchroniser, DMA, SDC |
| `boot.md` | UART bootloader in the boot ROM: strap pin, protocol, loading and tests |
| `macro_notes.md` | SRAM macro through each flow step |
| `pd02_floorplan.md` | Die estimate, macro placement, pin plan, power plan |
| `flow_notes.md` | Running the Cadence flow on the server, acceptance criteria, common errors |

## Implementation results

| File | Content |
| --- | --- |
| `genus_core.md` | Genus, Conformal and GLS for `rv32_core`, clock period sweep for F_max |
| `sta_results.md` | Tempus results of every `soc_top` run |
| `pnr_soc_status.md` | Innovus runs of `soc_top`: core size comparison, final checks, GDS |
| `ir_drop.md` | IR drop with Voltus: method, results, 45 mV limit |
| `lec_soc.md` | Conformal LEC of `soc_top` and `apb_bridge` |
| `pv_signoff.md` | Pegasus DRC, antenna and LVS, SRAM macro without GDS |
| `power_soc.md` | `soc_top` power from SAIF before and after layout |
| `gls_soc.md` | Gate-level simulation of `soc_top`: zero delay, with SDF, two corners |
| `ban_giao_s63eco3/` | Final numbers, PPA charts and layout figures of the submitted layout `s63eco3` |

## Verification and evaluation

| File | Content |
| --- | --- |
| `riscv-tests-status.md` | riscv-tests and assembly test results for the core |
| `riscof.md` | riscv-arch-test through RISCOF |
| `lint_status.md` | Lint procedure, waivers and results |
| `regression.md` | `make regress` targets, `soc_top` coverage, RTL freeze check |
| `fw_soc_c.md` | C firmware on `soc_top` |
| `bench_core.md`, `bench_soc.md` | Dhrystone and CoreMark on the core and on `soc_top`, accelerator speedup |
| `btb_eval.md`, `v2_btb_eval.md` | Branch prediction experiments, 8 vs 16 BTB entries |
| `eva02_compare.md` | Comparison with PicoRV32, Ibex and SERV |
| `eva03_ppa.md` | Official PPA table of `soc_top` and `rv32_core` |
| `eva05_eval.md` | Evaluation against the requirements, limits and future work |
| `eva06_compare.md` | MIPS, MIPS/mm2 and energy per instruction against other designs |
| `v2_ppa_survey.md` | PPA survey of V2 synthesis and layout points |
| `v2_bench_flags.md` | `-O3` and word-wise `strcpy` effect on the benchmarks |
| `v2_hpm.md` | Performance counters of the 5-stage core |
| `v2_dual_test.md` | Two-core tests: bus contention, spinlock, watchdog, boot |
| `v2_trace_cmp.md` | Retired-instruction trace comparison of the 3-stage and 5-stage cores |
| `v2_accel_power.md` | Energy of a 16 x 16 matrix multiply in each accelerator mode |

`report/` holds the draft chapters of the project report and `figures/` the figures with their drawing scripts.
