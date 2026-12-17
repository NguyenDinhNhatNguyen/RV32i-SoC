# Matrix-multiply energy per accelerator mode

Gate-level energy measurement of one 16 × 16 int8 matrix multiplication on `soc_top`, for each way of running it: software, accelerator with polling, accelerator with interrupt and WFI, and the new self-accumulating mode (`ACC_KEEP`). The results cover the power of the new accelerator mode and the polling-versus-WFI comparison.

## 1. Why the modes are separated

`accel_bench` runs all 4 methods back to back in one program. The power flow (`docs/implementation/power_results.md`) takes SAIF from reset release to the `tohost` write, so it gives only the average power of the whole program and cannot separate the methods.

For this reason `accel_bench.c` has an extra option `-DACCEL_MODE=<k>`. Each image runs only one method:

| Image | `ACCEL_MODE` | Content |
| --- | --- | --- |
| `accel_mode0_rv32im` | 0 | Only generates the matrices and computes the checksum (baseline) |
| `accel_mode1_rv32im` | 1 | Software, MUL instruction |
| `accel_mode2_rv32im` | 2 | Accelerator, polling `STATUS.DONE` |
| `accel_mode3_rv32im` | 3 | Accelerator, interrupt through IRQC, core sleeps with WFI |
| `accel_mode4_rv32im` | 4 | Self-accumulating accelerator (`ACC_KEEP`), C read once per block |

- The images print nothing to the UART. The UART costs about 250 cycles per byte and would swamp the part being measured.
- Every image generates the same matrices and computes the same checksum. The result is compared with the checksum of the full benchmark (`52119321`), and a mismatch makes `tohost` differ from 1.
- **Energy of one method = energy of its image − energy of the `accel_mode0` image.**
- The full `accel_bench` is unchanged (186,673 cycles, accelerator speedup 4.527 as before).

## 2. RTL simulation (03 Dec)

```sh
make bench-soc-accel-modes
```

All 5 images PASS on `tb_soc` (3-stage core, M1W1).

| Image | Cycles, whole image | Minus baseline | Cycles, measured region (monitor) |
| --- | --- | --- | --- |
| `accel_mode0_rv32im` | 7,056 | | |
| `accel_mode1_rv32im` (sw) | 42,274 | 35,218 | 35,219 |
| `accel_mode2_rv32im` (poll) | 28,899 | 21,843 | 21,826 |
| `accel_mode3_rv32im` (irq) | 31,585 | 24,529 | 24,485 |
| `accel_mode4_rv32im` (acc) | 14,840 | 7,784 | 7,782 |

GLS (`make gls-soc-home T='accel_mode0_rv32im accel_mode4_rv32im'`, Yosys netlist, iverilog) also PASSes: 7,055 and 14,839 cycles, 1 cycle fewer than RTL as in the power flow.

The baseline-subtracted counts match the measured-region cycle counts to within 44 cycles at most (the irq image has extra interrupt setup). The energy subtraction in section 4 therefore leaves only the matrix multiplication.

## 3. Running on the server

Pack the 15 hex files and `tohost` files of the 5 images (3 files per image):

```sh
make bench-soc-accel-modes
tar czf tb/soc/out/accel_modes.tgz tb/core/out/bench_soc/accel_mode{0,1,2,3,4}_rv32im.{imem.hex,dmem.hex,tohost}
```

On the server, in the repository checkout (after `git pull`). The netlist is synthesised at 9 ns, the same STA netlist used by the power flow. GLS and Genus power run at 10 ns:

```bash
tar xzf accel_modes.tgz
M="accel_mode0_rv32im accel_mode1_rv32im accel_mode2_rv32im accel_mode3_rv32im accel_mode4_rv32im"
nohup bash -c "PERIOD=9 make synth-soc && \
  NETLIST=syn/out_soc/soc_top_netlist.v make gls-soc-saif PWR_TESTS='$M' && \
  NETLIST=syn/out_soc/soc_top_netlist.v T='$M' make power-soc" > ~/v2_accel_power.log 2>&1 &
```

Results are in `syn/out_soc/power/summary.md`, per-block power in `syn/out_soc/power/<image>/power_hier.rpt`.

## 4. Results (server, 03 Dec)

Run at commit `f6e5590`, 3-stage core. The `soc_top` netlist was synthesised at 9 ns. Zero-delay GLS and Genus power at 10 ns, slow corner (0.9 V, 125 °C), activity from SAIF. All 5 images PASS at gate level. Reports are in `appendix/power_accel_v2/`.

| Image | GLS cycles | Leakage | Internal | Switching | Total (mW) | Energy (nJ) |
| --- | --- | --- | --- | --- | --- | --- |
| `accel_mode0_rv32im` (baseline) | 7,055 | 0.0198 | 0.3400 | 0.1273 | 0.4872 | 34.4 |
| `accel_mode1_rv32im` (sw) | 42,273 | 0.0199 | 0.3836 | 0.1449 | 0.5485 | 231.9 |
| `accel_mode2_rv32im` (poll) | 28,898 | 0.0199 | 0.3548 | 0.1343 | 0.5090 | 147.1 |
| `accel_mode3_rv32im` (irq) | 31,584 | 0.0198 | 0.3458 | 0.1294 | 0.4950 | 156.3 |
| `accel_mode4_rv32im` (acc) | 14,839 | 0.0194 | 0.3509 | 0.1258 | 0.4961 | 73.6 |

Energy = total power × cycles × 10 ns. Subtracting the baseline image gives the part of one 16 × 16 multiplication:

| Method | Cycles | Energy per multiplication | Average power | Energy relative to software |
| --- | --- | --- | --- | --- |
| Software (MUL) | 35,218 | 197.5 nJ | 0.561 mW | 1 |
| Accelerator, poll | 21,843 | 112.7 nJ | 0.516 mW | 1.75x lower |
| Accelerator, irq and WFI | 24,529 | 122.0 nJ | 0.497 mW | 1.62x lower |
| **Accelerator, acc** | **7,784** | **39.2 nJ** | **0.504 mW** | **5.0x lower** |

Power of the 16 PEs alone (sum of the `u_accel_u_wrap_u_core_ROW[i].COL[j].u_pe` instances in `power_hier.rpt`):

| Image | 16 PEs | Whole SoC |
| --- | --- | --- |
| baseline, sw | 0.0020 mW | 0.487 and 0.549 mW |
| poll | 0.0056 mW | 0.509 mW |
| irq | 0.0053 mW | 0.495 mW |
| acc | 0.0089 mW | 0.496 mW |

Genus keeps hierarchy only for the 16 PEs. The APB interface, buffers A, B and C, and the accelerator FSM are merged into the `soc_top` level, so they cannot be reported separately.

## 5. Observations

- **Self-accumulating mode:** it costs 39.2 nJ per multiplication, 2.9x lower than poll and 5.0x lower than software. The gain comes almost entirely from the shorter run time (7,784 versus 21,843 cycles). The average SoC power barely changes (0.50 to 0.52 mW).
- **Polling versus WFI:** irq with WFI has about 4 % lower power than poll, but runs 12 % longer because it enters and leaves the interrupt 64 times. Total energy is therefore about 8 % higher than poll. Each wait for the accelerator is only about 22 cycles, too short for WFI sleep to pay off.
- The PE array uses less than 2 % of the SoC power, even in acc mode. The PEs are clock-gated by `busy` and run only about 64 × 22 = 1,408 of the 14,839 cycles of the acc image. Most of the energy is the core, the SRAM and the clock tree, which run during the whole wait. Saving energy therefore means shortening the run time, as the acc mode does.
- Software has the highest power (0.561 mW) because the core computes continuously, with no APB wait.

## 6. Limitations

- The numbers are pre-layout, slow corner, with no real wires and no real clock tree. Post-layout power is about twice as high (`docs/implementation/power_results.md` section 9), but the ratios between modes should stay almost the same.
- The 9 ns netlist of the current `main` (with CRC32, GPIO interrupt and SPI) differs from the earlier STA netlist, so it cannot be compared directly with the `accel_bench_rv32im` figures in `docs/implementation/power_results.md`.
- Not measured with the 5-stage core.
