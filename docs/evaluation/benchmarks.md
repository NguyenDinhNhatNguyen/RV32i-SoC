# Benchmarks on soc_top

Measures CPI, DMIPS/MHz and CoreMark/MHz of the core running inside `soc_top` (bus, SRAM macro, APB), compared with `tb_core` in `docs/evaluation/benchmarks.md`. Also measures the speedup of the matrix-multiply accelerator over software.
Everything runs with Icarus on `tb/soc/tb_soc.v`, without modifying the SoC RTL or testbench.

## How to run

```sh
git submodule update --init --recursive   # first time, fetch riscv-tests and coremark
make bench-soc                            # 6 parallel runs, about 15 minutes
make bench-soc T=accel_bench              # accelerator part only, about 2 minutes
make bench-soc T=dhrystone                # Dhrystone only
```

Logs are in `tb/core/out/bench_soc/<name>.<config>.log`. The `BENCH` line is the measurement result. `tb_soc` runs about 5,000 cycles per second when run alone (measured 27 Oct 2026: Dhrystone rv32i on `soc_top`, 414,120 cycles in 79 s, Icarus 12.0 under WSL). Parallel runs are slower, so CoreMark rv32i (about 2.7 million cycles) takes about 9 to 12 minutes.

## Results on the frozen RTL (12 Nov 2026)

Re-measured on `main` at commit `6f02f2b`, before the RTL freeze on 15 Nov. Compared with the 26 Oct measurement in the sections below, two things changed:

- RTL: the 8-entry BTB is enabled by default (`ENABLE_BTB=1`, D-041), interrupts are taken right after a MIE write (D-038), and `soc_top` gained SPI, PWM, I2C and DMA.
- Tools: the project Docker image, GCC 16.1 and Icarus 14. The previous run used GCC 13.2, so the generated programs and instruction counts differ.

Run commands:

```sh
scripts/eda.sh run "make bench-core"
scripts/eda.sh run "make bench-soc"
```

All 10 runs PASS. CoreMark self-checks its CRC correctly, Dhrystone checks its final values correctly, and the accelerator matches software (checksum `52119321`). Full output is in `appendix/ver06_bench/`.

Cycles and instruction counts in the measured region (`mcycle`, `minstret`):

| Benchmark | Config | Instructions | `tb_core` cycles | `tb_core` CPI | `soc_top` cycles | `soc_top` CPI | `soc_top` performance |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Dhrystone, 500 runs | rv32i, M0W1 | 282,521 | 306,522 | 1.085 | 323,022 | 1.143 | 0.881 DMIPS/MHz |
| Dhrystone, 500 runs | rv32im, M1W1 | 267,521 | 306,021 | 1.144 | 322,521 | 1.206 | 0.882 DMIPS/MHz |
| CoreMark, 3 iterations | rv32i, M0W1 | 2,154,015 | 2,376,501 | 1.103 | 2,380,148 | 1.105 | 1.260 CoreMark/MHz |
| CoreMark, 3 iterations | rv32im, M1W1 | 854,541 | 930,994 | 1.089 | 934,641 | 1.094 | 3.210 CoreMark/MHz |

On `tb_core` (memory without wait states): Dhrystone 0.928 and 0.930 DMIPS/MHz, CoreMark 1.262 and 3.222 CoreMark/MHz.

Cross-checks:

- The instruction count on `soc_top` equals `tb_core` exactly in all 4 runs, so the instruction stream is identical.
- The cycle difference equals exactly the stall cycles caused by SB/SH that `bench_soc_mon` counts: 16,500 for Dhrystone, 3,647 for CoreMark. Instruction fetch is never blocked and there are no APB accesses in the measured region. This matches the 26 Oct conclusion.
- The BTB predicts 63.6 to 72.8% of taken jumps correctly (the `branch` line in the log). This is why CPI dropped compared with 26 Oct.

16 × 16 accelerator on `soc_top`:

| Config | sw | poll | irq | Poll speedup | Irq speedup |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, M0W1 | 505,265 | 21,855 | 24,526 | 23.12× | 20.60× |
| rv32im, M1W1 | 35,218 | 21,896 | 24,502 | 1.61× | 1.44× |

Note: the `make bench-soc` rerun on 19 Dec gives rv32i sw 513,282 and poll 21,825 cycles (23.52×). The report and slides use this value. The table above is the earlier run.

Each block multiply costs 230 cycles (load A, B 35, START to DONE 23, read C 166, clear DONE 6). The speedup is slightly lower than on 26 Oct because the BTB speeds up the software version much more than the accelerator version.

Sizes, against the 16 KB IMEM and DMEM:

| Program | `.text` (IMEM) | DMEM used, stack not included |
| --- | ---: | ---: |
| Dhrystone rv32i | 6,904 B | 12,396 B |
| Dhrystone rv32im | 6,568 B | 12,396 B |
| CoreMark rv32i | 15,272 B | 4,492 B |
| CoreMark rv32im | 14,232 B | 4,492 B |
| accel_bench rv32i | 5,808 B | 4,440 B |

The SRAM is enough for both benchmarks. CoreMark rv32i leaves only about 1.1 KB of IMEM. Dhrystone leaves about 4 KB of DMEM for the stack.

The figures in the sections below are from the 26 Oct measurement (GCC 13.2, no BTB). They are kept for comparison, and the explanations still apply.

## Measurement method

- Same sources and compile flags as `bench-core` (GCC 13.2 on 26 Oct, GCC 16.1 from 12 Nov, `-O2`). The `rv32i` build runs with `ENABLE_M=0`, the `rv32im` build runs with `ENABLE_M=1`, and both have `ENABLE_WFI_SLEEP=1`.
- Adds `-DBENCH_SOC`: `crt0.S` sets the UART `BAUDDIV = 1` (16 cycles per bit) for fast simulation, and waits for the UART to finish sending before writing `tohost`. `bench_putchar` waits while the TX FIFO is full. Printing is outside the measured region.
- Cycles and instruction counts come from `mcycle`/`minstret` in the measured region, as in `bench-core`.
- `scripts/bench_soc_mon.v` is a monitor module compiled together with `tb_soc` (a second simulation root, `tb_soc` is not modified). In the measured region it counts the data-bus stall cycles, the number of SB/SH instructions, the blocked instruction-fetch cycles and the number of APB accesses. The result is in the `BENCH soc region` line.
- `soc_top` has no parameter to turn wait states on or off. The only memory wait state is the read-modify-write of SB/SH in `sram_wrap` (1 cycle, because the GPDK45 macro has no byte-write pin). So the "no wait state" configuration is `tb_core` (ideal memory, same instruction stream) and the "with wait state" configuration is `soc_top`.

## CPI results (26 Oct 2026)

`make bench-soc` and `make bench-core` print the label `<program> on <config>` on each result line, for example `[dhrystone_rv32im on M1W1]`.

| Benchmark | Config | Cycles, `tb_core` (no wait state) | Cycles, `soc_top` | Instructions | CPI `tb_core` | CPI `soc_top` |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone, 500 runs | rv32i, ENABLE_M=0 | 339,028 | 355,528 | 291,528 | 1.163 | 1.220 |
| Dhrystone, 500 runs | rv32im, ENABLE_M=1 | 339,028 | 355,528 | 276,528 | 1.226 | 1.286 |
| CoreMark, 3 iterations | rv32i, ENABLE_M=0 | 2,693,735 | 2,697,382 | 2,239,763 | 1.203 | 1.204 |
| CoreMark, 3 iterations | rv32im, ENABLE_M=1 | 1,085,261 | 1,088,908 | 939,989 | 1.155 | 1.158 |

| Benchmark | Config | `tb_core` | `soc_top` |
| --- | --- | --- | --- |
| Dhrystone | rv32i and rv32im | 0.839 DMIPS/MHz (1474 Dhrystone/s/MHz) | 0.800 DMIPS/MHz (1406 Dhrystone/s/MHz) |
| CoreMark | rv32i | 1.114 CoreMark/MHz | 1.112 CoreMark/MHz |
| CoreMark | rv32im | 2.764 CoreMark/MHz | 2.755 CoreMark/MHz |

CoreMark self-checks its CRC correctly in both builds (seedcrc 0xe9f5, list 0xe714, matrix 0x1fd7, state 0x8e3a). Dhrystone checks its final values correctly.

## Explaining the difference

The instruction count on `soc_top` equals `tb_core` exactly, so the instruction stream is identical. The whole difference is bus stall cycles, and the monitor module counts exactly the difference:

| Benchmark | Extra cycles | SB/SH in measured region | Data-bus stall cycles | Blocked fetch | APB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone (both builds) | 16,500 (+4.9%) | 16,500 | 16,500 | 0 | 0 |
| CoreMark (both builds) | 3,647 (+0.1% and +0.3%) | 3,647 | 3,647 | 0 | 0 |

- **SB/SH wait state:** each SB or SH to DMEM costs exactly 1 extra cycle. Dhrystone has 33 byte-store instructions per run: 31 in `strcpy` (copying a 30-character string and the final 0 byte, one byte at a time), 1 in `Proc_4`, 1 in `Proc_5` (counted from the `tb_core` instruction trace). This makes it 4.9% slower and lowers DMIPS/MHz from 0.839 to 0.800. This is a real hardware cost (the macro has no byte-write pin), not a measurement error. CoreMark writes almost only words, so it is only 0.1 to 0.3% slower.
- **Dhrystone M=0 and M=1 have the same cycle count:** a coincidence, explained in `docs/evaluation/benchmarks.md`. On `soc_top` both add the same 16,500 SB/SH cycles, so they still match (355,528).
- **Bus:** `sys_bus` adds no cycles for word reads and writes to SRAM, like the ideal memory of `tb_core`.
- **Instruction fetch:** 0 blocked cycles, because `.rodata` is in DMEM (`fw/common/link.ld`). No data-read instruction goes to IMEM to compete with instruction fetch for the port.
- **APB:** the benchmarks do not access peripherals in the measured region. APB only affects the accelerator part below.

To remove the Dhrystone difference, use a word-wise `strcpy` when the address is aligned. No hardware change is needed, because the macro has no byte-write pin.

## Accelerator speedup

The problem in `fw/bench/accel_bench.c`: C = A × B, where A and B are signed int8 16 × 16 matrices (the exact data type of the Lab 2 core) and C is int32. Three versions:

- **sw:** 3 nested `for` loops in C. The rv32i build multiplies with the libgcc software routine, the rv32im build uses the MUL instruction.
- **poll:** split into 4 × 4 blocks, each C block accumulates 4 block multiplies on the accelerator (64 block multiplies). Each multiply: write 4 words of A and 4 words of B over APB, write START, wait for `STATUS.DONE`, read 16 words of C and accumulate, write 1 to clear DONE.
- **irq:** like poll but writes CTRL = START | IRQ_EN and waits with WFI. The interrupt goes through IRQC bit 1. The handler checks `mcause = 0x8000000B` and `PENDING` bit 1, clears DONE at the accelerator, then `mret`.

Both accelerator versions produce results identical to the software version (all 256 elements compared, checksum `52119321`). The irq version receives exactly 64 interrupts.

| Config | sw | poll | irq | Poll speedup | Irq speedup |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 577,522 | 23,046 | 25,471 | 25.06× | 22.67× |
| rv32im, ENABLE_M=1 | 39,039 | 23,100 | 25,458 | 1.69× | 1.53× |

The unit is cycles for the whole 16 × 16 multiply.

Cycles of one block multiply (poll, measured with `mcycle`, each number includes 1 `csrr` instruction):

| Step | Cycles | Note |
| --- | ---: | --- |
| Load A and B | 41 | 8 DMEM reads and 8 APB writes |
| START to DONE | 24 | The accelerator computes for 12 cycles, the rest is the START write and the STATUS read over APB |
| Read C and accumulate | 164 | 16 APB reads, about 10 cycles per word |
| Clear DONE | 6 | 1 APB write |
| Total | 235 | |

Remarks:

- The accelerator computes for only 12 of the 235 cycles of each block. About 95% of the time is data transfer over APB. Reading the 16 words of C alone takes 70%.
- With rv32i, software must call the software multiply routine (about 140 cycles per multiply-add), so the accelerator is 25 times faster despite the APB overhead.
- With rv32im, the MUL instruction brings software down to about 9.5 cycles per multiply-add, so the accelerator is only 1.69 times faster. If all APB overhead were removed (64 × 12 = 768 cycles), the upper bound would be about 51 times.
- The irq version is about 37 cycles per block slower than poll: trap entry, the handler (clear DONE and read `PENDING` over APB), `mret`, and wake-up after WFI. In return, the core sleeps while waiting and could do other work. The wait loop is `csrc MIE`, check the flag, `wfi`, `csrs MIE`, which is race-free because the core takes the interrupt right at the instruction after `csrs mstatus` (D-038).
- The APB access count matches the hand calculation. Poll: 64 × (8 + 1 + 16 + 1) plus 192 STATUS reads = 1856. Irq: 64 × (8 + 1 + 16) plus 3 handler accesses each time = 1792.
- The accelerator version still has 1024 SB instructions (clearing the accumulation array with the byte-wise `memset` of `bench.c`), costing 1024 wait-state cycles, about 4% of the time.

Directions to raise the speedup: a C buffer that can be read several elements at a time (pack 2 16-bit results into 1 word if they fit), or a DMA that copies C to DMEM. Both need an accelerator RTL change or an added DMA.

## Measurement limits

- RTL simulation with Icarus, which does not include the real macro and wire delays. The official frequency comes from Genus and Innovus.
- CoreMark runs only 3 iterations (the official rules need at least 10 seconds), so this is not an official CoreMark score. The line `ERROR! Must execute for at least 10 secs` is normal. `scripts/bench_soc_run.sh` ignores this line, like `bench-core`.
- `soc_top` has no parameter to turn off wait states, so the "no wait state" comparison uses `tb_core`. Both run exactly the same instruction count, so the comparison is still fair.
- The monitor module's measured region runs from one `csrr minstret` instruction to the other, so it is 3 cycles more than the firmware `mcycle` count.
- `BAUDDIV = 1` is for simulation only. Printing is outside the measured region, so it does not affect the results.
- The 16 × 16 multiply was chosen to fit the 16 KB IMEM and DMEM and to run fast in simulation. Larger matrices give almost the same speedup, because the cost per block is fixed.

## Self-accumulating accelerator (V2, 28 Nov)

RTL simulation with Icarus, rv32im, `make bench-soc T=accel_bench`. This mode is in the frozen RTL `31de447` of the submitted layout `s63eco3`. The cycle counts below come from RTL simulation.

| Version | Cycles | Speedup over software |
| --- | ---: | ---: |
| sw | 35,219 | 1 |
| poll | 21,825 | 1.61× |
| acc (accumulate 4 blocks, read C once) | 7,779 | 4.53× |

rv32i: sw 513,282, acc 7,779, speedup 65.98×. The result matches the software version, checksum `52119321`.


## Core-only benchmarks

Dhrystone 2.2 (the version in `fw/riscv-tests/benchmarks/dhrystone`) and CoreMark 1.0 (submodule `fw/coremark`) run on `tb_core` with Icarus.
The purpose is to measure CPI and performance per MHz of the core. This is not an official CoreMark result.

### How to run

```sh
git submodule update --init --recursive   # first time, fetch riscv-tests and coremark
make bench-core                           # 4 runs, about 8 minutes
make bench-core T=dhrystone               # Dhrystone only, about 1 minute
make bench-core T=coremark CM_ITER=10     # change the CoreMark iteration count (default 3)
```

Logs are in `tb/core/out/bench/<name>.<config>.bench.log`. The `BENCH` line is the measurement result.

### Measurement method

- The `rv32i` build is compiled with `-march=rv32i_zicsr`, multiply and divide call the libgcc software routines, and it runs on `ENABLE_M=0`.
- The `rv32im` build is compiled with `-march=rv32im_zicsr` and runs on `ENABLE_M=1`.
- GCC 13.2, `-O2`, no newlib. Output goes to the testbench UART through `fw/bench/common/bench.c`.
- The bus inserts no stalls, and `+strict_timing` is enabled so the testbench checks the exact number of bubbles.
- Cycle and instruction counts come from `mcycle`/`minstret`, only in the benchmark's measured region (startup and printing excluded).
- Dhrystone/s/MHz = number of runs × 10^6 / cycles. DMIPS/MHz = Dhrystone/s/MHz / 1757.
- CoreMark/MHz = number of iterations × 10^6 / cycles.

### Latest results (12 Nov 2026)

Re-measured on the frozen RTL (8-entry BTB enabled by default), GCC 16.1 in Docker. The full table, the comparison with `soc_top` and the memory sizes are in `docs/evaluation/benchmarks.md`, section "Results on the frozen RTL".

| Benchmark | Config | Measured cycles | Instructions | CPI | Performance |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 runs | rv32i, ENABLE_M=0 | 306,522 | 282,521 | 1.085 | 0.928 DMIPS/MHz |
| Dhrystone, 500 runs | rv32im, ENABLE_M=1 | 306,021 | 267,521 | 1.144 | 0.930 DMIPS/MHz |
| CoreMark, 3 iterations | rv32i, ENABLE_M=0 | 2,376,501 | 2,154,015 | 1.103 | 1.262 CoreMark/MHz |
| CoreMark, 3 iterations | rv32im, ENABLE_M=1 | 930,994 | 854,541 | 1.089 | 3.222 CoreMark/MHz |

The sections below are from the 22 Oct measurement (GCC 13.2, no BTB).

### Results (22 Oct 2026, core commit 2193cd1)

| Benchmark | Config | Measured cycles | Instructions | CPI | Performance |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 runs | rv32i, ENABLE_M=0 | 339,028 | 291,528 | 1.163 | 1474 Dhrystone/s/MHz, 0.839 DMIPS/MHz |
| Dhrystone, 500 runs | rv32im, ENABLE_M=1 | 339,028 | 276,528 | 1.226 | 1474 Dhrystone/s/MHz, 0.839 DMIPS/MHz |
| CoreMark, 3 iterations | rv32i, ENABLE_M=0 | 2,693,735 | 2,239,763 | 1.203 | 1.114 CoreMark/MHz |
| CoreMark, 3 iterations | rv32im, ENABLE_M=1 | 1,085,261 | 939,989 | 1.155 | 2.764 CoreMark/MHz |

Notes:

- Dhrystone giving the same cycle count in both configurations is a real coincidence, not a misread log (re-checked on 26 Oct). Each configuration has its own log, the total cycles of the whole program differ (364,705 and 360,178), and `make bench-core` prints the configuration label on each line. Counted from the instruction trace (`PLUSARGS=+trace`) in the measured region, cycles = instructions + bubbles:

| Config | Instructions | Jumps (1 bubble) | MUL (1) | DIV (33) | Total cycles |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 291,528 | 47,500 | 0 | 0 | 339,028 |
| rv32im, ENABLE_M=1 | 276,528 | 45,500 | 500 | 500 × 33 = 16,500 | 339,028 |

  Each run has 1 multiply and 1 divide. The rv32i build calls libgcc `__mulsi3` and `__divsi3`: 30 more instructions and 4 jumps, that is 34 cycles. The rv32im build has 1 + 33 = 34 stall cycles. Both sides are equal at exactly 34 cycles per run, so the totals match. CPI differs because the instruction counts differ.
- CoreMark multiplies a lot in the matrix part, so RV32M is about 2.5 times faster.
- CoreMark self-checks its CRC correctly (seedcrc 0xe9f5, list 0xe714, matrix 0x1fd7, state 0x8e3a). The lines `ERROR! Must execute for at least 10 secs` and `Errors detected` are because the simulation is too short for the official run rules, and `make bench-core` ignores this error.
- CPI reflects only the core with memory without wait states. The measurements on `soc_top` and the explanation of the difference are in `docs/evaluation/benchmarks.md`.

### Memory sizes

The tb_core IMEM and DMEM are 16 KB each (`tb/core/core_tb_map.vh`). Both benchmarks fit:

| Program | .text (IMEM) | .rodata + .data + .bss (DMEM, stack not included) |
| --- | ---: | ---: |
| Dhrystone rv32i | 8,420 B | 12,396 B |
| Dhrystone rv32im | 7,008 B | 12,396 B |
| CoreMark rv32i | 15,008 B | 3,980 B |
| CoreMark rv32im | 12,892 B | 3,980 B |

CoreMark rv32i leaves only about 1.4 KB of IMEM. Switching to `-O3` or adding a print library would need 32 KB of IMEM.
Dhrystone uses a lot of DMEM because of the 10 KB `Arr_2_Glob` array, leaving about 4 KB for the stack.
