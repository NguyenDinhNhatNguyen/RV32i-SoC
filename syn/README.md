# Synthesis

| Folder | Content | Runs on |
| --- | --- | --- |
| `constraints/` | SDC files (default clock 20 ns): `accel.sdc` for the accelerator, `core.sdc` for the standalone `rv32_core` (`docs/implementation/core_synthesis.md`), `soc.sdc` for `soc_top` (100 MHz sign-off sets `SOC_PERIOD` to 10 ns). Shared by the university flow and the home flow | |
| `scripts/` | Genus scripts: `synth_accel.tcl` (accelerator), `synth_block.tcl` (each SoC block, scan flops forbidden), `synth_soc.tcl` (whole `soc_top` with `soc.sdc`, scan flops forbidden, `SYN_EXTRA_LIBS` adds an LVT or HVT library for experiments, `SYN_LEAKAGE=1` enables leakage optimisation so Genus swaps to HVT cells on paths with slack, `CORE5=1` synthesises with the 5-stage core, `CORE1=1` adds the second core and requires 9 macros, `N_MACRO` overrides the macro count), `sweep_soc.sh` (clock period sweep to find F_max), `power_soc.tcl` (`soc_top` netlist power per SAIF), `synth_core.tcl` and `sweep_core.sh` (standalone `rv32_core` and period sweep, `docs/implementation/core_synthesis.md`). `synth_block.tcl` can also synthesise PicoRV32 as a reference (`B=picorv32`, `picorv32_I`, `picorv32_IM`) | University server: `make synth-accel`, `make synth-block B=<block>`, `make synth-blocks`, `make synth-soc`, `make synth-soc-sweep`, `make power-soc`, `make synth-core`, `make synth-core-sweep` |
| `yosys/` | Trial synthesis with Yosys and STA with Nangate45, for trends only. `sta_soc_nangate.tcl` and `sram_2k_macro_bb.v` for `soc_top` with `soc.sdc` | Home: `make synth-core-yosys`, `make sta-core-nangate`, `make sta-soc-nangate` |

The run folders `run*/` and the results `out*/` are ignored. Official reports are copied into `appendix/`. How to run and the criteria: `docs/implementation/flow_guide.md`.
