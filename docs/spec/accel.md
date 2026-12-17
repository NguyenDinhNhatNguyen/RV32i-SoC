# Matrix-multiply accelerator specification

The Lab 2 accelerator (4x4 systolic array) is wrapped as a peripheral so the CPU can control it with `sw`/`lw` instructions. Base `0x3000_0000`, 4 KB window, connected to APB slot 7 of `soc_top`.

## 1. Files

| File | Role |
| --- | --- |
| `rtl/accel/pe.v`, `rtl/accel/accelerator_top.v` | Lab 2 core: 16 PEs, each PE does a signed 8x8 multiply with 20-bit accumulation |
| `rtl/accel/accel_wrapper.v` | Registers, A and B buffers, IDLE → CLR → RUN FSM, skew generator, interrupt |
| `rtl/accel/accel_apb.v` | APB3 shell: word access only, `PSLVERR` for undefined addresses and for writes to C_BUF |
| `fw/accel.h` | Register macros and the `accel_matmul()` function for firmware |
| `tb/unit/tb_accel_wrapper.v` | 40 random multiplies and boundary cases, compared with the golden model |
| `tb/unit/tb_accel_apb.v` | 10 multiplies through APB and 4 `PSLVERR` checks |
| `fw/tests/soc/soc.S` | The `soc` test: matrix multiply on the accelerator in the full SoC |

## 2. Register map

| Offset | Name | Access | Meaning |
| --- | --- | --- | --- |
| 0x000 | CTRL | W | bit0 START (accepted only when idle), bit1 IRQ_EN |
| 0x000 | CTRL | W | bit2 ACC_KEEP: written together with START, adds to the sum of the previous runs without clearing |
| 0x000 | CTRL | R | bit1 IRQ_EN |
| 0x004 | STATUS | R | bit0 BUSY, bit1 DONE |
| 0x004 | STATUS | W | Write 1 to bit1 to clear DONE |
| 0x008 | INFO | R | `{N, DW, AW, LAT}`, 8 bits each, from MSB down. Currently `0x0408_140A` |
| 0x100–0x10C | A_BUF | RW | 16 bytes of matrix A, `A[i][k]` at byte `i*4+k`, little-endian in the word |
| 0x200–0x20C | B_BUF | RW | 16 bytes of matrix B, `B[k][j]` at byte `k*4+j` |
| 0x300–0x33C | C_BUF | R | 16 results, `C[i][j]` at word `i*4+j`, 20 bits sign-extended to 32 bits |

- Writes to A, B or CTRL while BUSY are ignored.
- Through APB, offsets 0x00C–0x0FC, offsets from 0x400 up and every write to C_BUF return `PSLVERR`. The core takes an access fault instead of reading 0.
- `irq = DONE & IRQ_EN`, level type, goes into the interrupt collector (`docs/spec/periph.md` section 4).

## 3. Firmware sequence

1. Write A to A_BUF and B to B_BUF (4 `sw` instructions per matrix).
2. Write CTRL = 1 (or 3 when using the interrupt).
3. Wait for STATUS.DONE = 1 (or wait for the interrupt). It takes 12 cycles: 1 CLR cycle and LAT = 10 RUN cycles.
4. Read the 16 words of C_BUF.
5. Write STATUS = 2 to clear DONE.

`accel_matmul(a, b, c)` in `fw/accel.h` does exactly these steps by polling.

**Accumulating several blocks (V2):** when computing one result block from several K blocks, write CTRL = START the first time and START | ACC_KEEP on the following times, and read C only after the last one. At most 7 consecutive runs (1 clearing START and at most 6 STARTs with ACC_KEEP, so K ≤ 28), because the sum is 20-bit signed (7 × 4 × 16,384 = 458,752, limit 524,287). There is no hardware overflow flag.

## 4. Internal operation

- **IDLE:** wait for START.
- **CLR (1 cycle):** pulses `start` and `clear` to the Lab 2 core, clearing the accumulators and the pass-through registers.
- **RUN (LAT = 3N − 2 = 10 cycles):** at cycle `t`, row `i` receives `A[i][t-i]` and column `j` receives `B[t-j][j]`, and 0 is fed outside the range. DONE is set when RUN ends.
- The core returns one result row at a time, selected by the one-hot `row_sel`. The wrapper takes the row from the C_BUF address (`widx[3:2]`) and the column from `widx[1:0]`.

## 5. Integrating the Lab 2 core (25 Oct)

| Question | Lab 2 core | How the wrapper handles it |
| --- | --- | --- |
| Signed or unsigned | Signed, 8-bit, 20-bit accumulation | `SIGNED = 1` |
| Does the core skew the data itself | No, `a_row*`, `b_col*` go straight to the array edge | Keep the skew generator in the wrapper |
| Is there start/busy/done | Yes. `busy` lasts 10 cycles after `start`, `valid_in = busy` | Pulse `start` together with `clear` in CLR, `busy` coincides with the 10 RUN cycles |
| How results come out | One row is read through `row_sel`, complete after 3N − 2 = 10 cycles | `LAT = 10`, `row_sel` comes from the C_BUF address |

Changes made inside the Lab 2 core:

- `pe.v` gets an `en` pin. The pass-through and accumulation registers update only when `en = 1`, and `accelerator_top` connects `en = busy`. This lets Genus gate the clock (Yosys counts 863/864 flops with enable).
- `clr_acc` also clears the pass-through registers, because when `en = 0` they keep the value of the previous run.
- Added `` `timescale `` to match the other files (Verilator reports TIMESCALEMOD).

The core parameters are fixed at N = 4, DW = 8, AW = 20. The default wrapper parameters are kept.

## 6. Verification

| Command | Passes when |
| --- | --- |
| `make lint-accel` | 0 `%Warning` |
| `make sim-accel` | `PASS: 40 matrix multiplies 4x4 match the golden model` |
| `make sim-accel-apb` | `PASS: APB3 - 10 multiplies and 4 PSLVERR checks correct` |
| `make fw-soc` | The `soc` test PASSes (matrix multiply through APB in the full SoC) |
| `make wave-accel` | Opens GTKWave with the preset `tb/unit/accel.gtkw` |

The wave preset preselects `dut.state`, `dut.busy`, `dut.done`, `dut.cnt`, `dut.a_feed`, `dut.b_feed`, `irq`. The IDLE → CLR → RUN FSM view and the skewed data work well as figures.

Result of 25 Oct: check 2 PASS, lint 0 warnings, `unit-bus` 7/7, `fw-soc` 126/126.
