# Regression and coverage

Runs every RTL test with one command, measures `soc_top` coverage, and confirms the RTL freezes (15 Nov for V1, `31de447` on 08 Dec for V2).

## How to run

At home, in the project Docker container. All submodules are required (`riscv-tests`, `riscv-arch-test`, `coremark`).

```sh
cd ~/eda/designs/rv32i-soc
git submodule update --init --recursive
scripts/eda.sh start
scripts/eda.sh run "make regress CLEAN=1"
scripts/eda.sh run "make cov-soc"
```

- `make regress` runs 20 targets in order (15 before `b3f4b25`, 17 before `e1d4602`), each with its own log in `tb/regress/`. The result table is `tb/regress/summary.txt`. It passes when the last line is `REGRESS PASS`.
- `CLEAN=1` deletes all old simulation results before running, so everything is rebuilt from source. The 15-target run of 17 Nov took 834 s, the 20-target run of 17 Dec took 2679 s (`appendix/d9/summary.txt`).
- `QUICK=1` skips the 3 slow targets (`arch-core-dut`, `bench-core`, `bench-soc`) and took about 4 minutes before the two-core targets were added. Use it after every merge.
- `LIST="fw-soc sim-boot"` runs only the selected targets.
- If one target fails, the following targets still run. A target passes when `make` returns 0 and the log has no line starting with `FAIL`.
- `make cov-soc` runs after `make regress`, because it reuses the hex files created by `fw-soc`, `fw-soc-c` and `bench-soc`.

## Regression targets

| Target | Covers | Simulator |
| --- | --- | --- |
| `lint-all` | Verilator `-Wall` for accel, core, bus, periph, `soc_top` (9 configurations) | Verilator |
| `unit-core` | ALU, regfile, decoder, imm_gen, lsu_align, CSR, muldiv, BTB | Icarus |
| `unit-bus` | `sys_bus`, `apb_bridge`, `sram_wrap`, `imem_port`, `dma_apb` | Icarus |
| `unit-periph` | Timer, GPIO, UART, IRQC, SPI, PWM, I2C, and since V2 CRC32, SYSCTRL, the second hart of the Timer, SMP, IPC FIFO, SHA-256, PMU | Icarus |
| `sim-accel`, `sim-accel-apb` | Accelerator against the golden model, through the wrapper and through APB | Icarus |
| `fw-core` | Core assembly tests on `tb_core` (hazard, trap, interrupt, WFI, multiply/divide) | Icarus |
| `isa-core` | riscv-tests rv32ui, rv32mi, rv32um on `tb_core`, 4 bus modes | Icarus |
| `fw-bus` | Assembly tests and riscv-tests through `sys_bus` and SRAM | Icarus |
| `fw-soc` | `soc.S`, `spi_pwm.S`, `i2c.S`, `dma.S`, `bus.S` and riscv-tests on `soc_top` | Icarus |
| `fw-soc-c` | C firmware on `soc_top` (`docs/design/firmware_tests.md`) | Icarus |
| `sim-boot` | UART bootloader: load, C ELF, bad CRC, bad address, timeout, strap | Icarus |
| `arch-core-dut` | riscv-arch-test 3.10.0, core side, runs and writes the signature | Icarus |
| `bench-core`, `bench-soc` | Dhrystone, CoreMark with CRC self-check, accelerator against software | Icarus |
| `fw-soc-core1`, `sim-boot-core1` | `fw-soc` and `sim-boot` built with `CORE1=1` (two cores) | Icarus |
| `bench-dual`, `bench-dual-core1` | `dual_work`: the same fixed work on one core, and with `CORE1=1` also on two cores | Icarus |
| `neg-dual-core1` | Negative tests: 3 injected bus and lock faults must each turn a passing two-core test into a FAIL | Icarus |

`arch-core-dut` does not compare signatures with Spike because `riscof` is not installed in the Docker image. The latest comparison against Spike is in `docs/verification/riscof.md` (`make arch-core`).

## Regression result (17 Nov 2026)

Commit `3289802` of `main`, with the RTL that removes the constant register bits of uart, spi, i2c and core (`513611d`, PR #12). It also includes the uncommitted regression scripts at run time (only `scripts/regress.sh`, `scripts/soc_cov.sh` and the Makefile targets were added, RTL unchanged). Verilator 5.052, Icarus 14.0, GCC 16.1. The 13 Nov run on `fa432dc` also gave 15/15 PASS.

| Target | Result | Time |
| --- | --- | ---: |
| `lint-all` | PASS 5/5 | 4 s |
| `unit-core` | 11/11 | 53 s |
| `unit-bus` | 8/8 | 2 s |
| `unit-periph` | 7/7 | 0 s |
| `sim-accel` | 40 4 × 4 multiplications match golden | 0 s |
| `sim-accel-apb` | 10 multiplications and 4 correct PSLVERR | 0 s |
| `fw-core` | 112/112 | 13 s |
| `isa-core` | 472/472 | 10 s |
| `fw-bus` | 124/124 | 3 s |
| `fw-soc` | 131/131 | 4 s |
| `fw-soc-c` | 2/2 | 25 s |
| `sim-boot` | 7/7 | 44 s |
| `arch-core-dut` | 118/118 | 28 s |
| `bench-core` | 4/4 | 195 s |
| `bench-soc` | 6/6 | 453 s |
| **Total** | **15/15 targets PASS** | 834 s |

The original table is in `appendix/ver05_regress/regress_summary.txt`.

## Regression result on V2 (09 and 10 Dec 2026)

Run again on the V2 RTL, the same RTL as the freeze `31de447`, with GCC 13.2.0, Icarus Verilog 12.0 and Verilator 5.020 (`docs/report/core.md` section X.11, footnotes d and e).

| Target | Result | Commit |
| --- | --- | --- |
| `make regress` | 17 targets pass, 0 fail | `133ae0b` (10 Dec) |
| `make regress CORE5=1` | 17 targets pass, 0 fail | `31de447` (09 Dec) |
| `make regress EXTRA=1` | 17 targets pass, 0 fail | `82371ba` (09 Dec) |
| `isa-core` | 944/944, 3 riscv-tests not built | |
| `fw-core` | 192/192 | |
| `fw-bus` | 124/124, 3 riscv-tests not built | |
| `fw-soc` | 156 pass, 0 fail | `133ae0b` |
| `fw-soc CORE1=1` | 172 pass, 0 fail | `133ae0b` |
| `sim-boot` | 7 pass, 0 fail | |

- `isa-core` is 944 instead of 472 because V2 runs 4 core configurations (M0W0, M0W1, M1W0, M1W1) instead of 2. The tests are the same: (41 rv32ui + 14 rv32mi) × 4 configurations × 4 modes = 880, plus 8 rv32um × 2 configurations with ENABLE_M=1 × 4 modes = 64.
- The 3 riscv-tests that are not built are `rv32ui-p-ma_data`, `rv32mi-p-breakpoint` and `rv32mi-p-pmpaddr` (section "Excluded tests").
- Since `b3f4b25`, `make regress` has 17 targets. The two new ones are `fw-soc-core1` and `sim-boot-core1`.
- Since `e1d4602`, `make regress` has 20 targets. The three new ones are `bench-dual`, `neg-dual-core1` and `bench-dual-core1`.

## `soc_top` coverage

`make cov-soc` builds `tb_soc` with Verilator using `--coverage-line --coverage-toggle`, configuration `ENABLE_M=1`, `ENABLE_WFI_SLEEP=1`, `ENABLE_DMA=1` (the M1W1 build of `fw-soc`). It reruns the 74 programs of this configuration:

- `soc.S`, `spi_pwm.S`, `i2c.S`, `dma.S`, `bus.S`, `smoke`, `hazard`
- 63 riscv-tests (rv32ui, rv32mi, rv32um)
- C firmware `soc_fw_rv32im`
- Dhrystone, CoreMark and `accel_bench`, rv32im build

All 74 programs PASS on Verilator. So the RTL runs correctly on two different simulators (Icarus and Verilator).

The PASS line of `tb_soc` uses a concatenated string `{"...", "..."}` as the `$display` format. Verilator prints this line as a number. `scripts/soc_cov.sh` therefore treats a run as passed when it reaches `$finish` with no `FAIL` or `ERROR` line. `tb_soc` calls `$finish` only in `end_test`, and every failure case (timeout, trap, UART) prints `FAIL`. This was tried with a deliberately wrong firmware: Verilator printed `FAIL ... (test 8)` as expected.

### Result (17 Nov 2026, `3289802`)

| | Points covered | Ratio |
| --- | ---: | ---: |
| Line (Verilator statement blocks) | 354/371 | **95.4%** |
| Toggle (each bit 0→1 and 1→0) | 18,112/22,532 | **80.4%** |

| Module | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core.v` | 98.0% | 81.0% |
| `rv32_alu.v`, `rv32_lsu_align.v`, `rv32_muldiv.v` | 100% | 100% / 100% / 99.9% |
| `rv32_csr.v` | 96.4% | 55.0% |
| `rv32_decoder.v` | 92.0% | 99.5% |
| `rv32_btb.v` | 100% | 43.1% |
| `sys_bus.v`, `apb_bridge.v`, `sram_wrap.v` | 100% | 94.6% / 95.4% / 99.3% |
| `dma_apb.v` | 95.0% | 64.1% |
| `accel_wrapper.v`, `accelerator_top.v`, `pe.v` | 95.0% / 87.5% / 100% | 98.0% / 99.9% / 99.3% |
| `timer_apb.v`, `gpio_apb.v`, `irqc_apb.v` | 100% | 68.2% / 95.9% / 64.2% |
| `uart_apb.v` | 90.0% | 65.7% |
| `spi_apb.v`, `pwm_apb.v`, `i2c_apb.v` | 87.5% / 90.0% / 82.4% | 59.5% / 34.1% / 61.2% |

The full 30-module table is in `appendix/ver05_regress/cov_soc_summary.txt`.

### 15 uncovered lines (17 points)

7 lines are `default` branches of a `case` that already lists every value, so they cannot be reached:

| Location | Reason |
| --- | --- |
| `accel_wrapper.v:97`, `accelerator_top.v:131` | FSM `default`, every state already has its own branch |
| `rv32_imm_gen.v:24` | `default` of the `case` on immediate type, every type already has a branch |
| `i2c_apb.v:205`, `pwm_apb.v:47`, `spi_apb.v:137`, `uart_apb.v:285` | `default` of an FSM or of the read address decoder |

8 lines are real situations that the SoC-level tests do not create. The last column says whether another test creates the situation (checked in the testbench code, coverage not measured):

| Location | Situation | Other test |
| --- | --- | --- |
| `rv32_core.v:322` | Instruction fetch with a bus error | Yes: `fw/tests/asm/trap.S` on `tb_core` (`fw-core`) |
| `rv32_decoder.v:180` | Invalid privileged SYSTEM instruction (not ECALL, EBREAK, MRET, WFI) | Possibly: `tb_rv32_decoder` tries hand-written and random illegal encodings |
| `dma_apb.v:151` | DMA read receives an error response | Yes: `tb_dma_apb` (`unit-bus`) |
| `uart_apb.v:236` | RX waits for the line to return to 1 after a framing error | Possibly: `tb_uart_apb` sends a frame with a bad stop bit |
| `rv32_csr.v:237`, `:246` | Write to `mcycle`, `mcycleh` | No test found |
| `uart_apb.v:101` | Disable TX and RX at the same time | No test found |
| `i2c_apb.v:143` | Read command right after START, without a write | Unsure. `i2c.S` and `tb_i2c_apb` read after a repeated START |

The unit tests run on Icarus, so their coverage is not measured. No point indicates a functional bug. The 3 "no test found" cases could be added to the block's own tests after the freeze (tests only, no RTL change).

### Low toggle

Low toggle is mostly due to bits that never change in this system, not to missing tests:

- `rv32_btb.v` (43%), `rv32_csr.v` (55%): the BTB tag and the address registers (`mepc`, `mtval`) have many high bits. IMEM is only 16 KB, so the PC bits above bit 14 are always 0.
- APB peripherals: the high bits of `PWDATA`, `PRDATA` and of the configuration registers are rarely used (UART divider, 32-bit PWM period, 64-bit timer compare value).
- `pwm_apb.v` (34%): the 32-bit counter runs only a few short PWM periods in `spi_pwm.S`.

### Remeasured 04 Dec 2026 (`c95b5ef` plus uncommitted comment fixes)

V2 RTL in the default build (3-stage core, with CRC32, GPIO and SPI interrupts, `imem_port` with `BASE`, `sys_bus` with `ENABLE_IMEM1 = 0`). 75/75 programs PASS on Verilator.

| | Points covered | Ratio |
| --- | ---: | ---: |
| Line | 372/390 | **95.4%** |
| Toggle | 18,728/23,496 | **79.7%** |

- `crc32_apb` line 100%, toggle 85.0%. `gpio_apb` line 100% (including the interrupt part).
- 18 uncovered points on 16 lines: 7 unreachable `default` lines, the `is_hpm` function (used only when `ENABLE_HPM = 1`), and 8 lines that are real situations without an SoC-level test: DMA read error (`dma_apb.v:151`, already covered in `tb_dma_apb`), fetch error `ex_ferr` (`rv32_core.v:322`), invalid SYSTEM instruction (`rv32_decoder.v:180`), writes to `mcycle` and `mcycleh` (`rv32_csr.v:276`, `285`), I2C START with READ in one command (`i2c_apb.v:143`), UART with both TX and RX disabled (`uart_apb.v:101`), UART waiting for the line to return to 1 after a bad frame (`uart_apb.v:236`).
- Lowest toggle: `pwm_apb` 34.1%, `rv32_btb` 43.1%, `rv32_csr` 54.5%, `i2c_apb` 61.2%, `dma_apb` 64.1%. Mostly because 32-bit registers are written only with small values in the tests.

### Remeasured 17 Dec 2026 on V2 RTL with SVA (`8e493c4`)

RTL unchanged. Default configuration (3-stage core, one core, no EXTRA block). Run at home with Verilator 5.055 and GCC 10.2.

| Test set | PASS | Line | Toggle |
| --- | --- | ---: | ---: |
| 82 GLS programs with SDF (`appendix/gls_soc_v2_12_sdf/`) | 82/82 | 772/809 (95.4%) | 19,281/24,130 (79.9%) |
| Plus 5 boundary tests of 10 Dec | 87/87 | 780/809 (96.4%) | 19,452/24,130 (80.6%) |
| Plus `cov_gaps.S` | **88/88** | 784/809 (**96.9%**) | 19,539/24,130 (**81.0%**) |

Verilator 5.055 splits line points differently from the version used on 17 Nov and 04 Dec (809 points, previously 371 and 390). So do not compare line percentages directly with those two measurements, compare only the lists of uncovered lines.

`fw/tests/soc/cov_gaps.S` creates the situations that the 04 Dec measurement still lacked: DMA read error, fetch error, invalid SYSTEM instruction, UART with both TX and RX disabled. This test also has the DMA copy 128 words while the core writes with `sb` and `sh`. The two lines that write `mcycle` and `mcycleh` are already covered by `csr_edge.S`.

12 lines remain unreached:

- 7 lines are unreachable `default` branches, as before.
- `is_hpm` (`rv32_csr.v:76`) is used only when `ENABLE_HPM = 1`.
- `uart_apb.v:236` and `237`: wait for the line to return to 1 after a bad frame. `tb_soc` loops TX back to RX, so it cannot create a bad frame.
- `i2c_apb.v:124` and `143`: a standalone STOP command, and START with READ in one command.

#### SVA

`tb/sva/soc_sva.sv` attaches 6 checkers to the RTL with `bind`, without editing the RTL files. `make cov-soc` enables `--assert`. A violation prints a `FAIL: SVA ...` line and makes that program FAIL.

| Block | What the assertions check |
| --- | --- |
| `sys_bus` | Request held while waiting (master side and slave side), only one master and one slave selected, response returns to the right master, at most 1 outstanding request, `err` comes with `rdata = 0`, response arrives within 200 cycles |
| `apb_bridge` | APB3: `PSEL` has at most 1 bit and only on an enabled slot, SETUP for 1 cycle then ACCESS, signals held, ends on `PREADY` |
| `rv32_core` | Instruction fetch address aligned to 4 bytes, `be` matches the address, no write to `x0`, PC after trap or MRET goes to the right target |
| `dma_apb` | Bus error stops the transfer and sets `DONE`, `ERR`. Configuration does not change while running. Completion always has `DONE` |
| `sysctrl_apb` | `BOOT_LOCK` does not clear itself. The watchdog resets only on the second expiry when `RST_EN` is set |
| `uart_fifo` | `full` and `empty` flags match the byte count, no overflow, no read when empty |

None of the 88 programs has a violation. Each assertion has a `cover` that counts how many times the situation under test really happens. Two `cover` counts are 0:

- `wait_stable` of APB: in the default configuration every slave has `PREADY = 1`, so there are no wait states.
- `no_underflow` of the FIFO: `uart_apb` never pops when the FIFO is empty.

#### Fault injection

14 faults are injected into a copy of the RTL, each run on 85 programs (without the 3 benchmarks):

| Fault | Self-checking tests FAIL | SVA FAIL | Assertion that caught it |
| --- | ---: | ---: | --- |
| Response always goes to master 0 | 4 | 4 | `rsp_owner` |
| Bus error returns non-zero `rdata` | 0 | 3 | `err_rdata` |
| `PENABLE` not deasserted | 8 | 85 | `psel_legal`, `access_end` |
| `PADDR` changes between SETUP and ACCESS | 15 | 85 | `setup_access` |
| Wrong `be` for `sh` on the upper half | 6 | 11 | `data_be` |
| Writes to `x0` allowed | 26 | 85 | `no_write_x0` |
| PC after trap off by 4 | 81 | 83 | `redirect_pc` |
| `SRC` writable while DMA is running | 1 | 1 | `cfg_locked` |
| DMA read error does not set `ERR` | 1 | 1 | `err_stops` |
| Watchdog resets on the first expiry | 1 | 2 | `fire_cause` |
| `BOOT_LOCK` can be cleared | 1 | 1 | `lock_sticky` |
| UART RX FIFO accepts when full | 0 | 2 | `level`, `no_overflow` |
| Remove the `sys_bus` grant hold | 0 | 0 | None, caught by `tb_sys_bus` |
| Ignore `APB_EN` | 0 | 0 | None, caught by `tb_apb_bridge` |

- SVA catches 12/14 faults. Two faults (`rdata` on bus error, FIFO overflow) are seen only by SVA, all SoC-level self-checking tests PASS.
- The grant-hold fault needs two cores to show up: with one core and the DMA, no master issues a new request while the other is waiting. No program in this set accesses a disabled slot (`SMP`).
- `none` (an unmodified copy) has no FAIL.

The original tables are in `appendix/cov_soc_v2/`.

## RTL freeze confirmation

On 17 Nov 2026, on commit `3289802` of `main` (after PR #12, which removes constant bits):

- 15/15 regression targets PASS, rebuilt from scratch.
- 74/74 SoC programs PASS on Verilator, same as the Icarus result.
- Verilator lint 0 warnings (see Lint status below). HAL has no errors other than the waived `CBPAHI`.
- `soc_top` line coverage 95.4%. The 7 uncovered lines are unreachable `default` branches, and the 8 rare situations mostly already have their own tests outside the SoC level.

The RTL qualifies for the freeze. After 15 Nov, every RTL change must rerun `make regress` and `make cov-soc`, then add a row to the table below.

| Date | Commit | Regression | Coverage line / toggle | Notes |
| --- | --- | --- | --- | --- |
| 13 Nov | `fa432dc` | 15/15 PASS | 95.4% / 80.3% | First run |
| 17 Nov | `3289802` | 15/15 PASS | 95.4% / 80.4% | After `513611d` (removed constant register bits in uart, spi, i2c, core). Same 15 uncovered lines. RTL freeze confirmed |

## Lint status

Goal: all RTL lint-clean (0 warnings) after every merge into `main`, kept until the 15 Nov RTL freeze.

### How to run lint

Always run in the project Docker container (Verilator 5.052). A Verilator installed directly on the machine is usually older and reports wrongly, for example it does not know the `UNUSEDSIGNAL` code.

```sh
cd ~/eda/designs/rv32i-soc
git pull
scripts/eda.sh start
scripts/eda.sh run "make lint-all"
```

It passes when the last line is `LINT-ALL PASS`. `make lint-all` runs in order:

| Target | Covers |
| --- | --- |
| `lint-accel` | `rtl/accel`, top `accel_apb` |
| `lint-core` | Each `rtl/core` block, combinations of `ENABLE_M`, `ENABLE_WFI_SLEEP`, `ENABLE_BTB` |
| `lint-bus` | Each `rtl/bus` and `rtl/mem` block, values of `N_MASTER`, `BANK_W` |
| `lint-periph` | Each `rtl/periph` block, default parameters |
| `lint-soc` | `soc_top` with `ENABLE_M` × `ENABLE_WFI_SLEEP` × `ENABLE_DMA` (8 configurations), plus 1 configuration with SPI, PWM, I2C, DMA disabled |

If one target fails, the following targets still run, and a summary table is printed at the end.

### When there is a warning

1. RTL of another block is not fixed by the person running lint. The `%Warning` line goes to the block owner (assignment table in `README.md`).
2. Record one FAIL row in the table below, with the block name and the warning code.
3. Rerun after the block owner has fixed it, and record one more PASS row.

A waiver is used only with a reason and must have a comment explaining it right next to it. Current waivers (12 Nov):

- `lint_off UNUSEDSIGNAL`: 2 places in `accel_wrapper.v` (`s_addr[1:0]` because only word access is used, `core_busy`/`core_done` because the wrapper counts LAT itself).
- `unused_ok` wires collecting bits that are intentionally unused: `rv32_regfile.v`, `rv32_btb.v`, `soc_top.v`, `uart_apb.v`, `irqc_apb.v`, `spi_apb.v`, `i2c_apb.v`.
- `gpio_apb` is lint-clean only with `W = 32` (note in `soc_top.v`).

When a new waiver is added, update this list.

### HAL on the server (before the RTL freeze)

HAL is the Cadence lint tool, available in Xcelium 24.03 on the server. Run it once before 15 Nov for an additional view. The project criterion is still 0 Verilator warnings, HAL warnings are only recorded and are reported to the block owner if they are real errors.

On the server, in the repo directory:

```sh
git pull
make lint-hal
bash scripts/save_reports.sh lint/run_hal appendix/lint_hal
```

- `make lint-hal` runs `xrun -hal` on `soc_top` (same files as `lint-soc`, default parameters), prints the message count by level (`*F`, `*E`, `*W`, `*N`) and by rule, and saves it in `lint/run_hal/summary.txt`.
- The command reports an error when there is a `*F`, or an `*E` of a rule that is not in the waive list. In that case read `lint/run_hal/xrun.log` and report to the block owner as in the section above.
- The default waive list has only `CBPAHI` (variable `WAIVE` in `scripts/hal_lint.sh`). With `make lint-hal WAIVE=` every `*E` makes the run FAIL.
- If it reports `no HAL log`, this `xrun` version does not accept `-hal`. Try `hal -help` to see the separate HAL command and record it here.
- The third command copies `summary.txt` and the logs into `appendix/lint_hal/` to be committed. The RTL contains nothing from the PDK, so the logs can be committed.

#### HAL waiver: `CBPAHI`

`xmhelp hal CBPAHI`: a register or output port is driven by a combinational path that crosses several module levels. This is guidance for easier timing closure, not a functional error. The Cadence default level is `E`.

The 13 Nov run has 576 `CBPAHI` messages and no other `*E`. The most are in `accel_wrapper.v` (259), `pe.v` (128), `rv32_btb.v` (40), `rv32_regfile.v` (31), `rv32_core.v` (27). Example in the core: the bus wait signal (`wb_wait`) goes through `pipe_stall` and `ex_go` to the `ex_*_q` flops. This path is intentional: the pipeline must stall in the same cycle that the bus is not ready.

The RTL is not changed for this rule. Reasons:

- Removing `CBPAHI` would require inserting flops into the stall path and the APB decode path. That would change the cycle behaviour of the core and the accelerator right before the RTL freeze.
- The timing of these paths has already been checked by STA (Genus and Tempus, `docs/implementation/timing_results.md`).

The waiver is in `WAIVE` in `scripts/hal_lint.sh`. `summary.txt` still counts `CBPAHI` per file for reporting.

### HAL results

| Date | Commit | Xcelium | `*F` | `*E` | `*W` | `*N` | Result | Notes |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- | --- |
| 13 Nov | `7008da2` | 24.03-s013 | 0 | 576 | 1931 | 707 | PASS after waiver | All 576 `*E` are `CBPAHI`. Most `*W`: `MAXLEN` 343 (long lines), `STYVAL` 319, `SYNPRT` 175, `NBGEND` 149. Report in `appendix/lint_hal/` |

### Results

| Date | `main` commit | Verilator | Result | Notes |
| --- | --- | --- | --- | --- |
| 28 Oct | `b00b132` | 5.052 | PASS 5/5 | First run. Added `lint-periph` and `lint-all` |
| 07 Nov | `19d79c6` | 5.052 | PASS 5/5 | Has SPI, PWM (separate lint and inside `soc_top`). `i2c_apb.v` was empty so SKIP, waiting for the RTL |
| 10 Nov | `2b7c6bf` | 5.052 | FAIL | `spi_apb` lost its `unused_ok` wire in a merge (`lint-soc`), `i2c_apb` has 3 warnings (`lint-periph`) |
| 10 Nov | `cba0199` | 5.052 | PASS 5/5 | `spi_apb`, `i2c_apb` fixed and I2C integrated into `soc_top` |
| 11 Nov | `eb84067` | 5.052 | PASS 5/5 | `lint-soc` adds the configuration with SPI, PWM, I2C, DMA disabled (9 configurations) |
| 12 Nov | `16b790b` | 5.052 | PASS 5/5 | After `eced27a` (`i2c_apb` localparam moved out of generate) and `b3c6518`. Waivers unchanged |
| 13 Nov | `c92f53c` | 5.052 | PASS 5/5 | After the HAL run. Compared with `16b790b`, the RTL changed only 1 line in `accel_apb.v`. Waivers unchanged |

## riscv-tests status

Updated after every core phase. The riscv-tests table is generated by `python3 scripts/isa_status.py` after `make isa-core`.

- riscv-tests: submodule `fw/riscv-tests`, pinned to commit `3df703cd52d5` (19 Oct 2026), env `p` (nested submodule `env` at `6de71edb142b`). Fetch with: `git submodule update --init --recursive fw/riscv-tests`.
- Linked with `fw/common/link_isa.ld` (all sections in IMEM, see D-029).
- tb_core configuration: `M<ENABLE_M>W<ENABLE_WFI_SLEEP>`. Each cell is the number of modes that passed out of 4 modes (nominal with `+strict_timing`, stall1, stall2, stall3).

### Current result (after P7, RV32M)

Total: rv32ui-p 41/41, rv32mi-p 14/14 and rv32um-p 8/8 applicable tests, 472/472 runs passed. rv32um runs only with ENABLE_M=1. The table below is the V1 run with 2 configurations. V2 runs 4 configurations and passes 944/944 runs (section "Regression result on V2").

History: P4 passed 440/440 (rv32ui, rv32mi). P7 added rv32um.

#### riscv-tests

| Test | M0W0 | M1W1 | Result |
| --- | --- | --- | --- |
| rv32ui-p-add | 4/4 | 4/4 | PASS |
| rv32ui-p-addi | 4/4 | 4/4 | PASS |
| rv32ui-p-and | 4/4 | 4/4 | PASS |
| rv32ui-p-andi | 4/4 | 4/4 | PASS |
| rv32ui-p-auipc | 4/4 | 4/4 | PASS |
| rv32ui-p-beq | 4/4 | 4/4 | PASS |
| rv32ui-p-bge | 4/4 | 4/4 | PASS |
| rv32ui-p-bgeu | 4/4 | 4/4 | PASS |
| rv32ui-p-blt | 4/4 | 4/4 | PASS |
| rv32ui-p-bltu | 4/4 | 4/4 | PASS |
| rv32ui-p-bne | 4/4 | 4/4 | PASS |
| rv32ui-p-fence_i | 4/4 | 4/4 | PASS |
| rv32ui-p-jal | 4/4 | 4/4 | PASS |
| rv32ui-p-jalr | 4/4 | 4/4 | PASS |
| rv32ui-p-lb | 4/4 | 4/4 | PASS |
| rv32ui-p-lbu | 4/4 | 4/4 | PASS |
| rv32ui-p-ld_st | 4/4 | 4/4 | PASS |
| rv32ui-p-lh | 4/4 | 4/4 | PASS |
| rv32ui-p-lhu | 4/4 | 4/4 | PASS |
| rv32ui-p-lui | 4/4 | 4/4 | PASS |
| rv32ui-p-lw | 4/4 | 4/4 | PASS |
| rv32ui-p-or | 4/4 | 4/4 | PASS |
| rv32ui-p-ori | 4/4 | 4/4 | PASS |
| rv32ui-p-sb | 4/4 | 4/4 | PASS |
| rv32ui-p-sh | 4/4 | 4/4 | PASS |
| rv32ui-p-simple | 4/4 | 4/4 | PASS |
| rv32ui-p-sll | 4/4 | 4/4 | PASS |
| rv32ui-p-slli | 4/4 | 4/4 | PASS |
| rv32ui-p-slt | 4/4 | 4/4 | PASS |
| rv32ui-p-slti | 4/4 | 4/4 | PASS |
| rv32ui-p-sltiu | 4/4 | 4/4 | PASS |
| rv32ui-p-sltu | 4/4 | 4/4 | PASS |
| rv32ui-p-sra | 4/4 | 4/4 | PASS |
| rv32ui-p-srai | 4/4 | 4/4 | PASS |
| rv32ui-p-srl | 4/4 | 4/4 | PASS |
| rv32ui-p-srli | 4/4 | 4/4 | PASS |
| rv32ui-p-st_ld | 4/4 | 4/4 | PASS |
| rv32ui-p-sub | 4/4 | 4/4 | PASS |
| rv32ui-p-sw | 4/4 | 4/4 | PASS |
| rv32ui-p-xor | 4/4 | 4/4 | PASS |
| rv32ui-p-xori | 4/4 | 4/4 | PASS |
| rv32mi-p-csr | 4/4 | 4/4 | PASS |
| rv32mi-p-illegal | 4/4 | 4/4 | PASS |
| rv32mi-p-instret_overflow | 4/4 | 4/4 | PASS |
| rv32mi-p-lh-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-lw-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-ma_addr | 4/4 | 4/4 | PASS |
| rv32mi-p-ma_fetch | 4/4 | 4/4 | PASS |
| rv32mi-p-mcsr | 4/4 | 4/4 | PASS |
| rv32mi-p-sbreak | 4/4 | 4/4 | PASS |
| rv32mi-p-scall | 4/4 | 4/4 | PASS |
| rv32mi-p-sh-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-shamt | 4/4 | 4/4 | PASS |
| rv32mi-p-sw-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-zicntr | 4/4 | 4/4 | PASS |
| rv32um-p-div | - | 4/4 | PASS |
| rv32um-p-divu | - | 4/4 | PASS |
| rv32um-p-mul | - | 4/4 | PASS |
| rv32um-p-mulh | - | 4/4 | PASS |
| rv32um-p-mulhsu | - | 4/4 | PASS |
| rv32um-p-mulhu | - | 4/4 | PASS |
| rv32um-p-rem | - | 4/4 | PASS |
| rv32um-p-remu | - | 4/4 | PASS |

#### Excluded tests

| Test | Reason |
| --- | --- |
| rv32ui-p-ma_data | Needs misaligned loads/stores to execute correctly (in hardware or with an emulating trap handler). The core raises a misaligned-address exception as described in section 4.1, and env `p` has no emulator, so the test stops at trap mcause 4 on the very first instruction. The rv32mi tests `ma_addr`, `lh/lw/sh/sw-misaligned` check exactly this trap behaviour and all pass |
| rv32mi-p-breakpoint | Needs a debug trigger (`tselect`, `tdata1`). The core has no Sdtrig, so `csrw tselect` is illegal and test 2 reports an error |
| rv32mi-p-pmpaddr | Needs PMP (`pmpcfg0`, `pmpaddr0`). The core has no PMP |

#### Assembly tests (`make fw-core`)

| Test | M0W0 | M0W1 | M1W0 | M1W1 | Content |
| --- | --- | --- | --- | --- | --- |
| smoke | 4/4 | 4/4 | 4/4 | 4/4 | Every RV32I instruction with boundary operands (P3) |
| hazard | 4/4 | 4/4 | 4/4 | 4/4 | Forwarding, load-use, branches, held registers (P3) |
| trap | 4/4 | 4/4 | 4/4 | 4/4 | Reset values and CSR masks, nonexistent CSRs and writes to read-only CSRs, every synchronous exception (mcause, mepc, mtval, rd and memory unchanged), mstatus on trap and MRET, mcycle, minstret, time |
| irq | 4/4 | 4/4 | 4/4 | 4/4 | mip follows the ports, MIE and mie block interrupts, priority MEI > MSI > MTI, precise interrupts (90 different interrupt times inside a computation), no interrupt taken after an instruction that clears MIE / mie |
| wfi | 4/4 | 4/4 | 4/4 | 4/4 | WFI with MIE = 0 and MIE = 1, a source disabled in mie does not wake, a pending interrupt means no sleep, sleep cycle count, mepc = PC(WFI)+4 |
| muldiv | 4/4 | 4/4 | 4/4 | 4/4 | M0: M instructions are illegal, mtval = instruction encoding, rd unchanged. M1: forwarding into and out of the M unit, load right before an M instruction, M result used as store address/data and branch condition, rd = x0, interrupt landing in the middle of a division at 60 different times |
| wfi_pending | 4/4 | 4/4 | 4/4 | 4/4 | Pending interrupt (D-038): with MIE = 0, WFI acts as a NOP with 0 sleep cycles. `csrs mstatus` right before WFI traps at WFI. A `csrs` then `csrc mstatus` window takes the interrupt at `csrc`. A race-free wait loop ends after one interrupt. `csrs mie` while MIE = 1 takes the interrupt at the next instruction |

Total `make fw-core`: 7 tests × 4 configurations × 4 modes = 112/112 runs passed (96/96 before `wfi_pending` was added in D-038).

`wfi` sleep cycles (nominal): with W1 the core sleeps 801 of 1003 cycles and executes only 177 instructions. With W0 (WFI is a NOP, waiting is done by a loop) the same test executes 625 instructions in 954 cycles.
