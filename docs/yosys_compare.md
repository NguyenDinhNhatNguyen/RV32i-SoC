# Trial synthesis with Yosys (trends only)

**The numbers here only show trends.** Yosys maps to generic logic gates (`$_AND_`, `$_MUX_`, `$_DFFE_`...), without the GPDK45 library and without timing constraints.
Cell counts cannot be converted to µm². The longest path is counted in cells on the combinational path, not in ns.
The official numbers (area, frequency, power) come from Genus and Innovus on the lab server.

## How to run

```sh
make synth-core-yosys       # rv32_core only
make synth-compare-yosys    # rv32_core and PicoRV32
```

Script: `syn/yosys/synth.tcl` (`synth -flatten`, then `stat` and `ltp -noff`). Results are in `syn/run_yosys/<label>/` (ignored).
The Genus scripts in `syn/scripts/` are not touched.

## rv32_core (Yosys 0.33, 22 Oct 2026)

| Configuration | Cells | Flip-flops | Longest path (cells) | Start → end |
| --- | ---: | ---: | ---: | --- |
| ENABLE_M=0 | 11,017 | 1,469 | 58 | `u_csr.addr_i` → `ex_fetch_q` |
| ENABLE_M=1 | 19,595 | 1,673 | 58 | `u_csr.addr_i` → `ex_fetch_q` |

Observations:

- The register file is built from flip-flops (31 × 32 = 992 FF), about 2/3 of all flip-flops.
- RV32M adds about 8,600 cells (+78%) and 204 flip-flops, mostly the 32×32 multiplier (many XOR and XNOR gates).
- The longest path does not go through the multiplier. It starts at the CSR address field of the instruction in EX and ends at `ex_fetch_q <= ex_go & if_fire & ~ex_redirect & ~wb_redirect`, so it goes through instruction decode and the stall or redirect decision. This is the first place to look if Genus reports a setup violation.

## Rough comparison with PicoRV32

PicoRV32 is the submodule `ref/picorv32` (commit ef203c2, unmodified), top `picorv32`, same Yosys script.
Three configurations:

- **default**: RV32I, counters, 2-step shift, no interrupts.
- **I**: adds `BARREL_SHIFTER=1` and `ENABLE_IRQ=1`, close to the features of rv32_core with ENABLE_M=0 (1-cycle shift, interrupts).
- **IM**: adds `ENABLE_FAST_MUL=1` and `ENABLE_DIV=1`, close to rv32_core with ENABLE_M=1. This is also the configuration PicoRV32 uses to publish its Dhrystone number.

| Core | Configuration | Cells | Flip-flops | Longest path (cells) | CPI | DMIPS/MHz |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rv32_core | ENABLE_M=0 | 11,017 | 1,469 | 58 | 1.16 (Dhrystone), 1.20 (CoreMark) | 0.839 |
| rv32_core | ENABLE_M=1 | 19,595 | 1,673 | 58 | 1.23 (Dhrystone), 1.16 (CoreMark) | 0.839 |
| PicoRV32 | default | 8,038 | 1,597 | 23 | about 4 | - |
| PicoRV32 | I | 10,252 | 1,866 | 24 | - | - |
| PicoRV32 | IM | 19,156 | 2,238 | 44 | 4.100 (Dhrystone) | 0.516 |

Sources of the performance numbers:

- rv32_core: measured with `make bench-core` (`docs/evaluation/benchmarks.md`), memory without wait states.
- PicoRV32: taken from the PicoRV32 README (IM configuration, look-ahead memory interface), **not measured again** in this repository. Without look-ahead it is 0.305 DMIPS/MHz, CPI 5.232.

Rough observations:

- At the same feature level (ENABLE_M=0 against PicoRV32 I), rv32_core has a similar cell count (11.0k against 10.3k) and fewer flip-flops, but about 1.6 times the DMIPS/MHz thanks to the 3-stage pipeline (CPI about 1.2 against about 4).
- In exchange, the longest combinational path of rv32_core is about 2.4 times that of PicoRV32 (58 against 24 cells). PicoRV32 is designed for a high fmax and splits each instruction into many short cycles. If fmax scaled inversely with logic depth, the absolute performance of the two cores would be closer, but the requirement is only 50 MHz, so a low CPI is the better trade.
- With RV32M the two cores have about the same cell count. PicoRV32 IM has a 44-cell path through the fast multiplier, while rv32_core stays at 58 because its longest path is not in the multiplier.
- PicoRV32 also keeps x0 and 4 interrupt q registers in its register file, so it has more flip-flops.

Reasons this table is **not yet a fair comparison**:

- The two cores do not have the same features. rv32_core has a fuller M-mode CSR set (mtvec, mepc, mcause, mtval, mie, mip, 64-bit counters), while PicoRV32 uses its own interrupt scheme without standard trap CSRs.
- The memory interfaces differ (rv32_core: separate instruction and data ports, PicoRV32: one shared port).
- Logic depth ignores load and gate type. Frequencies can only be compared with Genus, GPDK45 and an SDC.
