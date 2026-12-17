# Firmware

RV32I firmware that runs in simulation, built with the riscv gcc in the container.

| Folder, file | Content |
| --- | --- |
| `common/` | Linker scripts (`link.ld` for the SoC, `link_isa.ld` for riscv-tests) |
| `tests/asm/` | Core assembly tests (hazards, traps, interrupts, WFI, multiply and divide) |
| `tests/bus/`, `tests/soc/` | Bus-level and whole-SoC tests |
| `tests/soc_c/` | C firmware on `soc_top` (`make fw-soc-c`), `soc_hw.h` is the peripheral register map |
| `bench/` | Dhrystone, CoreMark and `crt0.S` |
| `accel.h` | Accelerator registers and call functions |
| `riscv-tests/`, `riscv-arch-test/`, `coremark/` | Submodules, fetch with `git submodule update --init --recursive` |

The addresses in `common/link.ld` must match `rtl/bus/soc_map.vh`.
