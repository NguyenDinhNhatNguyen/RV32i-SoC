# RTL

Synthesizable Verilog-2005: no `initial`, no latches, active-low reset `rst_n`. Specifications are in `docs/spec/`.

| Folder | Content |
| --- | --- |
| `core/` | 3-stage RV32I core `rv32_core` (ALU, decoder, CSR, register file, M extension) |
| `bus/` | `soc_top`, `sys_bus`, APB bridge, DMA, reset synchronizer, address map `soc_map.vh` |
| `mem/` | SRAM macro wrapper, IMEM port, boot ROM |
| `periph/` | Timer, UART, GPIO, SPI, PWM, I2C, IRQC, CRC32 (APB3) |
| `accel/` | Systolic accelerator core and wrapper |
| `core5/` | 5-stage core, built only with `CORE5=1` |
| `wip/` | Unfinished blocks, not read by any flow |

Lint checks: `make lint-core`, `make lint-bus`, `make lint-soc`, `make lint-accel`.
