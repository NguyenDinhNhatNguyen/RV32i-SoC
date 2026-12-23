# LEC of `soc_top`: Conformal, RTL vs Genus netlist

This document describes the logical equivalence checking (LEC) flow for `soc_top` using Cadence Conformal 24.1, how to run it, how to read the results, the result of the first trial run (LEC-01), and the results of LEC-02 (RTL vs the official 14 Nov netlist), LEC-03 (synthesized netlist vs post-layout netlist) and LEC-05 (synthesized netlist vs final layout netlist). The flow runs on the university server, which has Conformal. The home Docker environment has no Cadence.

| File | Role |
| --- | --- |
| `lec/soc_rtl2gate.do.in` | Dofile template. Edit this one, not the generated file |
| `lec/run_lec_soc.sh` | Checks the inputs, generates `lec/soc_rtl2gate.do`, runs `lec`, prints the result line |
| `lec/soc_rtl2gate.do` | Generated dofile, the file Conformal reads |
| `lec/apb_bridge_rtl2gate.do.in`, `lec/run_lec_apb_bridge.sh` | Stand-alone LEC of the `apb_bridge` block (section 5) |
| `lec/precheck_lec02.sh` | Pre-checks before LEC-02: netlist, git state, RTL changed after the frozen commit |
| `lec/soc_gate2gate.do.in`, `lec/run_lec_g2g.sh` | LEC-03: synthesized netlist vs post-layout netlist. `DRY_RUN=1` and `CHECK=1` check the inputs (section 4) |
| `appendix/lec_soc/` | Text reports of the runs: `run3/` (LEC-02), `run4_seqfb/` (LEC-02 with `SEQ_FEEDBACK=1`), `g2g/` (LEC-03), `g2g_lec05/` (LEC-05) |

## 1. How the flow works

`run_lec_soc.sh` does the following in order:

1. Checks that the dofile template, the netlist `syn/out_soc/soc_top_netlist.v` and the `lec` command exist. Prints the current commit, the size and write time of the netlist, and warns if any RTL file is newer than the netlist (meaning the RTL changed after synthesis).
2. Copies the netlist to `LEC_DIR` (default `syn/out_soc_lec`), so a new synthesis run does not change the netlist while LEC is running.
3. Builds the golden RTL file list with `ls`. The list matches `syn/scripts/synth_soc.tcl`: `rtl/core/rv32_*.v`, `rtl/bus`, `rtl/mem`, `rtl/periph`, and four `rtl/accel` files (`pe.v`, `accelerator_top.v`, `accel_wrapper.v`, `accel_apb.v`).
4. Fills the template `lec/soc_rtl2gate.do.in` into `lec/soc_rtl2gate.do`.
5. Runs `lec -nogui -dofile lec/soc_rtl2gate.do < /dev/null`, writes the log to `LEC_DIR/lec.txt` and the reports to `LEC_DIR/reports/`.

Both sides use the same top `soc_top` with default parameters, because Genus synthesizes `soc_top` directly, with no wrapper like `rv32_core`.

### Dofile

Most commands come from `lec/core_rtl2gate.do` (already run on the server, D-042) and `lec/accel_rtl2gate.do`:

- `set dofile abort off`: a failing command (for example a missing license) does not stop the dofile. Therefore the log must be searched for `// Error` after each run.
- `read library -both ~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v`: the standard-cell library.
- `add search path rtl/core|bus|mem -design -golden`: Conformal 24.1 does not accept `-incdir` in `read design`, so `add search path` is used for `include` files (`rv32_defs.vh`, `boot_rom_init.vh`).
- `set flatten model -seq_constant`, `-seq_constant_x_to 0`, `-nodff_to_dlat_zero`, `-nodff_to_dlat_feedback`, `-hier_seq_merge`, and `-gated_clock` (the netlist has latch-and-AND clock gating cells, which Conformal models as flop enables).
- `set compare effort high`, `add compared points -all`, `compare`.
- After `compare`: `report compare data -class nonequivalent -verbose`, `report compare data -class abort`, `report verification`, `report unmapped points`.

`analyze datapath` needs a Conformal_Ultra license, which the university does not have. `analyze multiplier -cdp_info` does not, and it closed the 115 aborts in `s63g` (RTL to mapped netlist 4285/4285, `appendix/signoff_s63g/lec/rtl_vs_map/lec.do`).

### SRAM macro

`sram_2k_macro` (8 instances, 1024x32) is treated as a black box on both sides. It must be declared **before** `read design`:

- `add black box` placed after `read design` does not work: the errors `referenced but not defined` and `Golden does not exist` occurred earlier.
- `read library` of the macro (without `-append`) reports `Library for golden design already exists`.
- The method in use (`MACRO_MODE=undef`): `set undefined cell black_box -noascend -both`. Both `read design` commands succeed.

This method treats **every** missing module as a black box, so the dofile has `report black box -both` right after reading the design. The list must contain only `sram_2k_macro`. The 14 Nov run showed exactly that (details in section 4).

## 2. How to run

Requirements: run on the university server, in the repo directory, with `syn/out_soc/soc_top_netlist.v` present and the `lec` command in `PATH`. Call `lec` directly, not through `scripts/eda.sh` (which runs in Docker at home).

Check that the RTL has not changed since synthesis. For example, the 12 Nov netlist was synthesized from commit `eced27a`:

```bash
git diff --stat eced27a HEAD -- rtl
```

No output means the RTL is unchanged. The script also warns if any RTL file is newer than the netlist.

Since 28 Nov the RTL on `main` contains V2 changes (`45b776c`, accelerator), so it differs from the RTL of the V1 netlist (`e60437a`). LEC for V1 must run on the tag `v1-signoff` (RTL identical to `e60437a`) in a separate clone, for example:

```bash
git clone -b v1-signoff https://github.com/NguyenDinhNhatNguyen/RV32i-SoC.git rv32i-v1
```

LEC for V2 runs on `main` with the V2 netlist.

**Step 1. Generate the dofile, without calling Conformal:**

```bash
DRY_RUN=1 bash lec/run_lec_soc.sh
```

There must be no `ERROR` or `STOP` line. The `Dofile written` line gives the number of golden RTL files and the `MACRO_MODE` in use. Each RTL file is on its own line, joined by `\`, and the `set undefined cell` line comes before `read design -golden`.

**Step 2. Short check, design read only (a few seconds).** Cut the dofile before `set system mode lec`:

```bash
sed '/^set system mode lec/,$d' lec/soc_rtl2gate.do > ~/lec_soc_check.do
echo "exit -force" >> ~/lec_soc_check.do
lec -nogui -dofile ~/lec_soc_check.do < /dev/null > ~/lec_soc_check.log 2>&1
grep -n '// Error' ~/lec_soc_check.log | head -20
grep -n -A12 'report black box' ~/lec_soc_check.log
```

Pass when there is no `// Error`, both golden and revised are read successfully, and `report black box -both` lists only `sram_2k_macro`.

**Step 3. Full run, in the background:**

```bash
nohup bash lec/run_lec_soc.sh > ~/lec_soc_run.txt 2>&1 &
tail -n 20 ~/lec_soc_run.txt
tail -n 20 syn/out_soc_lec/lec.txt
```

With `nohup`, closing the terminal does not stop the command. The server is shared, so do not `kill` other users' processes. Reference run times: core LEC about 53 minutes (`docs/implementation/core_synthesis.md`), accelerator about 9 minutes, `soc_top` 106 minutes (13 Nov run).

### Environment variables (all optional)

| Variable | Default | Meaning |
| --- | --- | --- |
| `SRC_DIR` | `syn/out_soc` | Directory holding the netlist `soc_top_netlist.v` |
| `LEC_DIR` | `syn/out_soc_lec` | Netlist copy and results. Set it differently (for example `syn/out_soc_lec2`) to avoid overwriting a previous run |
| `MACRO_MODE` | `undef` | `undef`: `set undefined cell black_box`. `lib` and `verilog`: `read library -both -append -liberty` or `-verilog` for the macro, not tried yet |
| `THREADS` | off | Adds `set parallel option -threads N` before `compare`. Syntax taken from `help`; not known whether it needs a license or is faster |
| `ONE_LINE` | `0` | `1`: write `read design -golden` on one long line like `core_rtl2gate.do` |
| `SEQ_FEEDBACK` | `0` | `1`: adds `set flatten model -seq_constant_feedback` after the other flatten options, for constant flops with a hold mux (the 11 Non-equivalent points in section 4). Run on the server on 20 Nov (LEC-02, section 4): the result did not change |
| `SEQ_EFFORT` | empty | `high` (or `medium`): adds `set flatten model -seq_constant_effort high`, making Conformal search deeper for flops that are constant in every reachable state. Added on 21 Nov to try the remaining Non-equivalent point of LEC-02 (`clk_cnt_reg[15]`). Run on 25 Nov (LEC-02 run 5, section 4): the result did not change |
| `DRY_RUN` | `0` | `1`: only generate the dofile, do not run `lec` |

Example: `LEC_DIR=syn/out_soc_lec2 THREADS=4 nohup bash lec/run_lec_soc.sh > ~/lec_soc_run2.txt 2>&1 &`

### Result files (in `LEC_DIR/reports/` and `LEC_DIR/`)

| File | Content |
| --- | --- |
| `lec.txt` | Full Conformal log |
| `lec_verification.rpt` | Summary: comparison result and warning items |
| `lec_noneq.rpt` | Each Non-equivalent point, with the point that causes the mismatch (`-verbose`) |
| `lec_abort.rpt` | Each Abort point |
| `lec_unmapped.rpt` | Points that could not be mapped, and the reason |

Copy only text reports into `appendix/lec_soc/`. Do not put netlists, SDF, SPEF, GDS, `.lib` or `.lef` files in the repo (`.gitignore` blocks these types, and `git add -f` is not used). The directories `syn/out_soc_lec*/` contain netlist copies, so do not add them. Do not run `make synth-soc` for LEC, because it overwrites `syn/out_soc`. `make synth-soc-sweep` writes only to `syn/out_soc_sweep/`, and the netlists there can be used with `SRC_DIR`.

## 3. How to read the results

- **Equivalent**: the two sides are equivalent.
- **Non-equivalent**: the D-input function of the compare point differs between RTL and netlist. The `-verbose` report gives the point on both sides and the point causing the mismatch (`Due to these Non-equivalent points`).
- **Abort**: Conformal stopped because it ran out of effort, with no conclusion on equivalence.
- **Unmapped**: a point that exists on only one side or cannot be mapped. Each point has a reason, for example `unreachable: all paths to outputs are blocked` (no path to an output) or `Gated-clock deglitching latch` (latch of a clock gating cell).
- `report verification` has the item `Black box due to undefined cells: yes` when a black box exists. For `soc_top` this is expected because of `sram_2k_macro`.

The team criterion (`docs/implementation/flow_guide.md`) is 0 Non-equivalent. Core figures for reference (D-042): 2199 Equivalent, 0 Non-equivalent, 68 Abort in the multiplier and divider due to the missing Conformal_Ultra license, core GLS 49/49 PASS.

## 4. Results

Netlist `syn/out_soc/soc_top_netlist.v` of 12 Nov (3,323,276 bytes), synthesized from commit `eced27a`. Since then there has been only one change in `rtl/`: `rtl/accel/accel_apb.v`, a comment only (commit `2cebbc6`). The 13 Nov run took 106 minutes. The 14 Nov run used the new dofile with reports listing each point and gave the same figures.

| | Points |
| --- | --- |
| Equivalent | 3966 (71 PO, 3887 DFF, 8 BBOX) |
| Non-equivalent | 11 (all DFF) |
| Abort | 112 (all DFF) |
| Unmapped | 206 on the revised side, 69 on the golden side |
| `report verification` result | `FAIL:NONEQ` |

`report black box -both` lists only `sram_2k_macro`. The log has `51 undriven pins in Revised` (warning `RTL2.13`), origin not yet known.

### The 11 Non-equivalent points

At all 11 points, the netlist side has the D pin tied to a constant (`ZERO` or `ONE`), while the RTL has a MUX.

| Point | D in netlist | Observation in RTL |
| --- | --- | --- |
| `u_uart/tx_sh_reg[8]` | `ONE` (netlist: `.D (1'b1)`) | `uart_apb.v`: both load branches (`tx_start`, `tx_bound`) put `1'b1` into bit 8 |
| `g_spi.u_spi/gen_spi.ctrl_div_reg[15:8]` (8 points) | `ZERO` (netlist: `.D (1'b0)` at bit 15) | `spi_apb.v`: loads `ctrl_div <= {8'd0, PWDATA[15:8]}`, resets to 0 |
| `g_i2c.u_i2c/gen_i2c.state_reg[3]` | `ZERO` (netlist: `.D (1'b0)`) | `i2c_apb.v`: the states only take values 0 to 6, bit 3 is never 1 |
| `u_core/wb_cause_q_reg[4]` | `ZERO` | `rv32_core.v`: `wb_cause_q` receives an exception code (0 to 7 and 11, `rv32_defs.vh`) or an interrupt code (3, 7, 11, `RV_INT_*`), all below 16, so bit 4 is always 0 |

For the first 3 cases, the common point is a flop with a hold path whose loaded value is always a constant. Genus replaces the D pin with the constant, while the RTL keeps the MUX, so the two D functions differ. The fix was merged on 14 Nov (commit `e60437a`): narrow four registers and drop the constant bits (`tx_sh` 8 bits, `ctrl_div` 8 bits, `state` 3 bits, `wb_cause_q` 4 bits). The official netlist was re-synthesized on this RTL the same day (`docs/implementation/timing_results.md` sections 1 and 5). LEC on the new netlist (LEC-02) is at the end of section 4.

### The 112 Abort points

- 68 points in `u_core/g_md.u_muldiv`: `p_hi_q_reg[47:15]` (33 bits) and `p_lo_q_reg[48:14]` (35 bits). These are the two partial products of the 33x17 signed multiplier (`p_lo`, `p_hi` in `rv32_muldiv.v`). The low bits were proven, only the high bits Abort. This matches the 68 Aborts of the core in D-042 (the dofile was also at `compare effort high`). The only way to resolve them is `analyze datapath`, which needs a Conformal_Ultra license the university does not have. The multiplier and divider function is checked by GLS (49/49 PASS rv32ui and rv32um, D-042).
- 44 points in `u_apb`: `st_reg[0]`, `psel_reg[8:0]`, `rsp_err_reg`, `rsp_rdata_reg[31:0]`, `rsp_valid_reg`.

For `u_apb`, the stand-alone LEC of the `apb_bridge` block (section 5) gives 0 Abort and 94/94 DFF Equivalent. So the Aborts in `soc_top` are not caused by the block logic but by cones that are too large when the whole SoC is compared. No other option has been tried to reduce Aborts.

### The 206 Unmapped points

- 69 DFF on each side, the same set: the edge flops of the accelerator PE array. Both sides report `unreachable: all paths to outputs are blocked`. The count matches `accelerator_top.v`:

  | Flop | Why it has no load | Count |
  | --- | --- | --- |
  | `a_out_reg` of the column-3 PEs | Goes out to `a_wire[i][4]`, no PE receives it | 4 rows x 8 bits = 32 |
  | `b_out_reg` of the row-3 PEs | Goes out to `b_wire[4][j]`, no PE receives it | 4 columns x 8 bits = 32 |
  | `valid_out_reg` of the column-3 PEs | Goes out to `v_wire[i][4]`, nobody receives it | 4 |
  | `done` of `accelerator_top` | `accel_wrapper` does not use `core_done`, it counts LAT itself | 1 |

  Both RTL and netlist keep these flops because the flow keeps every flop, including those with no load (D-042). This is a consequence of the flow, not an RTL bug.
- 137 DLAT only in the netlist: latches of the clock gating cells (`RC_CG_HIER_INST*`, `RC_CG_DECLONE_HIER_INST*`), reason `Gated-clock deglitching latch`. The count 137 matches the 137 ICGs in `docs/implementation/timing_results.md` (12 Nov). The core LEC in D-042 also had 58 unreachable ICG latches. The enable function was modeled by `-gated_clock` as the flop enable.
- `report verification` shows `Incomplete verification: 0`.

### LEC-02 on the official 14 Nov netlist (run on 20 Nov)

Netlist `syn/out_soc/soc_top_netlist.v` of 14 Nov (top `soc_top`, 9 ns period), synthesized after commit `e60437a` (RTL fix for the constant bits). `lec/run_lec_soc.sh` was run twice: `syn/out_soc_lec3` (default) and `syn/out_soc_lec4` (`SEQ_FEEDBACK=1`, adds `set flatten model -seq_constant_feedback`, confirmed in `lec.txt`). Run 4:

| | Points |
| --- | --- |
| Equivalent | 3965 (71 PO, 3886 DFF, 8 BBOX) |
| Non-equivalent | 1 (DFF) |
| Abort | 112 (all DFF, same cause as above) |
| `report verification` result | `FAIL:NONEQ`, `Non-standard modeling options used: 0`, `Incomplete verification: 0` |

All 11 Non-equivalent points of 12 Nov are gone. One new point remains: `g_spi.u_spi/gen_spi.clk_cnt_reg[15]`. The netlist connects `.D (1'b0)` (line 22348) while the RTL still has a MUX. This is a side effect of the fix: `ctrl_div` is now only 8 bits but `clk_cnt` is still 16 bits.

Conclusion: this is not a functional bug. `clk_cnt` is assigned in only 4 places in `spi_apb.v`: reset to 0 (line 68), load `{8'd0, ctrl_div}` (lines 82, 88), and decrement by 1 (line 115) only when `clk_cnt != 0` (the `else` branch of line 87). So `clk_cnt <= 255` in every state, bits [15:8] are always 0, and the Genus `D=1'b0` is correct. Conformal cannot prove this inductive invariant, so it still reports Non-equivalent, even with `-seq_constant_feedback` enabled. The team decided on 21 Nov not to change the RTL, because a change would require redoing synthesis, PnR, ECO, STA, LEC and GLS.

### LEC-02 run 5: `SEQ_EFFORT=high` (25 Nov)

`SEQ_EFFORT` was added to `lec/run_lec_soc.sh` (commit `53bb87e`, `set flatten model -seq_constant_effort high`). Run with `SEQ_FEEDBACK=1 SEQ_EFFORT=high LEC_DIR=syn/out_soc_lec5`, the same 14 Nov netlist and RTL `e60437a`. The option was accepted by Conformal (checked beforehand with a shortened dofile, no `// Error`). Result: 3965 Equivalent (71 PO, 3886 DFF, 8 BBOX), 1 Non-equivalent, 112 Abort, identical to run 4. The point `clk_cnt_reg[15]` remains, accepted together with the proof above. `report verification` shows `FAIL:NONEQ` only because of this point. Reports are in `appendix/lec_soc/run5_seqeff/`.

### LEC-03: synthesized netlist vs post-layout netlist (20 Nov)

Golden is `syn/out_soc/soc_top_netlist.v` (14 Nov 15:55), revised is `pnr/out_soc_p9/soc_top_pnr.v` (18 Nov 15:31, not the `pre_eco` version). Run with `lec/run_lec_g2g.sh` (template dofile `lec/soc_gate2gate.do.in`, results in `syn/out_soc_lec_g2g/`). Before running, `DRY_RUN=1` and `CHECK=1` confirmed: 8 macros on each side, only `sram_2k_macro` missing from the cell library (treated as a black box), 0 FILL/DECAP/TAP instances, no `// Error` line. The `compare` step took about 10 seconds of CPU.

| | Points |
| --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 341: 205 on the golden side (69 DFF, 136 DLAT), 136 on the revised side (136 DLAT) |
| `report verification` result | `PASS`, `Incomplete verification: 0` |

The two netlists are functionally equivalent, so CTS, hold fixing and ECO did not change the logic. The "Design ambiguity" point is the `sram_2k_macro` black box, as in the other LEC runs.

- **272 DLAT points** are the ICG deglitching latches (`Gated-clock deglitching latch`), 136 on each side, matching `icg=136` of the 14 Nov netlist.
- **69 DFF points only in golden** are the PE edge flops and `done` described in section 4 (32 + 32 + 4 + 1), all `unreachable: all paths to outputs are blocked`. The post-layout netlist no longer has these flops (the revised side has no Unmapped DFF points). The cause is not confirmed: the PnR optimization step may have removed flops with no load. These flops have no path to an output, so losing them does not change the function.

### LEC-05: synthesized netlist vs final layout netlist (26 Nov)

Golden is `syn/out_soc/soc_top_netlist.v` (14 Nov 15:55), revised is `pnr/out_soc_p9/trim/soc_top_pnr.v` (26 Nov 13:10, exported from `route_trim.enc` after the final physical design step). Run command:

```bash
REVISED=pnr/out_soc_p9/trim/soc_top_pnr.v LEC_DIR=syn/out_soc_lec05 bash lec/run_lec_g2g.sh
```

A `DRY_RUN=1` run beforehand had no errors. `run_log.txt` confirms 8 macros on each side, only `sram_2k_macro` missing from the cell library, 0 FILL/DECAP/TAP instances, no `// Error` line.

| | Points |
| --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 341: 205 on the golden side (69 DFF, 136 DLAT), 136 on the revised side (136 DLAT) |
| `report verification` result | `PASS`, `Incomplete verification: 0` |

The figures are identical to LEC-03. The final layout netlist is equivalent to the synthesized netlist, so the final physical design step did not change the logic. The Unmapped points have the same causes as in LEC-03. Reports are in `appendix/lec_soc/g2g_lec05/`.

### V2 netlist vs `_v2_12` layout netlist (10 Dec)

Golden is `syn/out_soc/soc_top_netlist.v` (a copy of `v2_12_c3_p6p667/soc_top_netlist.v`, synthesized on 9 Dec on the frozen commit `31de447`, 6.667 ns, 1 core, 8 macros, 4276 flops, 142 ICGs), revised is `pnr/out_soc_v2_12/soc_top_pnr.v` (exported from `pnr/run_soc_v2_12/DBS/route.enc.dat`, 10 Dec). Run command:

```bash
GOLDEN=syn/out_soc/soc_top_netlist.v REVISED=pnr/out_soc_v2_12/soc_top_pnr.v LEC_DIR=syn/out_soc_lec_g2g_v2_12 bash lec/run_lec_g2g.sh
```

The script confirms 8 `sram_2k_macro` macros on both sides, only `sram_2k_macro` is a black box, 0 FILL/DECAP/TAP instances, no `// Error` line.

| | Points |
| --- | --- |
| Equivalent | 4285 (71 PO, 4206 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 354: 212 on the golden side (70 DFF, 142 DLAT), 142 on the revised side (142 DLAT) |
| `report verification` result | `PASS`, `Incomplete verification: 0` |

The 142 DLAT on each side match `icg=142` of the V2 netlist. The 70 DFF only in golden are `unreachable` flops with no path to an output, similar to LEC-03 and LEC-05. Reports are in `appendix/lec_soc/g2g_v2_12/`.

### Submitted layout `s63eco3` (17 Dec)

The submitted netlist was synthesized again at 6.3 ns on the frozen commit `31de447` (1 core, 8 macros), then placed, routed and fixed with ECO rounds at 6.667 ns. Reports are in `appendix/signoff_s63eco3/lec_g2g/` and `appendix/signoff_s63eco3/lec_rtl/`.

| Pair | Equivalent | Non-equivalent | Abort | Result |
| --- | --- | --- | --- | --- |
| Genus netlist vs layout netlist | 4285 (71 PO, 4206 DFF, 8 BBOX) | 0 | 0 | `PASS`, 0 ANTENNA cells in the revised netlist |
| RTL vs layout netlist | 4170 (71 PO, 4091 DFF, 8 BBOX) | 0 | 115 | `ABORT` |

- The 115 Abort points are all DFFs: 69 in the multiplier and divider `u_core/g_md.u_muldiv` and 46 in `u_apb` (`psel_reg` 11, `rsp_rdata_reg` 32, `st_reg`, `rsp_err_reg`, `rsp_valid_reg` 1 each). They are the same groups as V1 (section 4, 44 points in `u_apb`). `psel_reg` grows from 9 to 11 bits because V2 has more APB slots.
- In `s63eco3` the cause was that `analyze multiplier` was not used, as in V1. `s63g` compares the RTL with the Genus netlist and then that netlist with the layout, both 4285 equivalent, 0 abort. The stand-alone LEC of `apb_bridge` (section 5) has 0 Abort, and GLS with SDF passes 82/82 at both corners (`docs/implementation/gate_level_simulation.md` section 10.3).
- A second run with `analyze abort -compare` and a third run with complete effort on 16 threads were started on 17 Dec. Their results were not available when this section was written.

## 5. Stand-alone LEC of the `apb_bridge` block (14 Nov)

Run to check the 44 Aborts of `u_apb` in section 4. It uses `lec/apb_bridge_rtl2gate.do.in` (template) and `lec/run_lec_apb_bridge.sh`, with the same commands as `lec/core_rtl2gate.do`, and the block netlist `syn/out_blocks/apb_bridge/apb_bridge_netlist.v` (synthesized 30 Oct). Results are in `syn/out_apb_bridge_lec/reports/`.

| | Points |
| --- | --- |
| Equivalent | 183 (89 PO, 94 DFF) |
| Non-equivalent | 1 (PO `penable`) |
| Abort | 0 |
| Unmapped | 5: `penable_reg` on the golden side, 4 ICG DLAT on the revised side |

- **Abort:** 94/94 DFF Equivalent, 0 Abort.
- **PO `penable`:** the block netlist has 94 flops and no `penable_reg`. According to the RTL, `penable` goes to 1 when `st` moves to `ST_ACCESS` and goes to 0 when `st` leaves `ST_ACCESS` (`ST_ACCESS = 2'd2`), so `penable` equals `st[1]` in every reachable state. Genus merged these two flops. Conformal compares only combinational logic and does not know the two flops are equal, so it reports PO `penable` as different. This is a result of the mapping, not a functional bug. In the `soc_top` LEC this point does not appear because the SoC netlist keeps the flop.
- The block netlist is the 30 Oct version, older than `rtl/bus/soc_map.vh` (commit `b3c6518`, 11 Nov). The `psel` width in the netlist is 9, matching `SOC_APB_N = 9`. The block has not been re-synthesized for comparison.

## 6. Limitations

- There is no `analyze datapath` (needs Conformal_Ultra), so the multiplier and divider blocks may Abort. GLS adds functional checking (`make gls-core` for the core).
- The SRAM macro is a black box: LEC does not check the inside of the macro.
- `MACRO_MODE=undef` hides every missing module. Always cross-check `report black box -both`.
- `spi clk_cnt_reg[15]` is still reported Non-equivalent in LEC-02 although this bit is constant 0 (section 4). Conformal cannot prove the inductive invariant. Narrowing `clk_cnt` to 8 bits would remove this point but would require re-synthesis, so the team accepted this point together with the proof in section 4.
- LEC-03 only checks equivalence between two netlists, not function against the RTL. Post-layout function needs GLS with SDF.
- Results are valid only for the netlist and RTL of the run. If the RTL or netlist changes, the run must be repeated.
- Shell files edited on Windows may have their line endings changed. If `bash` reports `$'\r': command not found`, run `sed -i 's/\r$//' <file>`.
