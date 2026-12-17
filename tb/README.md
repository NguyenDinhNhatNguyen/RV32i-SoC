# Testbenches

| Folder | Content | Command |
| --- | --- | --- |
| `unit/` | Per-block testbenches, self-checking against a golden model | `make unit-core`, `make unit-bus`, `make unit-periph`, `make check` |
| `sva/` | Assertions for `soc_top`, attached with `bind` | `make cov-soc` |
| `core/` | `tb_core`: the core with ideal memory, runs firmware and riscv-tests | `make fw-core`, `make isa-core`, `make bench-core` |
| `soc/` | `tb_core_bus` (core and bus), `tb_soc` (whole SoC) | `make fw-bus`, `make fw-soc` |
| `boot/` | `tb_boot`: UART bootloader on `soc_top` | `make sim-boot` |
| `models/` | SRAM models used in simulation in place of the real macro. I2C slave model (`i2c_slave_model.v`) for `tb_i2c_apb` and `tb_soc` | |
| `riscof/` | RISCOF plugin for riscv-arch-test | `make arch-core` |

Each testbench prints one `PASS: ...` line on success, or a line starting with `FAIL` or `ERROR` on failure. Results and waveforms go to `*/out/` (ignored). GTKWave preset for the accelerator: `unit/accel.gtkw`.
