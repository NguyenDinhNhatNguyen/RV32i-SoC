# D9 testing and comparison with S8

D9 has two cores and 9 SRAM macros. The submitted version is still the single-core s63eco3. The final D9 layout passes the sign-off checks at 140 MHz ([reports](../appendix/signoff_d9_140/README.md)).
On `dual_work` at the same frequency, the D9 RTL simulation takes 184,225 cycles against 335,680 cycles for S8. The 1.82× ratio applies to this workload only.

## 1. Configurations

| Configuration | Parameter | SRAM macros |
| --- | --- | --- |
| S8 | `CORE1=0` | 8 |
| D9 | `CORE1=1` | 9, including a separate 4 KB IMEM1 |

The evidence below comes from the `D9_1ef79b1_89a067c6` package of 17 Dec 2026, based on commit `1ef79b1`. The package adds tests and a benchmark and keeps the RTL of that commit unchanged. The logs record the runs of that package.

## 2. RTL results

- The [D9 summary](../appendix/d9/summary.txt) records 20/20 test groups passing. The `arch-core-dut` step runs on the DUT only and is not compared against Spike.
- The [fw-soc list](../appendix/d9/fw-soc.tests.txt) has 180 passing runs. The four new tests run with both M0W0 and M1W1, adding 8 runs to the previous set of 172.
- The bus checker detects all 3 injected faults. The corresponding tests pass once the fault is removed.

## 3. How to rerun

Use separate clean working directories for S8 and D9 so that build files from one configuration are not reused in the other. The project simulation tools and RISC-V compiler are required.

```bash
# S8
make bench-dual CORE1=0

# D9
make fw-soc CORE1=1
make neg-dual CORE1=1
make bench-dual CORE1=1
# Run the whole test suite when needed
make regress CORE1=1
```

## 4. Bus transaction checks

With the three-stage core and `CORE1=1`, the Makefile also loads [dual_check.v](../tb/soc/dual_check.v) together with the `tb_soc` testbench. The checker watches bus grants, pending transactions, the second core reset signal and the response order.

| Test | Content |
| --- | --- |
| `dual_mem` | Memory region boundaries, out-of-range addresses and BOOT_LOCK |
| `dual_pingpong` | Ordering of two-way mailbox exchanges |
| `dual_quiesce` | Stopping and restarting the second core during writes |
| `dual_wfi` | Waking a core with an interrupt |

`make neg-dual CORE1=1` checks three cases: a core held in reset, a stuck mailbox bit and a lost bus transaction owner.

## 5. Layout results

Final layout, 23 Dec, 140 MHz, Tempus with SI: setup +0.052 ns, hold +0.001 ns. Pegasus DRC 0, antenna 0, LVS MATCH. GLS with SDF 96/96 at both corners. LEC 6600 equivalent, 0 abort. OCV and EM are not checked. Reports: [signoff_d9_140](../appendix/signoff_d9_140/README.md).

Earlier run of 18 Dec, before ECO:

Run `d9_1ef79b1_89a067c6_g6.3_s7.142857_1218_205408` targets 140 MHz in STA. Setup +0.447 ns, hold −0.201 ns. Pegasus reports 69 DRC violations, 37 antenna violations and LVS MATCH. Standard cell density outside the macros is 80.3%. This run was replaced by the final layout above.

GLS at 100 MHz records 96/96 tests functionally correct at each of the MAX and MIN corners. The flow still marks the GLS step as FAIL because STA does not meet the target frequency.

## 6. Comparison on the same workload

[dual_work.c](../fw/bench/dual_work.c) runs three 20 × 20 matrix multiplications and computes a hash over 1,024 elements. The expected check value is `0x0deb6556`.

| Run | Cycles from reset release to the tohost write |
| --- | ---: |
| [S8, one core](../appendix/d9/dual_work_one.log) | 335,680 |
| [D9, two cores](../appendix/d9/dual_work_two.log) | 184,225 |

The D9 time includes boot and coordination of the two cores. GLS with SDF on the final layout at 140 MHz gives the same cycle counts, 335,680 and 184,225. Energy is 7.419 uJ on one core and 6.119 uJ on two cores (-17.5%), power 3.094 and 4.650 mW ([power](../appendix/signoff_d9_140/power/summary.md)).
