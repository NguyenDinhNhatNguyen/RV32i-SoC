# Branch prediction experiment for rv32_core

Merged into main, default `ENABLE_BTB=1`. The 8-entry BTB was selected on 07 Nov.
The decision is recorded in `docs/design/core_decisions.md` (D-041).

## 1. Summary

- The current core predicts not-taken. Every taken control transfer (taken branch, JAL, JALR) costs 1 cycle. In Dhrystone and CoreMark this accounts for most of the bubbles.
- Two options were tried through the `ENABLE_BTB` parameter of `rv32_core`:
  - (a) `ENABLE_BTB=2`: static prediction, backward branches and JAL are treated as taken.
  - (b) `ENABLE_BTB=1`: 8 or 16 entry BTB, 2-bit counters, looked up in IF.
- Both options raise performance by 7 to 11 %. The 8-entry BTB adds about 4,400 µm² (Nangate45, +15 % of the core with RV32M). The static option costs almost no area but connects the IMEM output combinationally to the IMEM address.
- **Decided (07 Nov):** enable the 8-entry BTB (`ENABLE_BTB=1`) for the submitted design, decided before the Genus runs. The static option is not used. Reasons in section 5.
- `ENABLE_BTB=0` is logically identical to the previous RTL: Yosys proves equivalence (section 4.1).

## 2. Design

3-stage pipeline. An instruction fetched in cycle t appears at the IMEM output (entering EX) in cycle t+1. EX decides the branch in that same cycle, so a misprediction still costs only 1 cycle as before. A correct prediction means the instruction at the target has already been fetched, so no cycle is lost.

EX always computes the real direction and target, then compares them with the prediction:

| Prediction | Actual | What EX does |
| --- | --- | --- |
| Not taken | Not taken | Nothing |
| Not taken | Taken | Redirect to the target (as the old core) |
| Taken | Taken | Nothing, the instruction at the target is already in IF |
| Taken | Not taken | Redirect to PC+4 |

Only branches and JAL are predicted. Their target is fixed by the PC, so EX only compares the direction, without comparing 30 target bits. JALR is not predicted (its target comes from a register).

### (a) Static, `ENABLE_BTB=2`

- The instruction is only known in EX. To lose no cycle, the target (`ex_pc_q + imm`) must go **combinationally** from EX to `if_addr_o` within that cycle.
- If it went through a flop like every other redirect, the result would be identical to the old core, because EX already decides the branch in the same cycle. So static prediction in this pipeline only helps when a combinational path exists.
- New path: IMEM output → decode → adder → mux → IMEM address. This breaks the rule "`if_addr_o` comes straight from a flop" (section 4.3 of `docs/spec/core.md`).

### (b) BTB, `ENABLE_BTB=1`

- Module `rtl/core/rv32_btb.v`. Direct mapped, `BTB_ENTRIES` entries (8 or 16), index `pc[IDX+1:2]`.
- Each entry: valid, full tag `pc[31:IDX+2]`, target `[31:2]`, 2-bit saturating counter.
- Looked up in IF with `if_pc_q` (a flop). On a hit with counter bit 1 set, the next PC is the target, otherwise PC+4. `if_addr_o` still comes straight from a flop.
- Updated in EX when a branch or JAL leaves EX. On a hit, the counter moves toward the outcome. On a miss with a taken branch, an entry is allocated (JAL counter 3, branch counter 2).
- The tag is full, so a hit means exactly that instruction. FENCE.I clears all valid bits, so modified code (bootloader) is never predicted from a stale copy.
- Every flop has an asynchronous reset to 0, like the regfile.

### Parameters

| `rv32_core` parameter | Default | Meaning |
| --- | --- | --- |
| `ENABLE_BTB` | 1 | 0 no prediction, 1 BTB, 2 static |
| `BTB_ENTRIES` | 8 | Number of BTB entries, a power of 2 |

The defaults come from the macros `RV_ENABLE_BTB_DEFAULT`, `RV_BTB_ENTRIES_DEFAULT` in `rtl/core/rv32_defs.vh`. So it can be enabled for `soc_top` with `-D` without editing `soc_top`.

## 3. Performance

Measured with `make bench-core` and `make bench-soc` (measurement method in `docs/evaluation/benchmarks.md`). "Correct prediction" is the fraction of branch, JAL, JALR instructions that leave EX without a redirect, counted in the measured region. The old "predict not-taken" core has a low value.

### tb_core (memory without wait states)

| Benchmark | Metric | Base | (b) BTB 8 | (b) BTB 16 | (a) Static |
| --- | --- | ---: | ---: | ---: | ---: |
| Dhrystone rv32i | CPI | 1.163 | 1.084 | 1.081 | 1.048 |
| | DMIPS/MHz | 0.839 | 0.900 | 0.903 | 0.931 |
| | Correct prediction | 28.0 % | 62.9 % | 64.4 % | 78.8 % |
| Dhrystone rv32im | CPI | 1.226 | 1.141 | 1.130 | 1.105 |
| | DMIPS/MHz | 0.839 | 0.902 | 0.911 | 0.931 |
| | Correct prediction | 24.2 % | 63.3 % | 68.3 % | 80.0 % |
| CoreMark rv32i | CPI | 1.203 | 1.094 | 1.086 | 1.083 |
| | CoreMark/MHz | 1.114 | 1.224 | 1.233 | 1.236 |
| | Correct prediction | 33.8 % | 69.3 % | 71.9 % | 72.8 % |
| CoreMark rv32im | CPI | 1.155 | 1.072 | 1.063 | 1.071 |
| | CoreMark/MHz | 2.764 | 2.978 | 3.003 | 2.979 |
| | Correct prediction | 39.8 % | 79.8 % | 84.1 % | 80.1 % |

### soc_top (SRAM macro, bus, APB)

| Benchmark | Metric | Base | (b) BTB 8 | (b) BTB 16 | (a) Static |
| --- | --- | ---: | ---: | ---: | ---: |
| Dhrystone rv32i | CPI | 1.220 | 1.141 | 1.137 | 1.105 |
| | DMIPS/MHz | 0.800 | 0.856 | 0.858 | 0.884 |
| Dhrystone rv32im | CPI | 1.286 | 1.201 | 1.190 | 1.165 |
| | DMIPS/MHz | 0.800 | 0.857 | 0.865 | 0.884 |
| CoreMark rv32i | CPI | 1.204 | 1.096 | 1.088 | 1.085 |
| | CoreMark/MHz | 1.112 | 1.223 | 1.232 | 1.235 |
| CoreMark rv32im | CPI | 1.158 | 1.076 | 1.067 | 1.075 |
| | CoreMark/MHz | 2.755 | 2.967 | 2.992 | 2.969 |
| Software matrix multiply rv32i (`accel_sw`) | CPI | 1.198 | 1.057 | 1.057 | 1.043 |

The correct-prediction fraction on `soc_top` equals that of tb_core, because prediction does not depend on wait states.

Gain over base (CoreMark/MHz and DMIPS/MHz on `soc_top`):

| | BTB 8 | BTB 16 | Static |
| --- | ---: | ---: | ---: |
| CoreMark rv32i | +10.0 % | +10.8 % | +11.1 % |
| CoreMark rv32im | +7.7 % | +8.6 % | +7.8 % |
| Dhrystone rv32i | +7.0 % | +7.3 % | +10.5 % |
| Dhrystone rv32im | +7.1 % | +8.1 % | +10.5 % |

Observations:

- Both options recover most of the bubbles caused by loop branches. The remainder is mostly JALR (the `ret` instruction), which neither option predicts. For example Dhrystone rv32i with BTB 8: 24,503 redirects, of which 8,001 are JALR.
- Static wins on Dhrystone because Dhrystone calls many functions. Every JAL is predicted correctly, while the 8-entry BTB suffers from the calls evicting each other.
- BTB wins on CoreMark rv32im. Forward branches that are often taken (for example an `if` inside a loop) are learned by the BTB, while static prediction is always wrong.
- Going from 8 to 16 entries adds only about 1 %.
- The accelerator speedup drops slightly (poll 25.1 → 24.3 times at rv32i), because the software version gets faster.

## 4. Area and timing

`make sta-core-nangate` (Yosys + OpenSTA, Nangate45, in-house flow, for trend only). Area is at abc target `-D 2000`. The minimum flop-to-flop period is the min to max range when sweeping `-D` = 1500, 2000, 2500, 3000 ps, because abc varies by about ±0.3 ns.

| Configuration | Area (µm²) | Added | Flop to flop (ns) | `if_rdata_i` → `if_addr_o` (ns) | flop → `if_addr_o` (ns) |
| --- | ---: | ---: | --- | ---: | ---: |
| ENABLE_M=0, base | 16,981 | | 2.46 to 2.94 | not available | 0.12 |
| ENABLE_M=0, BTB 8 | 21,557 | +4,576 (+27 %) | 2.66 to 3.32 | not available | 0.14 |
| ENABLE_M=0, static | 17,530 | +549 (+3 %) | 3.07 to 3.67 | 1.89 | 2.51 |
| ENABLE_M=1, base | 28,339 | | 3.24 to 3.68 | not available | 0.12 |
| ENABLE_M=1, BTB 8 | 32,652 | +4,313 (+15 %) | 3.28 to 3.67 | not available | 0.14 |
| ENABLE_M=1, BTB 16 | 37,189 | +8,850 (+31 %) | 3.13 to 3.49 | not available | 0.14 |
| ENABLE_M=1, static | 27,985 | about 0 | 3.27 to 3.73 | 1.89 | 2.51 |

Re-measured on 27 Oct in one environment (WSL, Yosys 0.33 git sha1 2584903a060, OpenSTA 2.3.1, `make sta-core-nangate`, `-D 2000`), giving exactly the `-D 2000` numbers used in the table above:

| Configuration | ENABLE_M=0 | ENABLE_M=1 |
| --- | --- | --- |
| Base (`ENABLE_BTB=0`) | 2.852 ns, 16,981 µm² | 3.235 ns, 28,339 µm² |
| BTB 8 | 2.852 ns, 21,557 µm² | 3.276 ns, 32,652 µm² |
| BTB 16 | | 3.129 ns, 37,189 µm² |
| Static | 3.067 ns, 17,530 µm² | 3.274 ns, 27,985 µm² |
| Main after D-038 (no BTB parameter) | 2.856 ns, 16,929 µm² | 3.113 ns, 27,876 µm² |

The base on this branch is logically equivalent to main (section 4.1) but the source is structured differently, so abc gives ENABLE_M=1 a result 3.9% slower and the area differs by less than 2%, which is within noise. The comparison table of the options uses the base from the same branch.

- The 8-entry BTB has about 480 flops (8 × (1 + 27 + 30 + 2)). Most of the added area is the tag and target flops.
- BTB: the flop-to-flop path at ENABLE_M=1 is unchanged (same range of variation). At ENABLE_M=0 it is 0 to 0.4 ns slower depending on `-D`, about the size of the abc variation. The netlist does not keep net names, so the critical path could not be read. The BTB lookup path (`if_pc_q` → 27-bit tag compare → next-PC mux) is in theory shorter than the old path (hold instruction, forward, branch compare, `ex_go`).
- Static option: the flop-to-flop path is 0.2 to 0.7 ns slower at ENABLE_M=0. More important is the new IMEM-to-IMEM path. On `soc_top` this path is: SRAM clock → Q, plus 1.9 ns inside the core, plus the `imem_port` mux, then the SRAM address setup. At 50 MHz (20 ns) it still fits, but it ties the SRAM macro timing to the core logic. Floorplan and SDC must account for this path.
- At 50 MHz every configuration has a large margin. Timing is not a reason to choose or reject an option.

### 4.1 `ENABLE_BTB=0` is identical to the old RTL

Yosys `equiv_make`, `equiv_simple -seq 2`, `equiv_induct -seq 2` compare the new `rv32_core` (`ENABLE_BTB=0`) with the version on `main`: 4,512 points (ENABLE_M=0) and 5,247 points (ENABLE_M=1) are all proven. Against `ENABLE_BTB=2`, 32 points cannot be proven, so the check is effective.

## 5. Recommendation

**Enable the 8-entry BTB (`ENABLE_BTB=1`, `BTB_ENTRIES=8`) for the submitted design. Decided on 07 Nov, before the Genus runs.**

- Branch prediction is an optional extra feature that was selected (`docs/spec/requirements.md`, core extensions), in the same group as CPI optimization. The 8-entry BTB raises CoreMark/MHz and DMIPS/MHz by 7 to 10 % on `soc_top`.
- The first Genus run of `soc_top` (29 Oct, `docs/implementation/timing_results.md`) already used the 8-entry BTB and met 20 ns. Fixing the BTB before the later STA runs keeps this configuration and costs no extra flow iteration.
- The 8-entry BTB adds about 4,400 µm² (+15 % of the core with RV32M, in-house flow), about 480 flops. Compared with the whole SoC (SRAM macros, accelerator) this is small. Timing at 50 MHz has a large margin, and `if_addr_o` still comes from a flop, so the core design rule is unchanged.
- The BTB is fully verified: `tb_rv32_btb` against a model, and all tests PASS with `ENABLE_BTB=1` (section 7). `ENABLE_BTB=0` is still identical to the old RTL (section 4.1), so if it must be disabled later, changing one define is enough.
- The 16-entry BTB costs twice the area of the 8-entry BTB for about 1 % extra gain. Not worth it.
- The static option is cheap in area and fastest on Dhrystone. But it connects the IMEM output combinationally to the IMEM address, which breaks the core design rule and complicates floorplan and SDC. Not used.
- For more performance later, the cheapest step is a 2 to 4 entry return address stack (RAS) for `ret`. JALR accounts for about 1/3 of the remaining mispredictions in Dhrystone.

## 6. How to run

```sh
make bench-core                    # 8-entry BTB (default)
make bench-core BTB=0              # no prediction, as the RTL on main
make bench-soc BTB_N=16            # 16-entry BTB on soc_top
make fw-core BTB=2                 # static option
make sta-core-nangate              # area and timing of every configuration
```

- `BTB` and `BTB_N` change the `rv32_core` defaults through `-D` for every Icarus and Verilator build (`tb_core`, `tb_soc`, `tb_boot`, `lint-soc`).
- A `.vvp` file does not record the configuration. When `BTB`/`BTB_N` differ from the previous run (stored in `tb/core/out/btb.cfg`), the Makefile deletes every `.vvp` in `tb/core/out`, `tb/soc/out`, `tb/boot/out`. Do not run two configurations at the same time in one checkout.
- The log has extra lines `BENCH branch` (tb_core) and `BENCH soc region <k> branch` (`scripts/bench_soc_mon.v`): number of branches, taken, JAL, JALR, redirects and the correct-prediction fraction.
- The Cadence flow reads `rv32_defs.vh`, so it uses the 8-entry BTB automatically. If it must be disabled later, set `RV_ENABLE_BTB_DEFAULT` back to 0 in `rv32_defs.vh`, or add that define when reading the RTL in Genus. No change to `soc_top` is needed.

## 7. Verification

- `tb/unit/tb_rv32_btb.v`: compares `rv32_btb` against an entry model (allocation, saturating counter, replacing an entry with the same index, flush, reset in mid-cycle), for 8 and 16 entries. Three injected bugs (counter on allocation, allocating even when not taken, 4-bit tag compare) all FAIL.
- `tb_core` with `+strict_timing` checks the exact bubble count: 1 after every EX redirect, 0 on a correct prediction. The bench runs in this mode, so the cycle counts in the tables were checked.
- All tests in each mode (26 Oct 2026, 0 `%Warning`):

| Test | `BTB=0` | `BTB=1` | `BTB=2` |
| --- | --- | --- | --- |
| `lint-core`, `lint-bus`, `lint-soc` | PASS | PASS | PASS |
| `unit-core` | 11/11 | 11/11 | 11/11 |
| `unit-bus` | 8/8 | 8/8 | 8/8 |
| `isa-core` | 472/472 | 472/472 | 472/472 |
| `arch-core` (RISCOF, against Spike) | 55/55, 63/63 | 55/55, 63/63 | 55/55, 63/63 |
| `fw-core` | 112/112 | 112/112 | 112/112 |
| `fw-soc` | 127/127 | 127/127 | 127/127 |
| `fw-bus` | 124/124 | 124/124 | 124/124 |
| `sim-boot` | 7/7 | 7/7 | 7/7 |
| `bench-core`, `bench-soc` | PASS | PASS (8 and 16 entries) | PASS |

`sim-boot` with the BTB also checks that FENCE.I clears the BTB: the bootloader runs from ROM, writes IMEM, runs `fence.i`, then jumps.

## BTB size on the 3-stage and 5-stage cores

Compares performance and area of the 8 and 16 entry BTB on both the 3-stage core (`rv32_core`) and the 5-stage core (`rv32_core5`). Run date: 03 Dec 2026, repo at commit `4e454ee`. Earlier 3-stage results are in `docs/design/branch_prediction.md`.

### 1. How to run

Inside the container (`scripts/eda.sh run "..."`), each configuration runs on its own, not in parallel in the same checkout:

```sh
make bench-soc T='dhrystone coremark' CORE5=0 BTB_N=8
make bench-soc T='dhrystone coremark' CORE5=0 BTB_N=16
make bench-soc T='dhrystone coremark' CORE5=1
make bench-soc T='dhrystone coremark' CORE5=1 CORE5_DEFS=RV5_BTB_ENTRIES_DEFAULT=8
```

- The 5-stage core defaults to a 16-entry BTB, 4-entry RAS, `MEM_OVERLAP=0`.
- Flags `-O2`, original `strcpy`, CoreMark 3 iterations, Dhrystone 500 runs. Measured on `soc_top`.
- All 16 runs PASS. Dhrystone prints "final values OK", CoreMark has the right CRC.

### 2. Performance on `soc_top`

"Correct prediction" is the fraction of branch, JAL, JALR instructions that are not redirected, counted in the measured region.

| Core | Bench | BTB 8 | BTB 16 | Gain |
| --- | --- | --- | --- | --- |
| 3-stage | Dhrystone rv32i (DMIPS/MHz) | 0.881 | 0.888 | +0.8 % |
| 3-stage | Dhrystone rv32im (DMIPS/MHz) | 0.882 | 0.893 | +1.2 % |
| 3-stage | CoreMark rv32i (CoreMark/MHz) | 1.260 | 1.272 | +1.0 % |
| 3-stage | CoreMark rv32im (CoreMark/MHz) | 3.210 | 3.250 | +1.2 % |
| 5-stage | Dhrystone rv32i (DMIPS/MHz) | 0.698 | 0.711 | +1.9 % |
| 5-stage | Dhrystone rv32im (DMIPS/MHz) | 0.709 | 0.731 | +3.1 % |
| 5-stage | CoreMark rv32i (CoreMark/MHz) | 1.054 | 1.080 | +2.5 % |
| 5-stage | CoreMark rv32im (CoreMark/MHz) | 2.643 | 2.725 | +3.1 % |

Cycle and redirect details:

| Core | Bench | Cycles BTB 8 | Cycles BTB 16 | Redirects BTB 8 | Redirects BTB 16 | Correct BTB 8 | Correct BTB 16 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 3-stage | Dhrystone rv32i | 323,022 | 320,527 | 24,004 | 21,509 | 63.6 % | 67.4 % |
| 3-stage | Dhrystone rv32im | 322,521 | 318,531 | 21,503 | 17,513 | 64.2 % | 70.8 % |
| 3-stage | CoreMark rv32i | 2,380,148 | 2,357,866 | 222,489 | 200,207 | 66.7 % | 70.0 % |
| 3-stage | CoreMark rv32im | 934,641 | 923,206 | 48,268 | 36,833 | 72.8 % | 79.2 % |
| 5-stage | Dhrystone rv32i | 407,531 | 400,046 | 22,504 | 20,009 | 65.9 % | 69.7 % |
| 5-stage | Dhrystone rv32im | 401,528 | 389,558 | 20,003 | 16,013 | 66.7 % | 73.3 % |
| 5-stage | CoreMark rv32i | 2,845,768 | 2,778,922 | 189,101 | 166,819 | 71.7 % | 75.0 % |
| 5-stage | CoreMark rv32im | 1,135,255 | 1,100,950 | 43,054 | 31,619 | 75.7 % | 82.2 % |

- The redirect count drops by about the same amount on both cores.
- 3-stage core: each redirect saved is 1 cycle.
- 5-stage core: each redirect saved is about 3 cycles (CoreMark rv32im: 11,435 fewer redirects save 34,305 cycles), because the branch resolves later. So a larger BTB is 2 to 3 times more useful than on the 3-stage core.
- The 3-stage numbers match `docs/design/branch_prediction.md` (gain about 1 %).

### 3. Area

Direct-mapped BTB. Each entry has a valid bit, tag `pc[31:IDX+2]`, target `[31:2]`, 2-bit counter. The BTB of the 5-stage core (`rv32_btb5`) adds 1 call bit for the RAS.

| | BTB 8 | BTB 16 | Added |
| --- | --- | --- | --- |
| BTB flops, 5-stage core (by hand) | 8 × 61 = 488 | 16 × 60 = 960 | +472 |
| 5-stage core, Yosys + Nangate45 (`ENABLE_M=1`) | 41,553 µm², 3,134 flops | 45,496 µm², 3,606 flops | +3,943 µm² (+9.5 %) |
| 3-stage core, Yosys + Nangate45 (`docs/design/branch_prediction.md` section 4) | 32,652 µm² | 37,189 µm² | +4,537 µm² (+13.9 %) |

- The Yosys flop count matches the hand count (+472).
- The Nangate45 numbers are for trend only. Official GPDK45 numbers must come from Genus.
- Area is computed on the core. Compared with the whole `soc_top` (standard cells about 60,000 µm² plus 8 macros 64,000 µm² on GPDK45), the addition is much smaller.
- Timing not measured. The critical path of the 5-stage core is in the multiplier (`docs/implementation/timing_results.md`), and for the 3-stage core from the IMEM macro to `CEN`. The BTB lookup is combinational logic from the PC in IF, and needs a re-check if the 16-entry BTB lengthens the path from IMEM.

### 4. Conclusion

- **3-stage core: keep the 8-entry BTB.** The 16-entry BTB gains only about 1 % but adds about 14 % core area. Same conclusion as `docs/design/branch_prediction.md`.
- **5-stage core: the 16-entry BTB makes sense.** It gains 2 to 3 % (CoreMark rv32im 2.643 to 2.725) for about 9.5 % core area. The gain is larger than on the 3-stage core because each misprediction costs more cycles.
- The 16-entry BTB does not change the comparison of the two cores in `docs/implementation/timing_results.md`. The 5-stage core with a 16-entry BTB still has CoreMark/MHz 2.725, about 15 % below the 3-stage core with an 8-entry BTB (3.210). If the 3-stage core is kept, this only affects the BTB of that core (keep 8 entries).
