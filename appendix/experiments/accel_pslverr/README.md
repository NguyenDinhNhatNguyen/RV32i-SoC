# Experiment: `PSLVERR` on undefined accelerator offsets

The submitted RTL (`31de447`, layout `s63eco3`) returns no `PSLVERR` for reads of `0x110-0x1FC`, `0x210-0x2FC` and `0x340-0x3FC`, and for writes to `0x110-0x1FC` and `0x210-0x2FC`. `accel_apb_pslverr.patch` is a candidate fix for the address decoder.

**The patch is not applied to `rtl/`.** It passes the UVM tests below, but it has had no synthesis, gate-level simulation or physical sign-off.

## Run

From the repository root, with Verilator 5 (`--timing`):

```sh
bash appendix/experiments/accel_pslverr/run.sh .
```

The script works on temporary copies and writes its logs to a new `accel_check_*` directory. `--uvm` as the second argument runs the UVM tests on the patched copy (needs QuestaSim).

## Recorded results

Logs in `results/`, 18 Dec, Verilator, run by Hồ Thiện Nhân:

| Check | Result |
| --- | --- |
| Original decoder, 2048 transfers | 168 read and 120 write mismatches (FAIL, expected) |
| Patched decoder, 2048 transfers | 0 mismatches |
| Stress test on the patched block, 3 seeds | PASS |

UVM on the patched copy, QuestaSim 10.2c, 18 Dec: `accel_random_test`, `accel_corner_test`, `accel_acc_irq_test` and `accel_error_test` PASS (`results/questa.log`), 0 `UVM_ERROR`, 0 `UVM_FATAL`.

Second run of the same 4 tests on another machine, 18 Dec: 4/4 PASS, merged functional coverage 98.8%, assertions 100%. The missing bin is a write outside the register map, which the tests below add.

## Edge-case tests (`uvm_edge/`)

Five more UVM tests, written on top of `tb/uvm_accel` without changing it, and 12 assertions bound to the accelerator (`accel_edge_sva.sv`). QuestaSim 10.2c, 18 Dec, run by Lê Hưng Phát:

| Test | What it checks | Submitted RTL | Patched RTL (experiment) |
| --- | --- | --- | --- |
| `accel_undef_access_test` | Read and write of every undefined offset, writes to `C_BUF`, errors during a run | FAIL: 168 reads, 120 writes without `PSLVERR` | PASS |
| `accel_accum_limit_test` | 7 accumulated runs of -128 x -128 and -128 x 127, and an 8th run that wraps the 20-bit sum | PASS | PASS |
| `accel_busy_write_test` | Writes to CTRL, STATUS, `A_BUF` and `B_BUF` from cycle 3 after START to the first idle cycle | PASS | PASS |
| `accel_irq_test` | `irq = DONE & IRQ_EN` through enable, mask, clear and restart | PASS | PASS |
| `accel_reset_test` | Reset from 0 to 14 cycles after START, then a run with ACC_KEEP | PASS | PASS |

- Merged over the five tests, both versions: functional coverage 100% (6 covergroups), 12/12 assertions without a violation.
- The results of the patched RTL are an experiment and do not count for the submission.
- The 8th accumulated run is outside the spec (at most 7). The sum wraps from 524,288 to -524,288 without a flag, as `docs/spec/accel.md` says.
- Sensitivity: 11 bugs injected one at a time into the patched copy, all 11 caught (`uvm_edge/results/mutants.txt`). `start_while_busy` and `error_reaches_wrapper` are caught only by the assertions, the first run missed the second one because `s_valid` was wired to a recomputed expression in the assertion, fixed before the recorded runs.

```sh
bash appendix/experiments/accel_pslverr/uvm_edge/run_edge.sh base      # or variant, mutants
```

`uvm_edge/results/` holds the logs, the VCD files and two waveforms drawn from them with `wave_fig.py`: `accel_run.png` (one run with interrupt and a write while BUSY, submitted RTL) and `accel_pslverr.png` (`PSLVERR` before and after the patch).

The same time windows as screenshots of the QuestaSim 10.2c Wave window, from a rerun of `accel_wave_test` with the same seed: `accel_run_questa.png`, `accel_pslverr_questa_base.png` (submitted RTL) and `accel_pslverr_questa_variant.png` (patched RTL).
