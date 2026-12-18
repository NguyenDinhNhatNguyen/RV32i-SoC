# Timing estimate of rv32_core (home flow, Nangate45)

**The numbers here only show trends.** The library is Nangate45 (open library, 45 nm, typical corner 1.1 V, 25 °C), not GPDK45.
There is no placement and no routing. Wire delay comes from the default Nangate45 wire load, and the clock is ideal.
The official numbers (frequency, slack) come from Genus and Innovus on the lab server.

**Status:** tasks 1, 2 and 3 are done. The decisions are recorded in `docs/design/core_decisions.md` (D-036, D-037).

## How to run

```sh
make sta-core-nangate       # rv32_core with ENABLE_M=0 and 1
```

- `scripts/get_nangate45.sh` downloads the liberty file `NangateOpenCellLibrary_typical.lib` from OpenROAD-flow-scripts into `syn/run_yosys/lib/`. That folder is ignored by `.gitignore`, so no `.lib` file is committed.
- `syn/yosys/synth_nangate.tcl`: Yosys 0.33 synthesizes and maps to Nangate45 cells.
- `syn/yosys/sta_nangate.tcl`: OpenSTA reads the netlist and prints the critical path and F_max. Results are in `syn/run_yosys/<label>_ng/`.
- The Genus scripts in `syn/scripts/` are not touched.

Installing OpenSTA at home (no root needed): use micromamba to install the `openroad` package from the `litex-hub` channel. The package includes `sta` (OpenSTA 2.3.1).

```sh
micromamba create -p ~/.local/opt/openroad -c litex-hub -c conda-forge openroad
ln -s ~/.local/opt/openroad/bin/sta ~/.local/bin/sta
```

## Notes on the flow

- The default abc script of Yosys 0.33 neither inserts buffers nor resizes cells. High-fanout nets (for example `ex_hold_q`, which drives 60 cells) get unrealistic delays, so the script adds `buffer`, `upsize` and `dnsize`.
- Yosys 0.33 maps adders, subtractors and comparators to ripple chains, while Genus picks fast adders. The script uses `syn/yosys/lcu_kogge_stone.v` to map the carry as Kogge-Stone. It was proven equivalent to the ripple version with the Yosys SAT solver.
- Minimal constraints: 20 ns clock, zero input and output delay, false path from `rst_n`. F_max is taken from flop-to-flop paths. Input paths (from `if_rdata_i`, `d_rsp_rdata_i`) and output paths are reported separately, because their real delay depends on the SRAM macro and the bus.
- The abc result varies with the delay target `-D`. Before and after numbers are therefore compared over the same `-D` range (1500, 2000, 2500, 3000 ps).
- One cross-check with OpenROAD (rough placement, `repair_design`) gave 2.4 to 2.6 ns flop to flop, close to the wire-load flow (2.5 to 2.8 ns). The simple flow is good enough to see trends.

## Task 1. Baseline numbers (RTL on main, before optimization)

Minimum flop-to-flop period (ns) by abc delay target:

| Configuration | D=1500 | D=2000 | D=2500 | D=3000 |
| --- | ---: | ---: | ---: | ---: |
| ENABLE_M=0 | 2.281 | 2.529 | 2.529 | 2.529 |
| ENABLE_M=1 | 3.054 | 3.054 | 3.352 | 3.484 |

At D=2000, ENABLE_M=0 reaches about 395 MHz with 17,112 µm². ENABLE_M=1 reaches about 327 MHz with 28,039 µm². The requirement is only 50 MHz, so there is a large margin even if GPDK45 and routing make it several times slower.

Critical path of ENABLE_M=0 (main signals marked `keep` so that their names stay readable):

`ex_hold_q` → instruction mux → forward → `ex_rs2` → branch compare `ex_lt` → `ex_br_cond` → `ex_exc` → `ex_trap` → `d_req_valid_o` → `pipe_stall` → `ex_go` → enable of every pipeline register.

So the branch compare result and the low bits of the ALU (bit 0 also muxes the SLT result and must go through the whole carry chain) sit on the path that decides the bus request and the pipeline stall, even though a load or store is never a jump.

The critical path of ENABLE_M=1 goes into the multiplier (`p_lo_q`, `p_hi_q`) and `wb_result_q`. The multiplier is split into 2 cycles by design, so it was not changed.

## Task 2. Trying to shorten the critical path (RTL change not kept)

Two changes were tried in `rtl/core/rv32_core.v`:

1. `ex_addr_lo`: the two low bits of the load or store address and of the jump target are computed by a 2-bit adder on the ALU operands instead of `ex_alu_res[1:0]`. These instructions always use ADD, so the value is the same.
2. `ex_ok`: `d_req_valid_o`, `md_req` and `ex_redirect` use exceptions per instruction group instead of `ex_trap`. The decoder forces every flag to 0 for an illegal instruction and each instruction sets only one flag. A load or store can then only have a fetch error or a misaligned address, an M instruction only a fetch error, and a jump only a fetch error or a misaligned target.

Checks on the trial version:

- Formally equivalent to the original RTL (Yosys `equiv_make`, `equiv_simple`, `equiv_induct`) for both ENABLE_M=0 and 1. Every flop and output was proven except the 2 bits of `u_lsu_align.req_addr_lo_i`. These bits differ only for a non-ADD instruction, and then `d_req_valid_o = 0` and WB is not a load, so nobody uses them.
- All 12 regression targets pass. The cycle counts of `make bench-core` are identical to the original (CPI unchanged).

Minimum flop-to-flop period (ns), original → trial:

| Configuration | D=1500 | D=2000 | D=2500 | D=3000 |
| --- | ---: | ---: | ---: | ---: |
| ENABLE_M=0 | 2.281 → 2.179 (−4.5%) | 2.529 → 2.392 (−5.4%) | 2.529 → 2.392 (−5.4%) | 2.529 → 2.392 (−5.4%) |
| ENABLE_M=1 | 3.054 → 3.027 (−0.9%) | 3.054 → 3.027 (−0.9%) | 3.352 → 3.396 (+1.3%) | 3.484 → 3.594 (+3.2%) |

abc noise: adding only `ex_addr_lo` (a small change) made M0 2.3% faster and M1 3.3% slower. The noise is therefore about ±3%.

**Conclusion:** ENABLE_M=0 is about 5% faster, only slightly above the noise. ENABLE_M=1 does not improve because its critical path is in the multiplier and in the regfile → ALU → `wb_result_q` path. Under the rule "keep a change only when it clearly beats the noise", **the RTL change is not kept**, only the numbers are (D-036). The requirement is 50 MHz (20 ns), and the core has many times that margin.

The trial patch was kept in `syn/run_timing/opt2_decision_path.patch` (ignored, only on the machine that ran it). If Genus ever reports a setup violation on the `ex_trap` → `ex_go` path, this patch can be applied again.

## Task 3. Clock gating

Genus inserts clock gating for groups of flops that have a clear enable in the RTL (the form `else if (en) q <= d`). Count with Yosys `opt_dff` (flops with an enable pin):

| Configuration | Flops | With enable, before | With enable, after |
| --- | ---: | ---: | ---: |
| ENABLE_M=0 | 1,478 | 1,475 (99.8%) | 1,475 (99.8%) |
| ENABLE_M=1 | 1,682 | 1,679 (99.8%) | 1,679 (99.8%) |

The three flops without an enable are `ex_fetch_q`, `ex_hold_q` and `ex_req_wait_q`. Each is 1 bit and changes almost every cycle, so gating them is not worth it (by default Genus does not gate groups of fewer than 3 flops either).

The ratio does not change, because the problem is not a missing enable but an enable that is almost always on:

- Before: the upper 32 bits of `mcycle` had the enable `~wr_mcycle`, which is on every cycle. The upper half of `minstret` was enabled on every retired instruction. The clock of these 64 flops was almost never blocked, although their value only changes when the lower half overflows (about once every 86 seconds at 50 MHz).
- After (`rtl/core/rv32_csr.v`): each 32-bit half has its own always block. The upper half loads only when it is written (`mcycleh`, `minstreth`) or when the lower half is all ones and incrementing.

Estimated number of counter flops clocked per cycle, with the CoreMark CPI of 1.2 (`minstret` increments in about 83% of cycles):

| | `mcycle` | `minstret` | Total |
| --- | ---: | ---: | ---: |
| Before | 64 | 64 × 0.83 = 53 | 117 |
| After | 32 | 32 × 0.83 = 27 | 59 |

About 58 fewer flops are clocked per cycle, about 4% of the core flops. This is a hand estimate. The real power numbers come from Genus or Innovus with SAIF on the lab server.

Checks:

- Formally equivalent to the old version (Yosys `equiv_make`, `equiv_simple`, `equiv_induct`) for both ENABLE_M=0 and 1. Every flop and output was proven, 0 unproven points.
- All 12 regression targets pass, lint has 0 warnings. The cycle counts of `make bench-core` are identical to the original.
- `fw/tests/asm/trap.S` (tests 83 and 84) already checks the carry from the lower to the upper half of `mcycle`. The `minstret` overflow has no simulation test (it needs 2^32 instructions) and relies on the formal proof only.

Timing and area after the change (ns, µm², D=2000): ENABLE_M=0 2.575 and 17,032, ENABLE_M=1 3.067 and 28,559. The difference from the original is within the abc noise (±3%).

The other groups already have sensible enables: the regfile (one enable per register), `ex_instr_hold_q` (loads only during a stall), the WB registers (`ex_go & ex_valid`), the rarely written CSRs (`mtvec`, `mscratch`, `mepc`, `mcause`, `mtval`), and the M unit (partial products load only when a multiply starts, divider registers load only while dividing). `wb_instr_q` (32 bits) loads on every instruction although it is only needed for CSR instructions and for mtval of an illegal instruction. It was not changed because `tb_core` uses `wb_instr_q` to print the instruction trace and to recognize M, MRET and FENCE.I instructions, so the testbench would also need changes.

## Changing `abc -fast` to `abc` (26 Oct)

The Yosys in the IIC-OSIC-TOOLS 2026.10 Docker image does not accept `abc -fast`. Line 43 of `syn/yosys/synth_nangate.tcl` was changed to `abc`. This step only maps generic logic, and `abc -liberty` then maps again to Nangate45 cells. From then on `make sta-core-nangate` stops with an error and prints the last 20 lines of `yosys.log` or `sta.log` if a step fails.

New numbers (D=2000, Yosys 0.33, same RTL as task 3):

| Configuration | `abc -fast` (task 3) | `abc` | Difference |
| --- | --- | --- | --- |
| ENABLE_M=0 | 2.575 ns, 17,032 µm² | 2.855 ns (350 MHz), 16,995 µm² | +10.9% period, −0.2% area |
| ENABLE_M=1 | 3.067 ns, 28,559 µm² | 3.007 ns (333 MHz), 28,463 µm² | −2.0% period, −0.3% area |

The difference comes only from dropping `-fast`. M0 was run again with `abc -fast` on the same RTL and gave exactly 2.575 ns and 17,032 µm². The generic `abc` step produces a different logic structure, so the following `abc -liberty` optimizes it to a different result. M0 moves beyond the ±3% noise of task 2, M1 stays within it. The tables of tasks 1 and 2 were measured with `abc -fast` and can only be compared with each other, not with the new numbers. The core still has a large margin over 50 MHz.

## Repeated measurement in one environment (27 Oct)

Environment: WSL (Ubuntu), Yosys 0.33 (git sha1 2584903a060), OpenSTA 2.3.1, Nangate45 typical liberty, `make sta-core-nangate` with the default abc target `-D 2000`. Three RTL versions were run at the same time on the same machine.

| RTL | ENABLE_M=0 | ENABLE_M=1 |
| --- | --- | --- |
| Before D-038 (commit 322375e) | 2.855 ns (350 MHz), 16,995 µm² | 3.007 ns (333 MHz), 28,463 µm² |
| Main after D-038 (commit 524f322) | 2.856 ns (350 MHz), 16,929 µm² | 3.113 ns (321 MHz), 27,876 µm² |
| BTB branch, `ENABLE_BTB=0` | 2.852 ns (351 MHz), 16,981 µm² | 3.235 ns (309 MHz), 28,339 µm² |

- The first two rows match the numbers recorded above and in D-038 to 3 digits. The old numbers therefore do not depend on the measuring environment.
- The ENABLE_M=1 difference between D-038 (3.113 ns) and `docs/design/branch_prediction.md` (3.235 ns) comes from the RTL, not the environment. `ENABLE_BTB=0` is logically equivalent to main (proven by Yosys), but the source has a different structure (extra muxes and parameters), so abc builds a different circuit. The 3.9% difference is about the ±3% abc noise.
- ENABLE_M=0 area: 16,995 µm² before D-038, 16,929 µm² after D-038, 16,981 µm² on the BTB branch. The three numbers differ by less than 0.4%.
- When comparing branch prediction options, use the base of the BTB branch (same source), not the numbers of main.

## Lab server results (29 and 30 Oct)

GPDK45 numbers, a different library from the tables above, so they cannot be compared directly.

- **Critical path in `soc_top`** (Genus, 29 Oct): 17.57 ns, from CLK of the IMEM macro through the ALU to `if_pc_q[31]`. Slack +2.18 ns at a 20 ns period, F_max about 57 MHz (`docs/implementation/timing_results.md`). This is the number when Genus only has to meet 20 ns. The period sweep of 30 and 31 Oct (`docs/implementation/timing_results.md` section 4) gives an F_max after synthesis of about 200 MHz: 5 ns passes, 4 ns misses by 0.69 ns. The critical path still goes from the macro through the branch compare to `if_pc_q`, except at 8 ns where it is the multiplier `u_muldiv`. These are all post-synthesis numbers without wire delay. This is the branch compare and PC redirect path, not the `ex_trap` → `ex_go` path of task 2. Slack is positive, so the task 2 patch is not needed.
- **LEC** (Conformal 24.1, without Ultra, 30 Oct): 2199 Equivalent, 0 Non-equivalent, 68 Abort. The abort points are DFFs of the 32×32 multiply and divide block. Mapping is complete: 2163 DFFs in golden equal those in revised, plus 58 unreachable ICG latches.
- **GLS** (Xcelium 24.03, 30 Oct): 49/49 PASS (rv32ui and rv32um) on the Genus netlist with SDF, 20 ns clock.
- How to run and the server fixes: `docs/implementation/core_synthesis.md` sections 6 and 7, D-042.

## Remaining items

- On the lab server: run Genus with clock gating on, and compare the ICG count and power before and after D-037.
- If Genus reports a setup violation on the `ex_trap` → `ex_go` path, apply the task 2 patch again.

The trial RTL copies, sweep results and the original regression logs are in `syn/run_timing/` (ignored, only on the machine that ran them).
