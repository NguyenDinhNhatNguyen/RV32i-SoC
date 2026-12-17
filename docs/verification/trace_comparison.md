# Retired-instruction trace comparison between the 3-stage and 5-stage cores

Checks that the 5-stage core (`rtl/core5`) behaves like the 3-stage core (`rtl/core`) as required by step S1: for the same program, both cores must retire the same instructions, in the same order, with the same results. Run date: 04 Dec 2026, repo at commit `82f34de` plus the changes below.

For the GLS and power parts of V2, see section 5.

## 1. How to run

```sh
make trace-core                     # every program, about 10 minutes
make trace-core T=smoke             # one program
make trace-core TRACE_BENCH=0       # skip Dhrystone and CoreMark (the slow part)
make trace-core CORE5_DEFS=RV5_LOAD_FWD_DEFAULT=0   # 5-stage core knob, same as CORE5=1
make trace-core TRACE_KEEP=1        # keep the log of PASS runs (the CoreMark trace is about 100 MB)
```

- Both cores are always rebuilt in `tb/core/out/trace/`, independent of the `CORE5` variable.
- Every program of `fw-core`, `isa-core` and `bench-core` runs once on the 3-stage core (`nominal` mode) and in the 4 bus modes of `fw-core` on the 5-stage core (`nominal`, `stall1`, `stall2`, `stall3`). The trace must not depend on bus stalls.
- Benchmarks run once per core.
- Results are in `tb/core/out/trace/trace-core.summary`, one `PASS` or `[FAIL]` line per comparison.

| File | Role |
| --- | --- |
| `scripts/trace_run.sh` | Runs `tb_core +trace` on both cores for one program and calls `trace_cmp.py` for each mode |
| `scripts/trace_cmp.py` | Compares two trace logs and prints one `PASS` or `FAIL` line |
| `Makefile` | Target `trace-core`, builds `tb_core3_<cfg>.vvp` and `tb_core5_<cfg>.vvp` |

## 2. How the comparison works

`tb_core +trace` prints every retired instruction (`pc`, instruction encoding, `rd`, written value) and every trap (cause, `mepc`, `mtval`).

`trace_cmp.py` rebuilds the architectural state of each run: the 32 registers come from the trace, and the written memory bytes come from the store instructions. When both cores run the same instruction and produce different results, this is allowed only if the inputs differ:

- Different source registers.
- Different bytes read from memory.
- Time-dependent CSRs: `mcycle`, `cycle`, `time`, HPM counters, `mip`.
- `TB_IRQ` and `TB_SLEEP` of the testbench control block (`0x2FFF_0000`, `0x2FFF_0004`).
- A CSR that was written in the interval where the two runs have diverged.

Outside these cases, a different result is an error (`result differs ... same inputs`).

The two runs may diverge where the program depends on timing: a branch or `JALR` on different registers, or an interrupt arriving at a different instruction. The script then looks for the first point where the two runs again execute 32 identical instructions (resync) and continues comparing. The instructions between the divergence and the resync are not compared. Diverging anywhere else is an error (`runs part`).

## 3. Results

`make trace-core`: **1140 PASS (1074 traces fully compared), 0 FAIL**.

| Group | Comparisons | Fully compared | Instructions compared |
| --- | --- | --- | --- |
| `isa-core` (riscv-tests) | 944 | 944 | 100 % |
| `fw-core` | 192 | 130 | 44.9 % |
| `bench-core` | 4 | 0 | 99.2 % |

Benchmarks (instructions compared out of the total instructions of the 3-stage core):

| Program | Instructions compared |
| --- | --- |
| `dhrystone_rv32i` | 295,077 / 303,237 |
| `dhrystone_rv32im` | 281,199 / 283,319 |
| `coremark_rv32i` | 2,174,629 / 2,187,219 |
| `coremark_rv32im` | 870,950 / 877,023 |

`fw-core` tests that are not fully compared:

| Test | Instructions compared | Reason |
| --- | --- | --- |
| `c5_prec` | 46–96 % | Wait loop reading the cycle counter |
| `c5_ras` | 24–46 % | Time-based wait loop |
| `irq` | 16–51 % | Interrupt wait loop, interrupt arrives at a different instruction |
| `muldiv` | 86–96 % (6 runs) | Measures the cycle count of the divide instruction |
| `wfi` | 55–87 % | Interrupt wait loop and `WFI` |

The parts not compared are wait loops whose iteration count depends on core speed. The two cores always meet again after the wait loop, and the rest of the test is still compared. The benchmarks lose 0.8 % in the section that reads `mcycle` to compute time.

## 4. Does the comparison script catch faults

### 4.1 Hand-edited logs

Take the PASS log of `irq`, edit one place at a time, and compare again:

| Edit | Result |
| --- | --- |
| Change the written value of one instruction | `FAIL: result differs ... same inputs` |
| Delete one line | `FAIL: runs part` |
| Change the `rd` of one instruction | `FAIL: rd differs` |

### 4.2 Fault injected into the 5-stage core

A copy of `rv32_core5.v` (the real RTL is not edited) reverses the forwarding priority of `rs2`: it takes the result in the WB stage before the MEM stage. When the two preceding instructions write the same register, the later instruction receives the old value. 62 programs were run (`fw-core` and riscv-tests RV32I, RV32M, Dhrystone):

| | Number of programs |
| --- | --- |
| Self-checking test reports `FAIL` | 41 |
| `trace_cmp.py` reports `FAIL` | 40 (12 `result differs`, 26 `runs part`, 2 `one run ends`) |
| Neither sees it | 21 (programs without this instruction pair) |

- `trace_cmp.py` points to the exact first wrong instruction. For example `c5_fwd` diverges at instruction 28, while the self-checking test only reports test 5.
- The only test the trace does not see is `irq`: the wrong result lands on a time CSR read instruction so it is treated as valid, and the two runs do not meet again afterwards. `trace_run.sh` still reports `[FAIL]` because the 5-stage core does not print `PASS`.

## 5. Limits

- The trace is compared at the retired-instruction level on `tb_core`, not on `soc_top`. The 5-stage core on the SoC has run `fw-soc` with `CORE5=1` (see `docs/design/performance_counters.md`, `docs/verification/dual_core_tests.md`).
- Time-based waiting sections cannot be compared, see section 3.
- The script does not know peripheral values, only the `tb_core` control region.
- GLS of V2: the single-core V2 netlist passed 79/79 on 09 Dec (`docs/implementation/timing_results.md` section 10.6). Per-testcase power has not been run.
