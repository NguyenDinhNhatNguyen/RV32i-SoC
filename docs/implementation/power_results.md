# soc_top power before and after layout

Exports SAIF (or VCD) for each testcase from the GLS of the `soc_top` netlist, then computes pre-layout power with Genus for each testcase and for the default toggle rate. The SAIF files are reused for the post-layout power (section 9).

**Status (26 Nov):** done. All 8 testcases PASS at gate level and have a SAIF. Genus assigned activity to 100% of flops and nets. The power table is in section 5. Post-layout power is done (26 Nov), section 9. V2 layout power (the official numbers, with SDF-annotated SAIF) and the measurement-period experiment are in section 10.

## 1. Method

1. `make gls-soc-saif`: GLS with Xcelium on the Genus netlist of the timing sign-off, zero delay, 10 ns clock. Each testcase writes one SAIF file of `tb_soc.dut`.
2. `make power-soc`: one Genus run per case (`syn/scripts/power_soc.tcl`). The script reads the netlist, the slow library and the SRAM macro, `soc.sdc` with a 10 ns period, the activity file, then runs `report_power`.
3. The `default` case reads no activity. Genus uses the tool's default toggle rate and probability (values recorded in `default/activity.txt`). This is the method used for the power number of the timing sign-off.

The SAIF measurement window starts when reset is released (`running = 1`) and ends at the `tohost` write. This is also the cycle counting window. Energy of a testcase = total power × number of cycles × 10 ns.

Only the slow corner exists (0.9 V, 125 °C, library `slow_vdd1v0`), because the PDK has no typical library. The Genus report shows `PVT_0P9V_125C`, the Innovus report shows rail VDD 0.9 V. The result is at the same corner as the Genus power report in the timing sign-off.

## 2. Testcases

All run on the M1W1 configuration of the netlist (`PWR_TESTS` in the Makefile). The instruction count (instret) comes from RTL simulation, used to compute EPI.

| Testcase | Content | Cycles (RTL) | Instret (RTL) |
|----------|---------|-------------:|--------------:|
| `soc` | UART, GPIO, timer, interrupts | 2459 | 1604 |
| `dma` | DMA memory copy over APB | 12540 | 8963 |
| `i2c` | I2C with a simulated slave | 1504 | 1066 |
| `spi_pwm` | SPI loopback, PWM | 2607 | 1934 |
| `soc_fw_rv32im` | C firmware, with accelerator | 247981 | 217079 |
| `coremark_rv32im` | CoreMark | 1040708 | 922375 |
| `dhrystone_rv32im` | Dhrystone | 378276 | 305018 |
| `accel_bench_rv32im` | Matrix multiplication with the accelerator and in software | 162596 | 117726 |

## 3. Preparing the hex files (local machine)

```bash
scripts/eda.sh run "make fw-soc fw-soc-c bench-soc"
scripts/eda.sh run "make gls-soc-pack"
```

Copy `tb/soc/out/gls_images.tgz` to the machine that runs Xcelium. `gls-soc-pack` also packs the hex images of the 3 rv32im benchmarks (222 files).

## 4. On the simulation server

```bash
cd ~/RV32i-SoC-main && git pull && tar xzf gls_images.tgz
NET=~/RV32i-SoC/syn/out_soc/soc_top_netlist.v
NETLIST=$NET make gls-soc-saif
NETLIST=$NET make power-soc
cat syn/out_soc/power/summary.md
```

- `gls-soc-saif` must print `gls-soc: 8 passed, 0 failed`. The SAIF files are in `syn/out_soc/gls_pwr/saif/`.
- `power-soc` prints the total power of each case. The table is in `syn/out_soc/power/summary.md`. Full reports are in `syn/out_soc/power/<testcase>/` (`power.rpt`, `power_hier.rpt` per module, `activity.txt`, `genus.log`).
- Check in `genus.log` the ratio of nets assigned activity from the SAIF. A low ratio means the names in the SAIF do not match the netlist (see section 7).
- Run one testcase: `NETLIST=$NET make gls-soc-saif PWR_TESTS=soc`, then `NETLIST=$NET T="default soc" make power-soc`.

Save the results for the repo (only generated text files):

```bash
mkdir -p appendix/power_soc_pre
cp syn/out_soc/power/summary.md appendix/power_soc_pre/
for d in syn/out_soc/power/*/; do t=$(basename $d); mkdir -p appendix/power_soc_pre/$t; cp $d/power.rpt $d/power_hier.rpt $d/activity.txt appendix/power_soc_pre/$t/ 2>/dev/null; done
cp syn/out_soc/gls_pwr/summary.txt appendix/power_soc_pre/gls_summary.txt
```

SAIF files are large and are not committed to the repo. Keep them on the server in `syn/out_soc/gls_pwr/saif/` for the post-layout run.

## 5. Results (26 Nov)

Genus netlist of the timing sign-off, slow corner, 10 ns clock. Power in mW. Energy = total power × cycles × 10 ns. EPI (energy per instruction) = energy / RTL instret (section 2).

| Testcase | Cycles (GLS) | Leakage | Internal | Switching | Total (mW) | Energy (µJ) | EPI (pJ/instr) |
|----------|-------------:|--------:|---------:|----------:|-----------:|------------:|---------------:|
| `default` (default toggle) | - | 0.0109 | 0.5463 | 0.1787 | 0.7359 | - | - |
| `soc` | 2458 | 0.0173 | 0.2230 | 0.0656 | 0.3060 | 0.0075 | 4.69 |
| `dma` | 12539 | 0.0189 | 0.2685 | 0.0952 | 0.3826 | 0.0480 | 5.35 |
| `i2c` | 1503 | 0.0180 | 0.2337 | 0.0696 | 0.3214 | 0.0048 | 4.53 |
| `spi_pwm` | 2606 | 0.0181 | 0.2600 | 0.0803 | 0.3584 | 0.0093 | 4.83 |
| `soc_fw_rv32im` | 247980 | 0.0183 | 0.3287 | 0.1306 | 0.4776 | 1.1844 | 5.46 |
| `coremark_rv32im` | 1040707 | 0.0197 | 0.3126 | 0.1235 | 0.4557 | 4.7425 | 5.14 |
| `dhrystone_rv32im` | 378275 | 0.0205 | 0.2824 | 0.1060 | 0.4090 | 1.5471 | 5.07 |
| `accel_bench_rv32im` | 162595 | 0.0192 | 0.2965 | 0.1088 | 0.4245 | 0.6902 | 5.86 |

GLS has 1 cycle fewer than RTL, because at zero delay the testbench catches the `tohost` write on the falling edge (`docs/implementation/gate_level_simulation.md` section 8.1).

Observations:

- With real activity, power is 0.31 to 0.48 mW. This is 35 to 58% lower than the `default` case (0.74 mW). The default Genus toggle therefore gives a pessimistic number. Use the SAIF numbers for the PPA table.
- Internal power is about 69 to 73% of the total. Switching is 21 to 27%, leakage below 6%.
- The short peripheral tests (`soc`, `i2c`) have the lowest power, because the core waits for peripherals much of the time. The compute programs (`soc_fw`, CoreMark) have the highest power, about 0.46 to 0.48 mW.
- EPI is about 4.5 to 5.9 pJ/instruction. CoreMark is 5.14 pJ/instruction. `accel_bench` is highest because the accelerator is also active.
- The `default` number of 0.736 mW at 10 ns matches the 0.817 mW of the timing sign-off at 9 ns (ratio 9/10).
- Genus 21.1 reads the SAIF with `read_saif -instance tb_soc/dut`. Activity is assigned to 100% of objects: 4122 flops, 136 clock gating cells, 22825 nets.

The SAIF files are in `syn/out_soc/gls_pwr/saif/` on the server, for the post-layout run. The per-case reports are in `appendix/power_soc_pre/`.

## 6. Local checks (19 Nov)

- `tb_soc -DGLS` with `+vcd=`: writes the VCD of `dut` over exactly the measurement window (Icarus, Yosys netlist, test `soc`, 16 MB for 2458 cycles). Because the VCD is very large, the long testcases use the Xcelium SAIF.
- The SAIF uses the xmsim Tcl command `dumpsaif`. With define `GLS_SAIF`, the testbench stops with `$stop` when reset is released and when `tohost` is written, and the Tcl script turns `dumpsaif` on and off at those two points. The `$toggle_*` tasks cannot be used because xmsim reports `*E,MSSYSTF` (tried on the server on 19 Nov).
- `power_soc.sh` was tested on the report-reading part with the `power.rpt` file of the timing sign-off: it splits leakage, internal, switching and total correctly, and computes energy correctly.
- The RTL mode of `tb_soc` is unchanged: fw-soc 131/131, fw-soc-c 2/2. Local GLS: `soc` and `dma` PASS.
- 3 benchmarks at gate level: on the server (26 Nov) Xcelium ran CoreMark in 26 minutes, all 3 PASS.

## 7. If errors occur on the server

- **No SAIF file** (`ERROR: no SAIF written`): see the test log in `syn/out_soc/gls_pwr/<test>.log`. VCD can be used instead for short tests: `VCD=1 OUT=syn/out_soc/gls_pwr T="soc dma i2c spi_pwm" NETLIST=$NET bash scripts/gls_soc.sh`. `power-soc` picks up the VCD automatically when there is no SAIF.
- **Genus cannot read the activity:** `power_soc.tcl` tries `read_activity_file -scope`, `read_activity_file -instance`, then `read_saif` (or `read_vcd`) in turn. Whichever command works is written to `activity.txt`. If all three fail, check the error section in `genus.log`.
- **Low activity assignment ratio:** change the scope with `PWR_SCOPE=tb_soc.dut` or `PWR_SCOPE=dut` (environment variable of `power_soc.tcl`).

## 8. Files

| File | Content |
|------|---------|
| `tb/soc/tb_soc.v` | In GLS mode: `+vcd=<file>` and define `GLS_SAIF`, window from reset release to the `tohost` write |
| `scripts/gls_soc.sh` | `SAIF=1`, `VCD=1`, `BENCH=1` and the rv32im benchmarks |
| `syn/scripts/power_soc.tcl` | Genus: netlist, 10 ns SDC, activity, `report_power` |
| `scripts/power_soc.sh` | Runs Genus for each case, writes the `summary.md` table (`make power-soc`) |
| `power/run_power_post_meas.sh`, `power/power_post_meas.tcl` | Same as `run_power_post.sh`, plus `MEAS_PERIOD` (section 10) |

## 9. Post-layout power (26 Nov)

Layout `_p9` (`DBS/route_eco.enc`), post-ECO SPEF, SAIF from the pre-layout run (simulated at 10 ns), Innovus 21.19, slow corner. The database keeps the 9 ns SDC of the PnR, so the report shows `Clock Period: 0.009000 usec` (section 9.1, last observation). How to run on the server:

```bash
ACT_DIR=$HOME/RV32i-SoC-main/syn/out_soc/gls_pwr bash power/run_power_post.sh
```

Reports are in `appendix/power_soc_post/`. Power in mW. Energy and EPI are computed as in section 5.

| Testcase | Leakage | Internal | Switching | Total (mW) | vs. pre-layout (x) | Energy (µJ) | EPI (pJ/instr) |
|----------|--------:|---------:|----------:|-----------:|-------------------:|------------:|---------------:|
| `soc` | 0.0179 | 0.3078 | 0.2543 | 0.5800 | 1.90 | 0.0143 | 8.89 |
| `dma` | 0.0195 | 0.3759 | 0.3587 | 0.7541 | 1.97 | 0.0946 | 10.55 |
| `i2c` | 0.0185 | 0.3233 | 0.2742 | 0.6161 | 1.92 | 0.0093 | 8.69 |
| `spi_pwm` | 0.0186 | 0.3581 | 0.3152 | 0.6919 | 1.93 | 0.0180 | 9.32 |
| `soc_fw_rv32im` | 0.0189 | 0.4602 | 0.4857 | 0.9647 | 2.02 | 2.3923 | 11.02 |
| `coremark_rv32im` | 0.0202 | 0.4360 | 0.4507 | 0.9069 | 1.99 | 9.4384 | 10.23 |
| `dhrystone_rv32im` | 0.0211 | 0.3944 | 0.3916 | 0.8071 | 1.97 | 3.0530 | 10.01 |
| `accel_bench_rv32im` | 0.0198 | 0.4119 | 0.4071 | 0.8389 | 1.98 | 1.3640 | 11.59 |

Observations and limitations:

- Post-layout power is 1.90 to 2.02 times the pre-layout power. The increase is mainly in combinational logic, then the clock tree (the breakdown table is below). The two steps use two different tools (Genus and Innovus).
- Activity assigned from the SAIF: inputs, flops and macro outputs 100%, all nets 80.7%. The rest is propagated by Innovus itself.
- Only the slow corner, typical RC.
- The final check only modified the `VSS` grid (`route_trim.enc`), the netlist and signal wires are unchanged, so this is not re-run.

### 9.1 Power by cell group

Innovus splits power by group in the `Group` table of `appendix/power_soc_post/<testcase>/power.rpt`. The Clock column is the sum of the two lines `Clock (Combinational)` and `Clock (Sequential)`, and matches the `clk` line in the `Clock` table of the report (CoreMark 0.17 mW). Units mW.

| Testcase | Sequential | Combinational | Clock | Clock / total | Macro | Macro leakage | Total | Increase from combinational logic | Increase from clock |
|----------|-----------:|--------------:|------:|--------------:|------:|--------------:|------:|----------------------------------:|--------------------:|
| `soc` | 0.1518 | 0.2304 | 0.1650 | 28.4% | 0.0329 | 0.0161 | 0.5800 | 56% | 41% |
| `dma` | 0.1658 | 0.3844 | 0.1663 | 22.0% | 0.0377 | 0.0176 | 0.7541 | 67% | 30% |
| `i2c` | 0.1578 | 0.2569 | 0.1656 | 26.9% | 0.0359 | 0.0167 | 0.6161 | 59% | 38% |
| `spi_pwm` | 0.1655 | 0.3256 | 0.1664 | 24.1% | 0.0343 | 0.0168 | 0.6919 | 64% | 34% |
| `soc_fw_rv32im` | 0.1961 | 0.5654 | 0.1694 | 17.6% | 0.0339 | 0.0170 | 0.9647 | 75% | 24% |
| `coremark_rv32im` | 0.1838 | 0.5153 | 0.1700 | 18.7% | 0.0379 | 0.0184 | 0.9069 | 73% | 26% |
| `dhrystone_rv32im` | 0.1710 | 0.4279 | 0.1681 | 20.8% | 0.0402 | 0.0193 | 0.8071 | 69% | 29% |
| `accel_bench_rv32im` | 0.1794 | 0.4551 | 0.1671 | 19.9% | 0.0373 | 0.0180 | 0.8389 | 70% | 28% |

The last two columns are relative to the pre-layout run. The Genus report splits groups into `register`, `logic`, `clock`, `bbox` (macro). The increase from combinational logic is post-layout Combinational minus pre-layout `logic`. The increase from clock is post-layout Clock minus pre-layout `clock`. The group splits of the two tools do not match exactly, so this is an estimate.

Observations:

- The clock tree costs about 0.17 mW in every testcase, i.e. 18 to 28% of the total. Before layout Genus counts only about 0.053 mW because the CTS clock tree does not exist yet.
- The post-layout increase comes mainly from combinational logic (56 to 75%), with the clock tree 24 to 41%. Sequential and macro are almost unchanged. The expected causes are real wire load instead of wireload models, hold-fix buffers and post-route optimisation, and the 19.3% of nets without SAIF that Innovus propagates itself.
- The SRAM macros account for only about 4% of the total. The dynamic part of all 8 macros is only 0.017 to 0.021 mW, about 0.2 pJ per cycle, even though the IMEM is read almost every cycle. This is low for a real SRAM at 45 nm. It depends on the power data in the course's `sram_2k_macro.lib`, which could not be verified. Total power may therefore be lower than reality for the SRAM part.
- `power_post.tcl` does not load the 10 ns SDC, so Innovus uses the 9 ns period of the PnR. The nets with SAIF (80.7%) get exactly the toggle of the 10 ns simulation, and the `clk` line has a toggle of 199.97 MHz. The remaining 19.3% of nets, propagated by Innovus, may be computed at 111 MHz, so this part may be slightly higher than reality. On the final V2 layout, correcting the measurement period does not change the power (section 10), but the SAIF there assigns 99.5% of nets. V1 has not been re-run, so no conclusion can be drawn for V1.
- Macro leakage is about 91% of total leakage (CoreMark 0.0184 of 0.0202 mW). Standard cell leakage is only about 0.002 mW.

## 10. V2: setting the measurement period with MEAS_PERIOD (13 Dec)

**Conclusion (14 Dec):** the hypothesis that "nets not in the SAIF are overcounted by about 1.5 times" is **wrong** for V2. The SAIF covers 99.5% of nets, so the old measurement method is still valid. The roughly 28% difference between SDF-annotated SAIF and zero delay is mainly glitches. The official V2 numbers use the SDF-annotated SAIF.

### 10.1 Initial hypothesis and the test

`power_post.tcl` opens the database with `restoreDesign`, so Innovus reloads the constraint mode of the PnR, including the clock period at PnR time. Nets in the SAIF get exactly the toggle of the 10 ns simulation. It was suspected that nets not assigned by the SAIF are computed by Innovus with the SDC period, i.e. at a higher frequency than the simulation (these nets are 19.3% in the post-layout run):

| Layout | SDC period in the database | Frequency per SDC | vs. SAIF 10 ns |
|--------|---------------------------:|------------------:|---------------:|
| V1 `_p9` (post-layout run) | 9 ns | 111 MHz | 1.11 times |
| V2 `_v2_12`, `_ctrl` | 6.667 ns | 150 MHz | 1.5 times |
| V2-F `p48` | 4.8 ns | 208 MHz | 2.08 times |

If true, each layout would be overcounted by a different amount, and EPI could not be compared between layouts. To test it, after `set_power_analysis_mode`, the clock is recreated with the period of the simulation, then set to propagated again because `create_clock` returns the clock to ideal:

```tcl
set_interactive_constraint_modes [all_constraint_modes -active]
create_clock -name clk -period $MEAS_PERIOD -waveform [list 0 [expr {$MEAS_PERIOD / 2.0}]] [get_ports clk]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}
```

The fixed version is `power/power_post_meas.tcl`, run with `power/run_power_post_meas.sh`. The original script is unchanged so the old numbers can be reproduced. Without `MEAS_PERIOD` the two versions give the same result. How to run on the server:

```bash
DB=<route.enc.dat> PNR=<pnr/out_soc...> ACT_DIR=<GLS directory with saif/> OUT=power/run_post_meas \
  PERIOD=10 MEAS_PERIOD=10 T="coremark_rv32im dhrystone_rv32im accel_bench_rv32im" \
  bash power/run_power_post_meas.sh
```

Check that `clocks_meas.rpt` in `OUT` shows a 10 ns period, and that `steps.txt` has the line `clock period set to 10 ns (MEAS_PERIOD)`.

In both `_v2_12` runs (12 Dec), `steps.txt` has the line `clock period set to 10 ns (MEAS_PERIOD)` and `clocks_meas.rpt` shows a period of 10.000 ns, propagated clock. So the fix took effect.

### 10.2 Test results

Total power (mW), slow corner. The two "before fix" columns are measurements taken before `MEAS_PERIOD` existed:

| SAIF | Testcase | `_v2_12` before fix | `_v2_12` `MEAS_PERIOD=10` | `_ctrl` before fix | `_v2_12` fixed vs. `_ctrl` |
|------|----------|--------------------:|--------------------------:|-------------------:|---------------------------:|
| Zero delay | `coremark_rv32im` | 1.041 | 1.04101 | 1.040 | +0.1% |
| Zero delay | `dhrystone_rv32im` | 0.925 | 0.92492 | 0.906 | +2.1% |
| SDF-annotated | `coremark_rv32im` | - | 1.32905 | 1.344 | −1.1% |
| SDF-annotated | `dhrystone_rv32im` | - | 1.17931 | 1.160 | +1.7% |

- The direct evidence is the two zero-delay rows: the same `_v2_12` layout and the same SAIF give the same number before and after the fix. If the hypothesis were true, the number after the fix would drop clearly.
- `_ctrl` is a different layout (V1 netlist), so the last two columns are only a cross-check. The difference is within 2% and not in a consistent direction, so there is also no sign of overcounting.
- Reason: `power.rpt` of `_v2_12` shows `Total Design annotation coverage: 31236/31390 = 99.509399%`. The five measured V2-F variants are 99.87 to 99.99%. Less than 0.5% of nets are not in the SAIF, so the SDC period has almost no effect.
- The V2 SAIF is recorded on the layout netlist itself. The SAIF of the post-layout run was recorded on the Genus netlist and then used for the layout, so it could only assign 80.7% of nets (section 9). V1 has not been re-run with `MEAS_PERIOD`, so the limitation in section 9.1 remains.
- `MEAS_PERIOD` does no harm. It is kept in all V2 measurements so that every layout has the same conditions.

### 10.3 SDF versus zero delay: the difference is glitches

`_v2_12`, `MEAS_PERIOD=10`, units mW:

| Testcase | SAIF | Leakage | Internal | Switching | Total | Energy (µJ) | EPI (pJ/instr) |
|----------|------|--------:|---------:|----------:|------:|------------:|---------------:|
| `coremark_rv32im` | **SDF-annotated** | 0.0204 | 0.6295 | 0.6791 | **1.3291** | 13.8316 | **15.0** |
| `coremark_rv32im` | Zero delay | 0.0207 | 0.5073 | 0.5130 | 1.0410 | 10.8339 | 11.7 |
| | Difference | −1% | +24% | +32% | **+27.7%** | | |
| `dhrystone_rv32im` | **SDF-annotated** | 0.0211 | 0.5625 | 0.5957 | **1.1793** | 4.4611 | **14.6** |
| `dhrystone_rv32im` | Zero delay | 0.0215 | 0.4576 | 0.4457 | 0.9249 | 3.4987 | 11.5 |
| | Difference | −2% | +23% | +34% | **+27.5%** | | |

- Both measurements use the same layout, the same program and the same number of cycles. Only the delay in simulation differs. The increase is in internal and switching power, while leakage is almost unchanged. This is the signature of glitches: the inputs of a gate arrive at different times so the output toggles extra times, which only a simulation with delays shows.
- The official V2 numbers are the SDF-annotated ones. When comparing two layouts, the same kind of SAIF must be used.
- The five V2-F variants (except `opt46`) are also measured with SDF-annotated SAIF. The table is in `docs/evaluation/ppa_results.md` section 10.2.
- Reports are in `appendix/power_soc_v2_12/` (`sdf/`, `zero_delay/`) and `appendix/v2f_survey/<variant>/power/`.
