# C firmware on the SoC

C programs run on `soc_top` in `tb_soc`. They check the peripherals, interrupts, the accelerator and the multiply/divide instructions from the software side. This complements the assembly tests in `fw/tests/soc` (`make fw-soc`).

## How to run

```sh
cd ~/eda/designs/rv32i-soc
scripts/eda.sh start
scripts/eda.sh run "make fw-soc-c"
```

Pass when the last line is `fw-soc-c: 2 passed, 0 failed`.

| Build | `tb_soc` configuration | Notes |
| --- | --- | --- |
| `soc_fw_rv32i` | M0W0 (`ENABLE_M=0`, no sleep on WFI) | The `MUL` instruction must cause an illegal instruction trap |
| `soc_fw_rv32im` | M1W1 (`ENABLE_M=1`, WFI sleeps, DMA present) | Checks all 8 instructions of the M extension |

The timeout is 2,000,000 cycles. One run needs about 65,000 cycles (rv32i) and 250,000 cycles (rv32im).

## Files

| File | Content |
| --- | --- |
| `fw/tests/soc_c/soc_fw.c` | Test program |
| `fw/tests/soc_c/soc_hw.h` | Addresses and register bits of Timer, UART, GPIO, IRQC, and the CSR bits |
| `fw/bench/common/crt0.S` | Startup: `gp`, `sp`, clear `.bss`, set BAUDDIV = 1, call `main`, wait for the UART to finish sending, write `tohost` |
| `fw/bench/common/bench.c` | `bench_printf` over the UART |
| `fw/common/link.ld` | `.text` in IMEM, data and stack in DMEM |

If `main` returns 0, crt0 writes `tohost = 1` (PASS). If it returns code `n`, `tohost = 2n + 1` and the testbench prints `FAIL ... (test n)`.

## Check groups

| Error code | Group | Check |
| --- | --- | --- |
| 1-3 | `crt0` | `.data` variables have their initial value, `.bss` is zero, the `.rodata` table reads correctly |
| 4-7 | `uart` | Print the hello line, TX done, send 1 byte and receive it back through loopback, no error flag |
| 8-10 | `gpio` | DIR = 0 reads `PAD_IN`, DIR = 1 reads back the output value, return to the initial state |
| 11-13 | `timer` | `mtime` increments, the CSR `time` matches `MTIME`, `MTIMECMP` has its reset value |
| 14-16 | `timer` | Timer interrupt wakes WFI, software interrupt MSIP, correct `mcause` |
| 17-19 | `accel` | 3 sets of 4 x 4 matrices (random, boundary -128 and 127, identity matrix) compared with the C golden model, waiting by polling |
| 20-22 | `accel_irq` | Accelerator DONE becomes an external interrupt through IRQC, the handler clears DONE, the result matches the golden model |
| 23-25 | `uart_irq` | UART RXNE becomes an external interrupt through IRQC, the handler reads the byte |
| 26-28 | `rv32um` | MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU compared with a shift-and-add model. Includes divide by zero and INT_MIN / -1 |
| 26-28 | `no_m` | rv32i build: `MUL` causes a trap with code 2 and does not write `rd` |

Each group prints a line `soc_fw: <group> ok` over the UART. `make fw-soc-c` collects these lines from the log.

The log also shows two odd characters at the start of a line (byte 0xA7 and `<`). These are bytes that the UART test sends through loopback, not an error.

## Check that the tests catch errors

On 12 Nov, 3 deliberate errors were made in a copy of `soc_fw.c`. All 3 FAIL with the expected code:

| Injected error | Result |
| --- | --- |
| Accelerator golden model off by 1 in row 2 | FAIL code 17 |
| `mulhu` replaced by `mul` | FAIL code 26, prints the wrong operation |
| `PAD_IN` expected value wrong by 1 bit | FAIL code 8 |

## Results

| Date | `main` commit | Result | Notes |
| --- | --- | --- | --- |
| 12 Nov | `16b790b` | PASS 2/2 | rv32i 65,428 cycles, rv32im 247,981 cycles. `fw-soc` still 131/131 |
