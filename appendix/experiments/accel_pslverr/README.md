# Experiment: `PSLVERR` on undefined accelerator offsets

The submitted RTL (`31de447`, layout `s63eco3`) returns no `PSLVERR` for reads of `0x110-0x1FC`, `0x210-0x2FC` and `0x340-0x3FC`, and for writes to `0x110-0x1FC` and `0x210-0x2FC`. `accel_apb_pslverr.patch` is a candidate fix for the address decoder.

**The patch is not applied to `rtl/`.** It has had no UVM run, synthesis, gate-level simulation or physical sign-off.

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
