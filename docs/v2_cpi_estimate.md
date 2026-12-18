# CPI estimate of the 5-stage core

Estimates the CPI of a 5-stage core (IF, ID, EX, MEM, WB) from traces of the current 3-stage core. These are the numbers for the V2 gate C0. Run date: 28 Nov 2026.

## 1. How to run

Run in the container (`scripts/eda.sh run "..."`):

```sh
make bench-core PLUSARGS=+trace
python3 scripts/cpi5_estimate.py tb/core/out/bench/*.bench.log
```

- `+trace` makes the log of each benchmark grow to 13 to 100 MB.
- With `+trace`, the Makefile prints `[FAIL] coremark_*: CoreMark could not verify its result`. This is a false failure. UART characters are printed in the middle of trace lines, so `grep` does not match. The `PASS:` line of the simulation is still correct and the CoreMark CRC is still `crclist 0xe714`, `seedcrc 0xe9f5`.
- Run again without `+trace` to get clean benchmark results.

## 2. What the script counts

`scripts/cpi5_estimate.py` reads the committed instructions in the trace and the `BENCH` lines in the log.

- It counts only inside the BENCH region, from the `mcycle` read of `bench_start` to the `mcycle` read of `bench_stop`. The counted instructions differ from the BENCH `instret` by exactly 4 (the CSR read instructions).
- Load-use at distance 1: the instruction right after a load uses the load `rd`.
- Load-use at distance 2: the instruction 2 after a load uses `rd`, and the instruction in between neither uses nor overwrites `rd`.
- Load-use stalls are computed with a scoreboard, so two adjacent hazards are not counted twice.
- The redirect count comes from the `BENCH branch` line (current BTB).

## 3. Assumptions

| Item | Assumption |
| --- | --- |
| Branch resolved in EX | Each redirect costs 2 bubbles instead of 1, so 1 extra cycle per redirect |
| Branch resolved in ID | Each redirect still costs 1 bubble as today |
| Load forwarding (FWD) | Load data is forwarded from MEM/WB to EX. Load-use at distance 1 costs 1 bubble |
| No load forwarding | The load result is used after WB. Distance 1 costs 2 bubbles, distance 2 costs 1 bubble |
| ALU | Full forwarding, no stall |
| MUL, DIV | Same as the 3-stage core: MUL adds 1 cycle, DIV adds 33 cycles |
| BTB, IMEM access | Same as the 3-stage core |

These assumptions had to be agreed with the core designer before the numbers were used for gate C0.

## 4. Counts

| Benchmark | Instructions (BENCH / counted) | Loads | Load-use distance 1 | Load-use distance 2 | MUL | MUL used immediately | Redirects |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CoreMark rv32i | 2,154,015 / 2,154,011 | 165,009 | 65,235 (3.03%) | 27,413 | 0 | 0 | 222,489 |
| CoreMark rv32im | 854,541 / 854,537 | 164,097 | 65,235 (7.63%) | 27,419 | 28,188 | 28,188 | 48,268 |
| Dhrystone rv32i | 282,521 / 282,517 | 62,000 | 13,000 (4.60%) | 2,000 | 0 | 0 | 24,004 |
| Dhrystone rv32im | 267,521 / 267,517 | 62,000 | 13,000 (4.86%) | 2,000 | 500 | 0 | 21,503 |

CoreMark with 3 iterations, `-O2`, `tb_core` without inserted stalls.

## 5. CPI of the 5-stage core

The numbers in brackets are the minimum frequency (MHz) at which the 5-stage core beats V1, compared with V1 at 100 MHz (sign-off) and at its F_max of 110.8 MHz. Formula: f_min = f_V1 × cycles_5stage / cycles_V1.

| Benchmark | CPI V1 | Branch in ID, FWD | Branch in ID, no FWD | Branch in EX, FWD | Branch in EX, no FWD |
| --- | --- | --- | --- | --- | --- |
| CoreMark rv32i | 1.103 | 1.134 (103 / 114) | 1.175 (107 / 118) | 1.237 (112 / 124) | 1.278 (116 / 128) |
| CoreMark rv32im | 1.089 | 1.166 (107 / 119) | 1.271 (117 / 129) | 1.222 (112 / 124) | 1.327 (122 / 135) |
| Dhrystone rv32i | 1.085 | 1.131 (104 / 115) | 1.184 (109 / 121) | 1.216 (112 / 124) | 1.269 (117 / 130) |
| Dhrystone rv32im | 1.144 | 1.193 (104 / 116) | 1.249 (109 / 121) | 1.273 (111 / 123) | 1.329 (116 / 129) |

### 5.1 With a 3-cycle multiplier (V2 architecture table, 28 Nov)

The table above assumes MUL adds 1 cycle as in the 3-stage core. The V2 architecture table lists a 3-cycle multiplier, which adds 2 cycles per MUL. Adding 1 cycle for each MUL of section 4 (calculated, not measured):

| Benchmark | CPI V1 | Branch in ID, FWD | Branch in ID, no FWD | Branch in EX, FWD | Branch in EX, no FWD |
| --- | --- | --- | --- | --- | --- |
| CoreMark rv32im | 1.089 | 1.199 (110 / 122) | 1.304 (120 / 133) | 1.255 (115 / 128) | 1.360 (125 / 138) |
| Dhrystone rv32im | 1.144 | 1.195 (104 / 116) | 1.251 (109 / 121) | 1.275 (111 / 123) | 1.331 (116 / 129) |

The rv32i versions have no MUL and do not change. With the proposed option (branch in EX, with FWD), CoreMark rv32im goes from 1.222 to 1.255. The conclusion for gate C0 still holds.

## 6. Conclusions

- The CPI of the 5-stage core is between 1.13 and 1.33.
- The worst case (branch in EX, no FWD) needs more than 122 MHz to beat V1 at sign-off, and more than 135 MHz to beat V1 at F_max. The V2 target was 150 MHz, so the CPI part passed gate C0.
- Proposed: branch in EX, with FWD. Comparing branches in ID lengthens the critical path, which works against the goal of a higher frequency. This option needs more than about 112 MHz (124 MHz against F_max).
- If MUL is pipelined through EX and MEM, 1 cycle per MUL is saved, but an instruction that uses the MUL result immediately costs 1 bubble. In CoreMark rv32im all 28,188 MULs are used immediately, so the two effects cancel out.
- The comparison columns use V1 exactly as laid out (100 MHz sign-off and F_max 110.8 MHz). If the old core reaches a higher frequency with tighter synthesis, for example about 150 MHz, then with the CPI ratio 1.222 / 1.089 V2 needs about 168 MHz to beat it (calculated).
- The main V2 risk is the post-layout frequency, not the CPI. The `.lib` file of the SRAM macro only has the typical corner.

## 7. Limitations

- Sections 5 and 6 are estimates from traces. Numbers measured on the real 5-stage RTL are in section 8.
- The SB and SH stalls on `soc_top` are not included (3,647 cycles in CoreMark). These stalls exist in both V1 and V2, so they barely change the ratio.
- The redirect count assumes the BTB is unchanged. If the BTB changes, the script must be run again.

## 8. Numbers measured on the 5-stage RTL (version 15d538c, 02 Dec)

Measured with `make bench-soc CORE5=1` on `soc_top`, flag `-O2`, CoreMark with 3 iterations. The 5-stage core is at commit `15d538c`, configuration **BTB 16 entries, RAS 4 entries, `MEM_OVERLAP=0`**. The old core is measured the same way on `soc_top`.

| CoreMark rv32im on `soc_top` | Old core (3-stage) | 5-stage core (15d538c) |
| --- | --- | --- |
| Cycles | 934,641 | 1,100,950 |
| CPI | 1.094 | 1.288 |
| CoreMark/MHz | 3.210 | 2.725 |

- The cycle ratio of the 5-stage core to the old core is 1.178.
- The 5-stage core needs more than about 118 MHz to beat V1 at 100 MHz, and more than about 131 MHz to beat V1 at its F_max of 110.8 MHz. If the old core reaches 150 MHz, it needs about 177 MHz.
- The measured ratio is higher than the estimate of section 5. The estimate gave 1.122 (branch in EX, with FWD) or 1.152 (with the 3-cycle multiplier, section 5.1).
- These numbers only hold for the configuration above. Changing the BTB size, the RAS or `MEM_OVERLAP` requires a new measurement.
- The Dhrystone numbers of the same version are in `docs/evaluation/benchmark_flags.md` section 3.
