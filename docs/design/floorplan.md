# Die estimate, macro placement, pin plan, power plan

Estimated on 25 Oct on the home machine, updated on 31 Oct with the real Genus numbers of `soc_top`. Matching script: `pnr/scripts/soc_floorplan.tcl`, called by `make pnr-soc`.

## 1. Standard-cell area

`soc_top` was synthesized with Yosys using the open Nangate45 library (same script `syn/yosys/synth_nangate.tcl`), with the 8 SRAM macros as black boxes. The result is converted to GPDK45 with the ratio of the accelerator, the only block that already has real Genus numbers.

| Block | Nangate45 (Yosys) | GPDK45 (Genus) |
| --- | --- | --- |
| `accel_wrapper` | 17,906 µm² | 14,665 µm² (21 Oct, `appendix/synth_accel/cg1`) |
| `soc_top`, without macros | 51,714 µm² | ≈ 42,400 µm² (scaled by 0.82) |

Real Genus numbers (the `area.rpt` report gives a total that includes all 8 macros, 8,000 µm² each):

| Netlist | Total | Minus 8 macros |
| --- | --- | --- |
| `appendix/synth_soc` (29 Oct) | 116,757 µm² | 52,757 µm² |
| `appendix/synth_soc_keepflop` (30 Oct, all flops kept for LEC) | 117,408 µm² | **53,408 µm²** |

**53,408 µm²** is used to choose the floorplan. Areas of later runs are in `docs/implementation/timing_results.md`.

Note: Yosys in the project Docker image does not accept `abc -fast` in `syn/yosys/synth_nangate.tcl`. This run used a copy without `-fast`.

## 2. Die size

Inputs: 8 `sram_2k_macro` macros of 80 × 100 µm (IMEM 16 KB = 4 macros, DMEM 16 KB = 4 macros, `BANK_W=2` in `rtl/bus/soc_map.vh`), 5 µm halo, 15 µm reserved for the power ring.

| Scenario | Core | Die |
| --- | --- | --- |
| Estimate of 25 Oct: 51,714 µm², 70% utilization | 391 × 392 µm | 421 × 422 µm = 0.178 mm² |
| 31 Oct: 53,408 µm², 70% utilization | 394 × 395 µm | 424 × 425 µm = 0.180 mm² |
| 07 Nov: 55,700 µm² (with SPI, PWM), 70% utilization | 397 × 400 µm | 427 × 430 µm = 0.184 mm² |
| 07 Nov: 58,000 µm² (with SPI, PWM, DMA), 70% utilization | 402 × 404 µm | 432 × 434 µm = 0.187 mm² |
| **Chosen (10 Nov):** 59,400 µm² (with SPI, PWM, DMA, I2C), 70% utilization | **405 × 405 µm** | **435 × 435 µm = 0.189 mm²** |

Command: `python3 pnr/scripts/estimate_die.py --std-area 59400 --macro 80x100 --util 0.70`, repeating `--macro 80x100` 8 times.

59,400 µm² = 53,900 µm² (Genus 31 Oct, reset with buffer, `docs/implementation/timing_results.md`) plus about 1,800 µm² for SPI and PWM added on 07 Nov, plus about 2,300 µm² for DMA enabled by default on the same day (the `dma_apb` block on Genus 29 Oct is 2,318.8 µm², `appendix/synth_blocks`). On 10 Nov, about 500 µm² were added for the 2-master arbiter of `sys_bus` and 850 µm² for I2C (Yosys Nangate45 gives 195 and 726 µm², scaled for GPDK45). The SPI and PWM numbers come from Yosys Nangate45 (526 and 1,092 µm²), scaled by the GPDK45/Nangate45 ratio of `uart_apb` (2,166 / 1,954). When a new Genus area is available, compare again. `pd_checks.rpt` also prints the real utilization after PnR.

`--std-area` takes only the standard-cell area, the script adds the macros and halo itself. The PnR run of 29 Oct used a core of 524 × 523 µm because the total of 116,757 µm² (macros included) was entered, so the macros were counted twice and the core was 1.76 times larger than needed.

## 3. Macro placement

```text
        top edge
  ┌──────────────────────────┐
  │ IMEM0 IMEM1 IMEM2 IMEM3  │  4 × (80 + 10) = 360 µm < 405 µm
  │                          │
 left   logic (core, bus,    right
 clk,    peripherals, accel)  gpio_o
 rst_n,                       gpio_oe
 uart,                        (64 pins)
 gpio_i  band height ≈ 170 µm
  │                          │
  │ DMEM0 DMEM1 DMEM2 DMEM3  │
  └──────────────────────────┘
        bottom edge
```

- Each row of 4 macros is placed edge to edge and fixed before placement. The signal pins of the macros must face the logic band. `soc_floorplan.tcl` reads the LEF in Innovus to find out whether the pins are on the top or bottom edge, then picks `R0` or `MX` for each row and prints the result in the log (line `PD-02: macro signal pins ...`).
- The gap between 2 adjacent macros is 10 µm (2 halos).
- The standard-cell rows under the macros are cut (`cutRow`).

## 4. Pin plan

| Edge | Pins | Pin count | Length needed (4 µm pitch) |
| --- | --- | --- | --- |
| Left | `clk`, `rst_n`, `uart_rx`, `uart_tx`, `spi_sclk`, `spi_mosi`, `spi_miso`, `spi_cs_n`, `pwm_o`, `i2c_scl_i`, `i2c_scl_oe`, `i2c_sda_i`, `i2c_sda_oe`, `gpio_i[31:0]` | 45 | 180 µm |
| Right | `gpio_o[31:0]`, `gpio_oe[31:0]` | 64 | 256 µm |

109 pins in total (5 SPI and PWM pins added on 07 Nov, 4 I2C pins on 10 Nov). The top and bottom edges carry no pins because the macros are there. Both vertical edges are 405 µm long, which is enough room.

## 5. Power plan

- Core ring on Metal7/Metal8, stripes on Metal7 (horizontal) and Metal8 (vertical) spaced 30 µm apart, as in the earlier accelerator run (already working on Innovus 21.1).
- A ring around each macro, then `sroute -connect {blockPin}` connects the macro power pins. The layers of the macro ring (default Metal5/Metal6) are re-chosen from the layers of the VDD/VSS pins in the `macro_info.sh` output.

## 6. Results

The run of 29 Oct (`make pnr-accel` temporarily modified for `soc_top`) placed and routed `soc_top` with 8 macros, but `run_all.tcl` did not yet call this script, so Innovus placed the macros itself. Fixed on 31 Oct:

- `make pnr-soc` runs `run_all.tcl` with `TOP=soc_top` and calls `soc_floorplan.tcl`. `make pnr-accel` still runs as before.
- Core of 394 × 395 µm instead of 524 × 523 µm (widened on 07 Nov to 397 × 400 µm for SPI and PWM, then to 402 × 404 µm when DMA was enabled, and to 405 × 405 µm on 10 Nov with I2C).
- `CLKBUFX2` is forbidden right after `init_design`. In the run of 29 Oct it was forbidden only before CTS, so placement optimization inserted 1220 of these cells as data buffers.

PnR results from 12 Nov are in `docs/implementation/place_and_route.md`, sections 4 and 5.
