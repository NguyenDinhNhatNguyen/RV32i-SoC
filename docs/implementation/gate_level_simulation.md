# GLS of soc_top

Gate-level simulation of the Genus `soc_top` netlist using `tb_soc` and the programs of `make fw-soc` (M1W1 configuration). The goal is to check that the netlist works functionally like the RTL, before running with SDF (section 8).

**Status (19 Nov):** PASS. The official Genus netlist ran on the server with Xcelium, 71/71 tests PASS, zero delay (section 5). GLS with post-layout SDF finished on 26 Nov, 71/71 PASS (section 8). GLS at the max and min corners finished on 26 Nov, 71/71 PASS at each corner (section 9). Submitted V2 layout `s63eco3` (17 Dec): 82/82 PASS at both corners, with a 10 ns clock and at 150 MHz (section 10.3).

## 1. How tb_soc runs at gate level

Enabled by the define `GLS` (`tb/soc/tb_soc.v`). RTL mode is unchanged.

- The top is the netlist `soc_top`, with no parameters passed. The official netlist has `ENABLE_M=1`, `ENABLE_WFI_SLEEP=1`, `ENABLE_DMA=1`, so only the M1W1 configuration programs are run.
- The netlist keeps 8 `sram_2k_macro` macros (4 IMEM, 4 DMEM). `scripts/gls_paths.py` reads the netlist, finds the path of each macro and writes `gls_paths.vh`. After Genus the name may be an escaped name or a flat name. The script handles both. With `CORE1=1` the netlist has a ninth macro (IMEM1 of core 2, `u_core1_imem`); the script also writes `GLS_C1` and `tb_soc` loads it with `+imem1=`.
- The program is loaded directly into the word array of each macro after time 0. The bank is selected by bits [11:10] of the word address, as in the RTL.
- The tb cannot read signals inside the core. The result comes from the write to `tohost` at the pins of the macro that holds that address (`CEN`, `WEN`, `A`, `D`). Writing 1 is PASS. Any other value is FAIL with the test number.
- The fw-soc programs place `tohost` in DMEM. riscv-tests place `tohost` in IMEM (for example `0x6c0`). The tb selects the IMEM or DMEM macro by the `tohost` address.
- Every cycle the tb checks that `uart_tx` is not X, and stops when `+timeout` is exceeded.
- The UART decoder, the DMA statistics and the reset check of RTL mode are disabled.
- The default clock is 10 ns as in the RTL. `GLS_HALF` changes the half period. `GLS_SDF` calls `$sdf_annotate` (see section 8).

## 2. At home: prepare the hex files

The server does not have a complete toolchain to build firmware, so the hex files are created at home and then copied over.

```bash
scripts/eda.sh run "make fw-soc fw-soc-c"
scripts/eda.sh run "make gls-soc-pack"
```

`gls-soc-pack` packs 213 files (71 programs, each with `.imem.hex`, `.dmem.hex`, `.tohost`) into `tb/soc/out/gls_images.tgz`. Copy it to the server.

Test the flow at home, without the server (optional, Icarus on the Yosys netlist, slow):

```bash
scripts/eda.sh run "make gls-soc-home"                    # soc and rv32ui-p-add
scripts/eda.sh run "make gls-soc-home T=soc_fw_rv32im"    # C firmware, about 20 minutes
```

## 3. On the server: run GLS

Run in a clone of the repo on the `main` branch.

```bash
git pull
tar xzf gls_images.tgz
ls -la syn/out_soc/soc_top_netlist.v
make gls-soc T="soc rv32ui-p-add"     # trial run of 2 tests
make gls-soc                           # all 71 tests
```

- The default netlist is `syn/out_soc/soc_top_netlist.v` (RTL `e60437a`, Genus 9 ns). If the netlist is elsewhere, add `NETLIST=<path>`.
- The default cell library is `~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v` (change with `GLS_LIB=...`).
- With xrun, the default macro model is the real model `~/PDK_GPDK45/lib/sram_2k_macro.v`. The script finds the name of the word array in the model by itself and prints a line `word array "..."`. If the script reports it cannot find it, look at the model and set `MACRO_MEM=<array name>`.
- If the real model stores data differently from one 32-bit word per address, run with the home model to check function: `MACRO_V=tb/models/sram_2k_macro.v make gls-soc`. The two models have the same pins and the same read and write behavior (`docs/design/bus_and_memory.md` section 6).
- Zero delay is the default (`-nospecify -notimingchecks`). With SDF, add `SDF=<file> HALF=5` and set `GLS_LIB` to the Stratus model (section 10).

Pass when the last line is `gls-soc: 71 passed, 0 failed`. Per-test logs, `elab.log`, `gls_paths.vh` and `summary.txt` are in `syn/out_soc/gls/`.

Save the results for the repo (only text files created by the team, no library data):

```bash
mkdir -p appendix/gls_soc
cp syn/out_soc/gls/summary.txt syn/out_soc/gls/gls_paths.log appendix/gls_soc/
```

## 4. Variables of scripts/gls_soc.sh

| Variable | Default | Meaning |
|------|----------|---------|
| `SIM` | `xrun` | `xrun` or `iverilog` |
| `NETLIST` | `syn/out_soc/soc_top_netlist.v` | `soc_top` netlist |
| `GLS_LIB` | `~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v` | Verilog cell model |
| `MACRO_V` | real model if present (xrun), otherwise `tb/models/sram_2k_macro.v` | `sram_2k_macro` model |
| `MACRO_MEM` | auto-detected | Name of the word array in `MACRO_V` |
| `SDF` | empty (zero delay) | SDF file for the SDF run, enables timing checks |
| `SDF_MTM` | `MAXIMUM` | Which value of the min:typ:max triple in the SDF |
| `HALF` | 5 | Clock half period (ns) |
| `T` | all 71 tests | List of test names |
| `OUT` | `syn/out_soc/gls` | Run directory |

`bash scripts/gls_soc.sh --list` prints the list of required hex files.

## 5. Results

### 5.1 Server, Genus netlist (19 Nov)

- Netlist: official `soc_top_netlist.v` (RTL `e60437a`, Genus 9 ns, 4068 flops, 136 ICGs), dated 14 Nov.
- Xcelium 24.03, `slow_vdd1v0_basiccells.v`, real macro model `sram_2k_macro.v` (word array named `mem`).
- Zero delay, 10 ns clock. Repo at `a561331`.

| Test | Result |
|------|---------|
| `soc` | PASS, 2458 cycles |
| `rv32ui-p-add` | PASS, 590 cycles |
| All 71 tests (fw-soc M1W1, fw-soc-c, riscv-tests rv32ui, rv32mi, rv32um) | **71 PASS, 0 FAIL** |

The cycle counts match the run at home on the Yosys netlist. Genus flattens the hierarchy above the macro into one escaped name (`\u_imem_u_sram_u_arr_g_multi.g_bank[0].u_mac`). `gls_paths.py` still finds all 8 macros. Logs are in `appendix/gls_soc/`.

Error seen on the server: `python3` reported `undefined symbol: _Py_LegacyLocaleDetected` because the tool's `LD_LIBRARY_PATH` points to a different libpython. `gls_soc.sh` automatically retries with `env -u LD_LIBRARY_PATH python3`.

### 5.2 At home, Yosys netlist (17 Nov)

Yosys netlist of `soc_top` (`syn/yosys/gls_home.tcl`, generic gates, hierarchy kept, macro as a black box), simulated with Icarus using `simcells.v` and the home macro model. Zero delay, 10 ns clock.

| Test | GLS | RTL (fw-soc, fw-soc-c) |
|------|-----|-----|
| `soc` | PASS, 2458 cycles | PASS, 2459 cycles |
| `soc_fw_rv32im` | PASS, 247980 cycles | PASS, 247981 cycles |
| `rv32ui-p-add` | PASS, 590 cycles | PASS |
| `rv32um-p-div` | PASS, 488 cycles | PASS |
| `rv32ui-p-add` modified (PASS code changed to 7) | FAIL, `tohost = 0x00000007 (test 3)` | |
| All 71 tests | 71 PASS, 0 FAIL (20 minutes) | 71 PASS (fw-soc M1W1 and fw-soc-c) |

The cycle counts differ by 1 because in GLS the tb captures the `tohost` write on the falling edge at the macro pins, one cycle earlier than in RTL.

Negative test: the `li gp,1` instruction of `RVTEST_PASS` in the hex file was changed to `li gp,7`. The tb must print FAIL with `tohost = 0x00000007 (test 3)`. This test shows the tb does not report PASS when the program writes the wrong code.

`gls_paths.py` was tried on the Yosys netlist with hierarchy kept (escaped name `\g_multi.g_bank[0]`) and on the flat netlist (one escaped name per macro).

## 6. Limitations

- Internal signals (registers, PC) are not checked. Only the code written to `tohost`, X on `uart_tx` and timeout are checked.
- Only the M1W1 configuration, which is the configuration of the netlist.
- Zero delay checks function only. Timing is checked by STA, and by GLS with SDF in section 8.
- Icarus with a gate netlist is slow (about 20 minutes for 250 thousand cycles). Xcelium is much faster.

## 7. Files

| File | Content |
|------|----------|
| `tb/soc/tb_soc.v` | The `` `ifdef GLS `` branch (loads programs through the macros, captures `tohost` at the DMEM pins) |
| `scripts/gls_soc.sh` | Compiles once, runs each test, prints the PASS/FAIL table (`make gls-soc`) |
| `scripts/gls_paths.py` | Finds the 8 macros (9 with `CORE1=1`) in the netlist, writes `gls_paths.vh` |
| `syn/yosys/gls_home.tcl` | Yosys netlist for trials at home (`make gls-soc-home`) |

## 8. GLS with SDF

Run the post-layout netlist (after ECO) with the Innovus SDF. The goal is to check that the netlist with real delays still runs correctly at 100 MHz and has no timing violations in simulation.

**Status (26 Nov):** done. On the server `gls-soc: 71 passed, 0 failed` with the post-ECO netlist and SDF, 10 ns clock. Every test has the same cycle count as the RTL and 0 timing violations after reset release (section 8.5, `appendix/gls_soc_sdf/`).

### 8.1 Differences from zero delay

- The netlist is `pnr/out_soc_p9/soc_top_pnr.v`, not the Genus netlist. The post-layout netlist has extra clock tree buffers and hold-fix cells, so it must be paired with its own SDF (`pnr/out_soc_p9/soc_top.sdf`, `write_sdf -view av_setup`, slow corner). Do not use the `pre_eco/` directory.
- The cell model must have a `specify` block. The PDK model (`~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v`) has none, it describes function only, so the SDF cannot assign cell delays to it. `make gls-soc-sdf` therefore defaults to the gsclib045 model shipped with Stratus (`GLS_TIMING_LIB` in the Makefile, same directory as Stratus 24.01). This model has 978 `specify` blocks and covers all 222 cell types of the PnR netlist.
- The specify blocks and timing checks of the cell model are enabled (no `-nospecify -notimingchecks`). A test PASSes only when the program writes 1 to `tohost` **and** there are 0 timing violations after reset release.
- Violations before reset release are not counted. The tb prints the line `GLS: reset released at <t> PS` when reset is released. The script counts only the `Timing violation` lines whose `Time:` is from that moment on. Before that the netlist is going from X to the reset values and the circuit is still in reset, so a check there is not a real timing path. The number of violations before reset is still recorded in the log (`NOTE:` line) and on the PASS line.
- The tb captures the `tohost` write on the rising clock edge at the port. The clock reaches the macro later (through the clock tree), so at that moment the macro pins still hold the value the macro is about to latch. At zero delay it still captures on the falling edge as before. Therefore the cycle count with SDF equals the RTL count, 1 cycle more than zero delay.
- `$sdf_annotate` uses the `MAXIMUM` value of the triple (change with `SDF_MTM`) and writes `sdf_annotate.log`. The script copies the SDF into the run directory before reading it, because Xcelium writes the compiled SDF next to the file it reads.
- The clock is 10 ns (`HALF=5`), the sign-off frequency. A higher frequency can be tried with `HALF`, for example `HALF=4.5` for 9 ns.

### 8.2 On the server

The `_p9` PnR run is in a clone that has `pnr/out_soc_p9/`. Locate that directory first:

```bash
ls -la pnr/out_soc_p9/soc_top_pnr.v pnr/out_soc_p9/soc_top.sdf
```

Run in the main clone, reading only the PnR files:

```bash
git pull
P=pnr/out_soc_p9
NETLIST=$P/soc_top_pnr.v SDF=$P/soc_top.sdf make gls-soc-sdf T="soc rv32ui-p-add"
nohup env NETLIST=$P/soc_top_pnr.v SDF=$P/soc_top.sdf make gls-soc-sdf > ~/gls_sdf_run.log 2>&1 &
```

If the Stratus model is elsewhere, add `GLS_LIB=<path of a model with specify>`.

Pass when the last line is `gls-soc: 71 passed, 0 failed` and every PASS line shows `0 timing violations`. Logs are in `syn/out_soc/gls_sdf/`. Also check `syn/out_soc/gls_sdf/sdf_annotate.first.log` (or `elab.log`): the number of annotated cells and no mass of `SDFNEP`, `SDFINF` errors.

Save the results for the repo:

```bash
mkdir -p appendix/gls_soc_sdf
cp syn/out_soc/gls_sdf/summary.txt syn/out_soc/gls_sdf/gls_paths.log appendix/gls_soc_sdf/
grep -E '\*[WE],SDF|Annotat' syn/out_soc/gls_sdf/elab.log | sort | uniq -c > appendix/gls_soc_sdf/sdf_annotate_summary.txt
```

Do not put SDF files, netlists or logs with library data in the repo.

### 8.3 If an error occurs

- **Timing violation:** the script prints the first 2 lines after each `Timing violation` (check type, cell, time). Compare them with the Tempus report to see whether it is a real path or an asynchronous input from the tb, such as `rst_n` or `uart_rx`, that is already a false path in `soc.sdc`.
- **Elaboration reports an SDF/netlist mismatch:** check that the netlist and the SDF come from the same export (same date in `ls -la`).
- **Test times out but there is no violation:** run that test alone with `HALF=10` (20 ns clock). If it then PASSes, that path does not meet 100 MHz in simulation and must be compared with STA.

### 8.4 Check at home (21 Nov)

Icarus with the Yosys netlist and an empty SDF (the `simcells.v` model has no specify, so there are no real delays): `soc`, `rv32ui-p-add`, `dma` PASS. This test only shows that the tb compiles with `GLS_SDF`, can call `$sdf_annotate`, and that the rising-edge `tohost` capture is correct (2459 cycles, equal to RTL). Zero delay is unchanged (`soc` 2458 cycles).

### 8.5 Results on the server (26 Nov)

Netlist and SDF of `pnr/out_soc_p9` (18 Nov, post-ECO, `av_setup`), slow corner, `MAXIMUM`, 10 ns clock.

| Step | Result |
|------|---------|
| PnR netlist, zero delay (PDK model) | `soc` PASS, 2458 cycles. The post-layout netlist is functionally correct |
| SDF with the PDK model | timeout. The model has no `specify`, so cell delays are not assigned, only wire delays remain, and the circuit runs incorrectly |
| SDF with the Stratus gsclib045 model | 71/71 PASS (`soc` 2459 cycles, `rv32ui-p-add` 591 cycles, equal to RTL), 0 violations after reset release |

Timing violations of the `soc` run: 2 hold violations, both at the first clock edge (5416 ps), while reset is held:

- `u_uart_bcnt_reg[12]`: D changes at 5362 ps, hold requires 46 ps.
- `u_uart_bcnt_reg[14]`: D changes at 5470 ps, hold requires 64 ps.

Reset is released many cycles later. These two violations occur while the netlist is going from X to the reset values, not on a real path, so they are not counted (section 8.1). After reset release there is no violation.

Warnings during elaboration (`appendix/gls_soc_sdf/sdf_annotate_summary.txt`). Xcelium stops printing at 1000 warnings, so the counts are truncated and the real numbers are larger:

| Warning | Where | Meaning |
|----------|-------|-------|
| `SDFNET` (500 lines printed) | flops with reset or set: `DFFRHQX1` (the netlist has about 3680 of this cell), `DFFRX1`, `DFFSX1`, `DFFSHQX1` | The SDF has a check `RECREM (posedge RN) (posedge CK)`. The gsclib045 model has no such `$recrem` check, so the recovery/removal check of the reset pin is not verified. The flop delays are still assigned |
| `SDFNSB` (500 lines printed) | all 8 `sram_2k_macro` | The `sram_2k_macro.v` model in the PDK has no `specify` block. The macro receives no delay from the SDF and has no setup/hold check at the macro pins. Read data is available as soon as the clock reaches the macro |

The limitations of GLS with SDF are therefore:

- Reset recovery/removal is not checked. Reset enters the chip through a 2-flop synchronizer, so reset release is synchronous with the clock. Recovery/removal is checked by STA (Tempus).
- Setup/hold at the macro pins is not checked, and the path from the macro output pins is optimistic for setup (the macro has no clock-to-Q delay). Paths into and out of the macro are checked by STA with the macro `.lib` file.
- All paths between standard cells have real delays from the SDF and have setup/hold checks. GLS with SDF checks those paths, together with the post-layout netlist running correctly at 100 MHz.


## 9. GLS with SDF at the max and min corners

The section 8 run covers only the max corner: slow library, `av_setup` SDF, `MAXIMUM` value. That corner checks setup. This run adds the min corner to check hold: fast library, smallest delays.

**Status (26 Nov):** done. On the server, both corners give `gls-soc: 71 passed, 0 failed`, with no timing violations after reset release (section 9.4, `appendix/gls_soc_sdf_minmax/`).

### 9.1 The two runs

| Run | Cell model | SDF | Triple | Mainly checks | Directory |
|----------|------------|-----|-------|--------------|---------|
| max | gsclib045 `slow_vdd1v0_basicCells.v` | Innovus `soc_top.sdf` (`av_setup`, slow, RC typical) | `MAXIMUM` | setup | `syn/out_soc/gls_sdf_max/` |
| min | gsclib045 `fast_vdd1v0_basicCells.v` | Tempus `soc_top_hold.sdf` (`av_hold`, fast, RC typical) | `MINIMUM` | hold | `syn/out_soc/gls_sdf_min/` |

- The PnR flow (`pnr/scripts/run_all.tcl`) writes only the `av_setup` SDF. The `av_hold` SDF is produced by `make sdf-soc-hold` using Tempus (`sta/scripts/sdf_soc.tcl`). The script reads the post-ECO netlist and SPEF of `pnr/out_soc_p9`, together with the `mmmc.view` shared by PnR and STA. The script reads only PnR files and does not open the Innovus database.
- `write_sdf` uses `-recompute_delay_calc`, so each arc between two pins has its own delay, as Tempus recommends for simulation (warning `SDF-808` in the first run on 26 Nov).
- The script also writes `soc_top_setup.sdf` using Tempus. This file is for comparison with the Innovus SDF if the two corners give unusually different results.
- The SDC is `syn/constraints/soc.sdc` at 10 ns. Delays in the SDF do not depend on the period, the SDC is only needed for Tempus to build the clock.
- Both runs use a 10 ns clock with timing checks enabled, under the same rule as section 8: only violations after reset release are counted (section 8.1).
- The hold SDF has 259 negative wire delays (`INTERCONNECT`), the largest -6 ps. At the fast corner the slew at the receiving pin is better than at the driving pin, so Tempus computes a slightly negative wire delay. Xcelium does not accept negative delays and sets 258 values to 0 (warning `SDFNDP`). The maximum error is 6 ps, smaller than the +20 ps hold margin of STA. Negative timing checks in the SDF (for example `RECREM (-0.087)`) are valid and are not changed.
- The SRAM library has only the typical corner, and the `sram_2k_macro.v` model has no `specify` (section 8.5). At both corners the macro has no delay and no check. Hold at the macro pins is checked by STA (hold +0.020 ns, `docs/implementation/timing_results.md` section 6).

### 9.2 On the server

```bash
git pull
P=pnr/out_soc_p9
make sdf-soc-hold GLS_PNR=$P
make gls-soc-sdf-minmax GLS_PNR=$P RUN=min T="soc rv32ui-p-add"
nohup make gls-soc-sdf-minmax GLS_PNR=$P > ~/gls_minmax_run.log 2>&1 &
```

- `sdf-soc-hold` prints 2 lines, `SDF: hold ...` and `SDF: setup ...`, with the file sizes. The SDFs and the log are in `syn/out_soc/sdf_minmax/`.
- Pass when both runs report `gls-soc: 71 passed, 0 failed`. See `grep -E '^=====|^gls-soc:' ~/gls_minmax_run.log`.
- To run a single corner: `RUN=max` or `RUN=min`.

Save the results for the repo:

```bash
for c in max min; do mkdir -p appendix/gls_soc_sdf_minmax/$c; cp syn/out_soc/gls_sdf_$c/summary.txt appendix/gls_soc_sdf_minmax/$c/; grep -E '\*[WE],SDF' syn/out_soc/gls_sdf_$c/elab.log | sed -E 's/.*(\*[WE],[A-Z]+).*of module ([A-Za-z0-9_]+).*/\1 \2/; t; s/.*(\*[WE],[A-Z]+).*/\1/' | sort | uniq -c > appendix/gls_soc_sdf_minmax/$c/sdf_annotate_summary.txt; done
grep -hE '^(SDF|WARNING)' syn/out_soc/sdf_minmax/tempus.out > appendix/gls_soc_sdf_minmax/tempus_sdf.txt
```

Do not put SDF files, netlists, SPEF files or logs with library data in the repo.

### 9.3 If an error occurs

- **`sdf-soc-hold` does not write the SDF:** see `syn/out_soc/sdf_minmax/tempus.log`, look for `ERROR` or `WARNING: command "write_sdf`.
- **The min corner has a hold violation:** take the `Scope:` and `Time:` lines of the violation. Compare with the Tempus `hold.rpt` in `appendix/sta_soc_p9_sta05/route_10_cross/`. STA reports a hold margin of +0.020 ns, so a violation in simulation is a path that STA and GLS interpret differently, usually an asynchronous path that is a false path.
- **The min corner times out but there is no violation:** run that test with `TRACE=50` to compare the macro pins with the max run.

### 9.4 Results on the server (26 Nov)

Post-ECO netlist of `pnr/out_soc_p9`, 10 ns clock, timing checks enabled. Run with `make gls-soc-sdf-minmax`, finished at 10:51.

| Corner | Model, SDF | Result | Violations before reset release | SDF warnings |
|-----|------------|---------|-------------------------|--------------|
| max | slow, Innovus `av_setup`, `MAXIMUM` | 71/71 PASS, cycle counts equal to RTL, 0 violations | 2 (hold at `u_uart_bcnt_reg`, as in section 8.5) | `SDFNET` (RECREM), `SDFNSB` (macro) |
| min | fast, Tempus `av_hold`, `MINIMUM` | 71/71 PASS, cycle counts equal to RTL, 0 violations | 0 | same as the max corner, plus 258 `SDFNDP` (negative wire delays set to 0, section 9.1) |

Conclusion: the post-layout netlist runs all 71 programs correctly at both the largest delays (slow corner) and the smallest delays (fast corner). All paths between standard cells meet setup at the max corner and meet hold at the min corner. The two limitations of section 8.5 remain (no recovery/removal check, no timing at the macro), and STA checks those parts.

## 10. V2: GLS with SDF must use the Stratus model

**Mandatory rule:** every GLS with SDF must set `GLS_LIB` to the Stratus model (`gsclib045_svt`, which has `specify`). Do not use the figures of an SDF run with the PDK model.

Calling `scripts/gls_soc.sh` directly with `SDF=...` without setting `GLS_LIB` makes the script use the PDK model (`~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v`). This model has no `specify` block (section 8.1), so the SDF can only assign wire delays. The CPU is stuck from cycle 0, the test times out, yet the log still reports 0 timing violations. This 0 is meaningless, because the model has no timing check to report one. `make gls-soc-sdf` and `make gls-soc-sdf-minmax` are not affected, because the Makefile presets the Stratus model.

### 10.1 Correct commands

```bash
STR=/home/eda/cadence/STRATUS2401/share/stratus/techlibs/GPDK045/gsclib045_svt/verilog
# Setup corner
NETLIST=$P/soc_top_pnr.v SDF=$P/soc_top.sdf SDF_MTM=MAXIMUM \
  GLS_LIB=$STR/slow_vdd1v0_basicCells.v OUT=syn/<directory> bash scripts/gls_soc.sh
# Hold corner, av_hold SDF from make sdf-soc-hold
NETLIST=$P/soc_top_pnr.v SDF=<soc_top_hold.sdf> SDF_MTM=MINIMUM \
  GLS_LIB=$STR/fast_vdd1v0_basicCells.v OUT=syn/<directory> bash scripts/gls_soc.sh
```

Check which model was loaded before trusting the result. The Stratus name is spelled `basicCells`, the PDK name is spelled `basiccells`:

```bash
grep -oE '[^ ]*basic[Cc]ells\.v' <OUT>/elab.log | sort -u
```

### 10.2 Results for the V2 `_v2_12` layout and the V2 frequency sweep (12 Dec to 14 Dec)

Runs to find the cause (11 Dec):

| Netlist | Cell model | SDF | Result |
|---------|------------|-----|---------|
| `_v2_12` layout | PDK | none (zero delay) | CoreMark, Dhrystone PASS |
| `_v2_12` layout | PDK | yes | CoreMark, Dhrystone timeout at 2,000,000 cycles, 0 violations |
| Genus | PDK | yes | timeout |
| `_ctrl` layout | Stratus | yes | PASS |

- The log of the timeout run loaded `slow_vdd1v0_basiccells.v` (PDK), with 1,000 `SDFNSB` warnings and 736 `SDFNDP`. The round number 1,000 may be due to Xcelium stopping printing (section 8.5), so the real number may be larger. In the correct run of section 8.5, `SDFNSB` appears only for the 8 SRAM macros.
- Zero delay PASSes, so the netlist is functionally correct. The Genus netlist with SDF also times out, so the fault is not in the `_v2_12` layout. The `_ctrl` run PASSes and loaded the Stratus model. This is exactly the behavior seen in V1 (section 8.5, row "SDF with the PDK model").

**`_v2_12` layout with the Stratus model**, 10 ns clock, timing checks enabled. All three runs PASS, 0 violations after reset release:

| Run | Model, SDF | Result | Violations before reset release | Directory on the server |
|----------|------------|---------|------------------------:|---------------------|
| Benchmark | slow, `MAXIMUM` | CoreMark, Dhrystone 2/2 PASS | 4 | `syn/out_gls_v212_stratus` |
| max | slow, `MAXIMUM` | **82/82 PASS** | 4 | `syn/out_gls_v212_all` |
| min | fast, `MINIMUM` | **82/82 PASS** | 0 | `syn/out_gls_v212_min` |

CoreMark runs 1,040,708 cycles, Dhrystone 378,276, `accel_bench` 186,673, equal to the RTL figures (`docs/evaluation/ppa_results.md` section 10.4). Summaries are in `appendix/gls_soc_v2_12_sdf/`. The benchmark run also records SAIF for `docs/implementation/power_results.md` section 10.

**V2 frequency sweep**, two builds run through all 82 tests at the two corners, with the same model and clock:

| Build | Benchmark (max) | max | min |
|-----|-----------------|-----|-----|
| `p52` | 3/3 PASS | 81/82, `spi_pwm` FAIL | 81/82, `spi_pwm` FAIL |
| `opt52` | 3/3 PASS | **82/82 PASS** | **82/82 PASS** |

- `p52` fails `spi_pwm` at both corners with the same line `uart_tx = X (gate level, cycle 2025)`. All 69 violations of each run are at one flop, `u_gpio_in_s1_reg[15]`, the first stage of the GPIO synchronizer. Pin D changes 21 ps before the clock edge at the max corner and 18 ps at the min corner, falling in the setup/hold window, so the flop outputs X.
- `tb_soc` connects `pwm_o` back to `gpio_i[15]` with no delay. `soc.sdc` sets a false path on `gpio_i`, because it is an asynchronous input, so Tempus does not report this path. On the chip, the 2-flop synchronizer handles this case, while the simulation propagates X. The X most likely reaches `uart_tx` when the firmware reads GPIO; the waveform has not been traced to confirm this. The result is still recorded as FAIL.
- `opt52` PASSes at the min corner although the Tempus hold is negative (-0.175 ns per `soc.sdc`). GLS checks only the paths that the program exercises and does not add uncertainty, so it cannot replace STA.
- `p48`, `opt48`, `opt50` ran only the benchmark at the max corner, 3/3 PASS. `opt46` timed out in CoreMark and Dhrystone, had timing violations, and was cut at the 8-hour limit before finishing `accel_bench` (`docs/evaluation/ppa_results.md` section 10.2).
- Summaries are in `appendix/v2f_survey/<build>/gls/`.

### 10.3 Results for the submitted layout `s63eco3` (17 and 18 Dec)

Netlist and SDF of the submitted layout `s63eco3`, Stratus model, timing checks enabled. All runs PASS with 0 timing violations after reset release.

| Run | Model, SDF | Clock | Result | Violations before reset release |
|-----|------------|-------|--------|------------------------:|
| max | slow, `MAXIMUM` | 10 ns | **82/82 PASS** | 1 per test |
| min | fast, `MINIMUM` | 10 ns | **82/82 PASS** | 0 |
| max at the signoff frequency | slow, `MAXIMUM` | 6.666 ns (150 MHz) | **82/82 PASS** | |
| min at the signoff frequency | fast, `MINIMUM` | 6.666 ns (150 MHz) | **82/82 PASS** (18 Dec) | 0 |

- The 82 tests include the 3 benchmarks. CoreMark runs 1,040,708 cycles, Dhrystone 378,276, `accel_bench` 186,673, the same as the RTL and the `_v2_12` layout.
- The 150 MHz run uses `HALF=3.333`. The server copy of the GLS script was patched to print a non-integer clock period in the log line. The simulation itself is unchanged.
- The 150 MHz benchmark run also records SAIF for the power measured at 150 MHz (`docs/evaluation/ppa_results.md` section 0).
- Summaries are in `appendix/signoff_s63eco3/gls_power/` (`max/`, `min/`, `gls_150mhz_queue.log` for the max corner at 150 MHz, `min_150mhz/`).
