# RV32IM SoC on Cadence GPDK 45 nm

**Final Project of CE434 - Chuyên đề thiết kế vi mạch 1.**

A RISC-V SoC with a 3-stage RV32IM core, 32 KB of SRAM hard macros, a 4x4 systolic matrix accelerator and a set of APB peripherals. The design goes from RTL to signed-off layout with Cadence Genus, Conformal, Innovus, Tempus, Voltus and Pegasus.

## Team

University of Information Technology (Trường Đại học Công nghệ Thông tin), VNU-HCM, Faculty of Computer Engineering. Class CE434.R11, group 36. Instructor: ThS. Tạ Trí Đức.

| Name | Student ID | Role |
| --- | --- | --- |
| Nguyễn Đình Nhật Nguyên | 23521043 | Team Lead, Physical Design Engineer |
| Hồ Thiện Nhân | 23521073 | CPU RTL Design Engineer, Physical Design Engineer (PnR, ECO, sign-off) |
| Lê Hưng Phát | 23521139 | SoC Integration Engineer, Synthesis and STA Engineer |
| Nguyễn Thanh Hiếu | 23520486 | Design Verification Engineer |
| Nguyễn Thiên Phúc | 23521212 | Peripheral RTL Design Engineer, Physical Verification Engineer |

## Final result (layout `s63g`, update of the submitted `s63eco3`)

`s63g` is `s63eco3` plus a 4-cell ECO ([eco_cells.txt](appendix/signoff_s63g/eco_cells.txt)), same RTL. The report submitted on 20 Dec describes `s63eco3`. Reports of `s63g`: [appendix/signoff_s63g](appendix/signoff_s63g/README.md).

| Item | Result |
| --- | --- |
| Frequency | 150 MHz (6.667 ns), minimum requirement 50 MHz |
| Timing (Tempus with SI, 4 views) | setup +0.001 ns, hold +0.005 ns, recovery +4.702 ns, removal +0.029 ns. `s63eco3` without SI: +0.022 / +0.019 ns, 142/142 clock gating checks pass. `s63eco3` with SI: setup -0.033 ns ([reports](appendix/signoff_s63eco3/sta_si/README.md)) |
| Physical sign-off (Pegasus) | DRC 0, antenna 0, LVS MATCH (SRAM macros as black boxes). Innovus DRC 0, `max_tran` 0 |
| Equivalence (Conformal) | RTL to Genus netlist: 4285 equivalent, 0 abort, PASS. Genus netlist to layout: 4285 equivalent, 0 abort, PASS. `s63eco3` compared RTL directly with the layout without `analyze multiplier`: 115 aborts in `u_muldiv` and `u_apb` |
| Gate-level simulation | With SDF at 150 MHz: 87/87 tests at both corners (`s63eco3`: 82/82 at 10 ns and at 150 MHz) |
| IR drop (Voltus, limit 45 mV) | VDD 1.07 mV static and 18.9 mV dynamic, VSS 1.12 mV and 12.4 mV |
| Area | Die 450 x 450.68 um (0.2028 mm2), standard cells 87,000.7 um2 (84.8 kGE), 8 SRAM macros 64,000 um2 (`s63eco3`, not remeasured after the 4-cell ECO) |
| Performance | CoreMark 3.210 per MHz, CPI 1.128, 132.9 MIPS, 656 MIPS/mm2 |
| Energy per instruction | Measured at 150 MHz (CoreMark, SDF SAIF): 2.113 mW, 15.89 pJ. `s63eco3`: 2.097 mW, 15.77 pJ. 10 ns clock: 15.85 pJ |
| Verification | riscv-tests 944 runs passed, UVM environment for the accelerator APB interface, `soc_top` line coverage 96.9% ([docs/verification/regression.md](docs/verification/regression.md)) |

Known limits: skew 175 ps at the slow corner, thin timing margin, SRAM timing only at the typical corner, `accel_apb` returns no `PSLVERR` for some undefined offsets, two-core layout D9 at 140 MHz: setup +0.052 ns, hold +0.001 ns with SI, DRC 0, antenna 0, LVS MATCH, GLS 96/96, LEC 6600/6600 ([reports](appendix/signoff_d9_140/README.md), [tests](docs/verification/dual_core_tests.md)). Details in [docs/evaluation/ppa_results.md](docs/evaluation/ppa_results.md) section 0 and [docs/final_results](docs/final_results).

## Architecture

```text
rv32_core --instruction fetch--> IMEM (4 macros) + boot ROM
    |
    +-- data --> sys_bus --+--> DMEM (4 macros)
                           +--> APB bridge --+-- Timer, UART, GPIO, IRQC
                                             +-- SPI, PWM, I2C, CRC32, SYSCTRL
                                             +-- 4x4 matrix accelerator
                                             +-- DMA registers (the DMA is also the second master of sys_bus)
```

Specifications: [SoC](docs/spec/soc_spec.md), [peripherals](docs/spec/periph.md), [accelerator](docs/spec/accel.md), [core](docs/spec/core.md). Full index in [docs/README.md](docs/README.md).

## Build options

The defaults (`CORE5=0 CORE1=0 EXTRA=0`) select the 3-stage RV32IM core with an 8-entry BTB, one core and 12 APB slots.

- `CORE5=1`: 5-stage core `rv32_core5` (16-entry BTB, return stack, performance counters).
- `CORE1=1`: second core with its own `IMEM1` at `0x0000_8000` (9 SRAM macros) and a spinlock and mailbox block `smp_apb`.
- `EXTRA=1`: SHA-256 with a secure boot ROM, an inter-core FIFO and a power management unit in APB slots 12 to 14.

## Getting started

Requirements: Docker with the IIC-OSIC-TOOLS image (`hpretl/iic-osic-tools:2026.10`). On Windows use WSL 2 with Docker Desktop and clone into the Linux file system, not under `/mnt/c`.

```sh
mkdir -p ~/eda/designs && cd ~/eda
git clone --depth 1 https://github.com/iic-jku/IIC-OSIC-TOOLS.git
git clone --recursive https://github.com/NguyenDinhNhatNguyen/RV32i-SoC.git designs/rv32i-soc
docker pull hpretl/iic-osic-tools:2026.10
cd designs/rv32i-soc
scripts/eda.sh start     # container with a VNC desktop at http://localhost:8080 (password abc123)
scripts/eda.sh check     # lint and accelerator simulations, must print 2 PASS lines and no %Warning
```

Other commands, all run through `scripts/eda.sh run "<command>"`:

```sh
make help                                    # list all targets
make lint-core unit-core fw-core isa-core    # core: lint, unit tests, firmware, riscv-tests
make lint-bus unit-bus fw-bus lint-soc fw-soc   # bus and SoC
make regress                                 # full regression
```

Wave viewing: `scripts/eda.sh wave` opens GTKWave on the VNC desktop. Stop the container with `scripts/eda.sh stop`. If the clone is missing submodules run `git submodule update --init --recursive`.

The Cadence tools (Genus, Conformal, Innovus, Tempus, Voltus, Pegasus) are available only on the university server. Flow notes are in [docs/implementation/flow_guide.md](docs/implementation/flow_guide.md).

## Repository layout

| Directory | Content |
| --- | --- |
| [`rtl`](rtl) | RTL: `core`, `bus`, `mem`, `periph`, `accel` |
| [`tb`](tb) | Testbenches: unit, core, SoC, UVM for the accelerator |
| [`fw`](fw) | Firmware, linker scripts, benchmarks |
| [`syn`](syn), [`pnr`](pnr), [`lec`](lec), [`sta`](sta), [`power`](power) | Scripts for Genus, Innovus, Conformal, Tempus, Voltus |
| [`scripts`](scripts) | Helper scripts: container control, test runners, report tables |
| [`docs`](docs) | Specifications, design notes, evaluation results |
| [`ref`](ref) | Reference design (PicoRV32) |
| [`appendix`](appendix) | Logs and reports of every run. The reports of the submitted layout are in `appendix/signoff_s63eco3/` |

## Conventions

- RTL is Verilog-2005: synchronous, no latches, no hand-made gated clocks, asynchronous assert and synchronous deassert reset (`rst_n`, active low).
- Every optional feature has an enable parameter (`ENABLE_M`, `ENABLE_DMA`, `ENABLE_SPI`, ...).
- Do not commit GPDK45 libraries, SRAM macro LIB, LEF or GDS files, or any Cadence files. Scripts only point to paths on the server (see [`pnr/scripts/config.tcl`](pnr/scripts/config.tcl)).
- Official logs and reports go to `appendix/<step>/`. Tool run directories (`syn/run*`, `pnr/run*`) are git-ignored.

## Licence

MIT licence, see [LICENSE](LICENSE). Third-party components are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
