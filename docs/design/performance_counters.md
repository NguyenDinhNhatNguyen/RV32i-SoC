# Performance counters of the 5-stage core

Verifies `ENABLE_HPM` of `rv32_core5` (specification in `docs/spec/core5.md` section 7), then uses the counters to see where the 5-stage core loses cycles in Dhrystone and CoreMark. Run date: 03 Dec 2026, repo at commit `d420d62`.

## 1. Software changes

- `fw/bench/common/bench.c`, `bench.h`: added a `BENCH_HPM` branch.
  - `bench_start` and `bench_stop` also read `mhpmcounter3` to `mhpmcounter6`.
  - `bench_report` prints an extra line `BENCH <name> hpm: mem ..., redirect ..., md_hazard ..., wfi ...`.
  - The HPM reads sit outside the `mcycle`, `minstret` read pair, so the cycle and instruction counts of the measured region do not change. The HPM window is a few instructions wider.
  - Without `-DBENCH_HPM` the code is identical to the old version.
- `BENCH_HPM` is built only for the 5-stage core with `ENABLE_HPM=1`. The 3-stage core and the default 5-stage core trap when reading HPM.
- The RTL is unchanged.

## 2. Functional check

Inside the container (`scripts/eda.sh run "..."`), each command runs on its own:

```sh
make fw-core T=c5_hpm CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
make fw-core T=c5_hpm CORE5=1
make fw-core isa-core CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
make lint-core CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
```

| Check | Result |
| --- | --- |
| `c5_hpm`, HPM on (4 M/W configurations × 4 stall modes) | 16/16 PASS, runs the full HPM branch (instret about 360) |
| `c5_hpm`, HPM off (default) | 16/16 PASS, runs the illegal branch (instret 99) |
| Full `fw-core`, HPM on | 192/192 PASS |
| Full `isa-core`, HPM on | 944/944 PASS |
| `lint-core`, HPM on | PASS |

- `mhpmcounter4` (redirect) equals the redirect count from `bench_soc_mon` in all 4 benchmarks. For example CoreMark rv32im: 31,619 and 31,619.
- `mhpmcounter6` (WFI) is 0 in the measured region, as expected because the bench does not sleep.

## 3. Where the 5-stage core loses cycles

How to run:

```sh
rm -rf tb/core/out/bench_soc
make bench-soc T='dhrystone coremark' CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1 \
     BENCH_OPT='-O2 -DBENCH_HPM'
```

Default 5-stage core configuration: BTB 16, RAS 4, `LOAD_FWD=1`, `MEM_OVERLAP=0`. Flags `-O2`, original `strcpy`, CoreMark 3 iterations, Dhrystone 500 runs, measured on `soc_top`. All 4 benchmarks PASS.

| Bench | Cycles | instret | HPM3 memory | HPM5 MUL/DIV, hazard | HPM4 redirect | 3 × redirect |
| --- | --- | --- | --- | --- | --- | --- |
| Dhrystone rv32i | 400,043 | 282,521 | 44,502 | 13,006 | 20,008 | 60,024 |
| Dhrystone rv32im | 392,549 | 267,521 | 44,002 | 30,006 | 17,010 | 51,030 |
| CoreMark rv32i | 2,778,923 | 2,154,016 | 59,219 | 65,241 | 166,819 | 500,457 |
| CoreMark rv32im | 1,100,951 | 854,542 | 58,133 | 93,429 | 31,619 | 94,857 |

- In all 4 benchmarks: **cycles = instret + HPM3 + HPM5 + 3 × HPM4**, off by exactly 10 cycles (because the HPM window is wider than the measured region). The three counters explain all the extra cycles.
- Each redirect costs exactly 3 cycles. The 3-stage core costs only 1.
- HPM5 of CoreMark rv32im minus rv32i gives 28,188, exactly the number of MUL instructions. So MUL costs 1 cycle as on the 3-stage core, and the remaining 65,241 is operand waiting (mostly load-use, estimated earlier as 65,235).

Share of the extra cycles (beyond 1 cycle per instruction):

| Bench | Extra cycles | Redirect | MUL/DIV, hazard | Memory |
| --- | --- | --- | --- | --- |
| Dhrystone rv32i | 117,522 | 51 % | 11 % | 38 % |
| CoreMark rv32im | 246,409 | 38 % | 38 % | 24 % |

### 3.1 Compared with the 3-stage core

The 3-stage core (BTB 8) on `soc_top` can be split the same way: cycles = instret + redirect + MUL + SB/SH stall, with no load-use.

| CoreMark rv32im | 3-stage core | 5-stage core | Added |
| --- | --- | --- | --- |
| Redirect | 48,268 × 1 = 48,268 | 31,619 × 3 = 94,857 | +46,589 |
| Operand wait (load-use) | 0 | 65,241 | +65,241 |
| MUL | 28,188 | 28,188 | 0 |
| Memory | 3,647 (SB/SH) | 58,133 | +54,486 |
| Total cycles | 934,641 | 1,100,951 | +166,310 |

For Dhrystone rv32i, the 5-stage core adds 77,021 cycles: redirect +36,020, load-use +13,006, memory +28,002.

## 4. Trying `MEM_OVERLAP=1`

HPM3 is much larger than the SB/SH stall of `soc_top`. With `MEM_OVERLAP=0`, MEM does not send a request while WB still holds a transaction, so two back-to-back load/store instructions cost 1 extra cycle. Rerun with `CORE5_DEFS='RV5_ENABLE_HPM_DEFAULT=1 RV5_MEM_OVERLAP_DEFAULT=1'`, all 4 benchmarks PASS:

| Bench | HPM3, overlap 0 | HPM3, overlap 1 | Cycles, overlap 0 | Cycles, overlap 1 | Performance |
| --- | --- | --- | --- | --- | --- |
| Dhrystone rv32i | 44,502 | 16,500 | 400,043 | 372,043 | 0.711 to 0.765 DMIPS/MHz (+7.6 %) |
| Dhrystone rv32im | 44,002 | 16,500 | 392,549 | 365,049 | 0.725 to 0.780 DMIPS/MHz (+7.6 %) |
| CoreMark rv32i | 59,219 | 3,647 | 2,778,923 | 2,723,353 | 1.080 to 1.102 CoreMark/MHz (+2.0 %) |
| CoreMark rv32im | 58,133 | 3,647 | 1,100,951 | 1,046,467 | 2.725 to 2.867 CoreMark/MHz (+5.2 %) |

- With overlap, HPM3 is left with exactly the SB/SH stall of `soc_top` (16,500 and 3,647). The extra waiting disappears.
- The cycle ratio against the 3-stage core drops: CoreMark rv32im from 1.178 to 1.120, Dhrystone rv32i from 1.239 to 1.152.
- According to `docs/implementation/timing_results.md` section 8, the 3-stage core synthesizes to about 4.80 ns. The 5-stage core needs 4.29 ns (CoreMark) or 4.17 ns (Dhrystone) or lower to win (calculated). The 5-stage core currently stops at about 4.5 ns because of the multiplier, so it is still about 5 % (CoreMark) and 8 % (Dhrystone) slower, compared with 9 % and 14 % without overlap.
- `MEM_OVERLAP=1` has so far been synthesized only at 5.5 ns (WNS +0.1 ps). The critical path at 4.5 ns is the multiplier, but there is no number yet to be sure overlap does not lengthen the path from `d_rsp_valid` to `d_req_valid`.

## 5. Area

Yosys + Nangate45, `rv32_core5`, `ENABLE_M=1`, BTB 16:

| | `ENABLE_HPM=0` | `ENABLE_HPM=1` | Added |
| --- | --- | --- | --- |
| Area | 45,496 µm² | 48,699 µm² | +3,203 µm² (+7.0 %) |
| Flops | 3,606 | 3,872 | +266 |

- The 4 counters of 64 bits are 256 flops, the rest is `mcountinhibit`.
- The Nangate45 numbers are for trend only. GPDK45 numbers must come from Genus at the university.

## 6. Conclusion and recommendations

- `ENABLE_HPM=1` works correctly: the dedicated test, the full regression and lint all PASS. HPM4 matches the testbench monitor.
- The three counters explain all the extra cycles of the 5-stage core. Compared with the 3-stage core, the 5-stage core loses more in three roughly equal places: redirect (3 cycles instead of 1), load-use and memory.
- **Keep `ENABLE_HPM=0` at sign-off.** HPM adds about 7 % core area. Use HPM in simulation for measurement. To keep it on the chip, the counters could be reduced to 32 bits (not done).
- **For the core design:**
  - `MEM_OVERLAP=1` recovers 2 to 7.6 % performance without extra area. It needs synthesis at 4.5 ns to check timing.
  - Load-use (65,241 cycles in CoreMark) and the 3-cycle redirect penalty are the two remaining parts. Both depend on the pipeline structure and are hard to remove.

## 7. Limits

- The `BENCH_HPM` build makes `.text` longer by 152 B (Dhrystone) and 168 B (CoreMark). Dhrystone rv32im therefore has 17,010 redirects instead of 16,013 (branch addresses change, the BTB hits different indexes), so 0.725 DMIPS/MHz here is lower than 0.731 in `docs/design/branch_prediction.md`. The other three benchmarks differ by no more than 3 cycles. Compare `MEM_OVERLAP` only within the same `BENCH_HPM` build.
- Timing of HPM and of `MEM_OVERLAP=1` at 4.5 ns is not measured.
- The Conformal comparison of `rv32_csr` with `ENABLE_HPM=0` (`core5.md` section 7) has not been run. Yosys already proved equivalence.
