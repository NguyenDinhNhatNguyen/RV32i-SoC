# Utility scripts

| Script | Purpose | Runs on |
| --- | --- | --- |
| `eda.sh` | Start and stop the container and run commands inside it (`start`, `status`, `check`, `run`, `wave`, `stop`) | Home (WSL) |
| `core_run.sh`, `bus_run.sh`, `soc_run.sh` | Run one simulation, called by `make fw-*` | Container |
| `bench_soc_run.sh` | Run one benchmark on `tb_soc`, called by `make bench-soc` | Container |
| `gls_core.sh` | Gate-level simulation of the `rv32_core` netlist with `tb_core -DGLS`, rv32ui and rv32um (`make gls-core`, `docs/implementation/core_synthesis.md`) | Lab server |
| `arch_run.sh` | Run one riscv-arch-test test | Container |
| `elf2hex.py` | Split an ELF into IMEM and DMEM images for `$readmemh` | Container |
| `gen_boot_rom.py` | Turn the bootloader ELF into `rtl/mem/boot_rom_init.vh` (`make boot-gen`) | Container |
| `uart_pack.py` | Pack an ELF (one packet per section) or a `.bin` with the bootloader protocol, or send it to the board | Any |
| `isa_status.py` | Build the riscv-tests result table | Container |
| `trace_cmp.py` | Compare the retired-instruction trace (`+trace` on `tb_core`) of the 3-stage and 5-stage cores, resynchronising across timing-dependent regions | Any |
| `trace_run.sh` | Run one `make trace-core` test: simulate the 3-stage core and the 5-stage modes with `+trace`, then call `trace_cmp.py` | Container / WSL |
| `yosys_summary.sh`, `get_nangate45.sh` | Summarise Yosys results, download the open Nangate45 library | Container |
| `ppa_table.py` | Collect PPA numbers from Genus and Innovus reports | Any |
| `macro_info.sh` | Summarise the SRAM macro without copying library files | Lab server |
| `save_reports.sh` | Copy text reports into `appendix/`, skipping netlists, SPEF and GDS (`make save-pnr-soc`) | Lab server |
| `regress.sh` | Run the whole regression and print a PASS/FAIL table (`make regress`) | Container |
| `gls_soc.sh` | Gate-level simulation of the `soc_top` netlist with `tb_soc -DGLS` (`make gls-soc`), with SAIF (`make gls-soc-saif`), with SDF (`make gls-soc-sdf` and `make gls-soc-sdf-minmax`) | Server (xrun), container (Icarus) |
| `gls_paths.py` | Find the 8 SRAM macros in the netlist and write `gls_paths.vh` for `tb_soc` | Both |
| `power_soc.sh` | Genus power for each SAIF and for the default toggle rate, `summary.md` table (`make power-soc`) | Server |
| `soc_cov.sh` | Line, toggle and SVA coverage of `soc_top` with Verilator (`make cov-soc`) | Container |
| `hal_lint.sh` | HAL lint for `soc_top`, counts messages by severity and rule (`make lint-hal`) | Lab server |
