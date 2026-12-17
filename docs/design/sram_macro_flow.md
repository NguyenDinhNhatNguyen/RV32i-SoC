# SRAM macro through each flow step

This document gathers what is known about `sram_2k_macro`, what must be done with the macro in each tool, and the points that still need to be checked or clarified.

## 1. Known facts (21 Oct)

| Parameter | Value |
| --- | --- |
| Name | `sram_2k_macro` |
| Organization | 1024 words × 32 bits = 4 KB, 1 read/write port |
| Size | 80 × 100 µm |
| Pins | `CLK`, `CEN` (active low), `WEN` (active low), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Byte write | Not available |
| Files on the server | `~/PDK_GPDK45/lef/sram_2k_macro.lef`, `lib/sram_2k_macro.lib`, `lib/sram_2k_macro.v` |
| Not available | GDS, CDL/SPICE files. Confirmed on 22 Oct as not needed (section 3.7) |
| Corner of the `.lib` | Only 1 file, typical corner (1.0 V, 25 °C), no fast or slow version (read on the server 29 Oct) |

## 2. Check on the server (completed 30 Oct)

`scripts/macro_info.sh` was run on the server on 29 Oct and 30 Oct, output in `appendix/macro_check/`. The macro orientation is read from the LEF automatically by `pnr/scripts/soc_floorplan.tcl` (31 Oct), and the Innovus log prints the VDD/VSS pin layer.

## 3. The macro in each step

### 3.1 RTL and simulation

- The SRAM wrapper converts the bus interface (`docs/spec/core.md` section 5.1) to macro pins: inverts `CEN`, `WEN` (active low), and slices the word address `A[9:0]`.
- There is no byte write: `SB`, `SH` must read, modify, write (SoC spec section 7.3).
- Several macros for one region (for example 16 KB = 4 macros): the upper address bits select the macro, and only the selected macro has `CEN=0`. The `Q` select mux must use the select bits **latched in the previous cycle**, because `Q` appears in the next cycle.
- `tb/models/sram_2k_macro.v` is an in-house model with the **exact name and pins** of the real macro, used for `tb_core_bus`, `tb_soc`, `tb_boot` and the memory unit tests. On the server it is replaced by the real model. `tb/models/sram_1rw_model.v` (depth 4096, active-high `ce`/`we`, with byte enable) is used only for `tb_core`.

### 3.2 Genus

- Read the macro `.lib` together with the cell library: `read_libs {slow_vdd1v0_basiccells.lib sram_2k_macro.lib}`. The macro is a black box with timing, and Genus does not synthesize inside it.
- `check_design -unresolved` must be 0. If it reports `sram_2k_macro` unresolved, the macro `.lib` was not read.
- The critical path is expected to start at `CLK→Q` of the SRAM (`docs/spec/core.md` section 4.5). Check that `report_timing` has a path starting from the `Q` pin of the macro.

### 3.3 LEC

- The macro is a black box in both golden and revised. Read the macro `.lib` (or declare `add black box`) so Conformal does not try to compare inside it.
- Check that the black box pins are connected the same way on both sides.

### 3.4 GLS

- Runs only on the server: compile the netlist with the real `sram_2k_macro.v` and the cell library `.v`.

### 3.5 Innovus

- LEF order: tech LEF, cell LEF, then macro LEF (variable `SRAM_LEF` in `pnr/scripts/config.tcl`).
- Place the macro **before** placement and fix it: `placeInstance <inst> x y <orientation> -fixed`.
  - Close to the core edge or corner, pins facing inward where the logic is.
  - Leave a gap between two macros wide enough for routing, or abut them completely. A narrow gap causes routing congestion.
- A halo around the macro keeps cells from being placed next to the pins: `addHaloToBlock 5 5 5 5 <inst>` (`estimate_die.py` already counts 5 µm).
- The standard cell rows are cut under the macro (check with `checkPlace` and look at the floorplan).
- Power: connect the VDD/VSS pins of the macro with `sroute -connect {blockPin}`. If the macro power pins are on a low layer or are a separate ring, add a ring around the macro: `addRing -type block_rings`.
- Routing: signal wires cross the macro only on layers without OBS.

### 3.6 STA

- Use the macro `.lib` for both setup and hold. This file has only the typical corner (section 1), so both views share it, and the report states that paths through the macro are slightly optimistic (`docs/implementation/timing_results.md` section 1).

### 3.7 Final checks and file export

- Confirmed on 22 Oct: the project does not go to fabrication, only a complete PD flow as usual is needed. The GDS and CDL of the macro are not needed.
- Final checks are done in Innovus: `verify_drc`, `verifyConnectivity`, `verifyProcessAntenna`, timing after route. The macro is checked from the LEF (pins, OBS), with no need for its internal geometry.
- `streamOut` still runs, and the GDS contains only what Innovus draws, with the macro area left empty. State this clearly in the report.

## 4. Open questions

Resolved (22 Oct): the GDS and CDL of the macro are not needed, only a complete PD flow.

Still open:

1. The macro has only a typical-corner `.lib` (checked 29 Oct). How is hold computed for paths through the macro, are there slow and fast versions?
2. Does the name "2k" mean 2 KB or 2K words? The `.v` file shows 1024 words × 32 bits = 4 KB.
3. How many macros may be used in one design (SoC spec section 7.2 proposes 8 macros for 32 KB)?

## 5. Trial on a small block first

Genus for `sram_wrap` with 1 macro was run on 29 Oct (`make synth-block B=sram_wrap1`, `docs/implementation/timing_results.md` section 3). LEC and a separate Innovus run for 1 macro were not done, because the whole `soc_top` with 8 macros has gone through PnR since 12 Nov (`docs/implementation/place_and_route.md`).

## 6. Macro timing constraints versus frequency (02 Dec)

Numbers are taken from `sram_2k_macro.lib` on the server (`~/PDK_GPDK45/lib/`, typical corner only, read on 02 Dec). The tables in the file are constants, independent of slew or load, so every path through the macro is more optimistic than reality at the slow corner.

| Parameter | Value |
| --- | --- |
| Access time `CLK` to `Q` | 1.20 ns |
| Setup before the clock edge | `CEN`, `WEN` 0.40 ns, `A` 0.35 ns, `D` 0.30 ns |
| Hold after the clock edge | 0.20 ns, every input pin |
| Minimum pulse width | 0.45 ns (the file notes "Fmax about 1 GHz") |

The macro by itself does not limit the frequency, because the minimum period from the pulse width is only 0.9 ns. It takes a fixed part of the period: `Q` takes 1.20 ns, which is 18% at 150 MHz, 24% at 200 MHz and 30% at 250 MHz.

### Why the 3-stage core misses 4.5 ns

The critical path at 4.5 ns runs from the IMEM macro, through the ALU and branch compare, to the `CEN` pin of the IMEM macro itself (`docs/implementation/timing_results.md` section 4, WNS -0.208 ns). The total time is 1.20 ns (`Q`) plus the logic in between plus 0.40 ns (`CEN` setup). The minimum period is about 4.7 ns, which is about 212 MHz, with about 3.1 ns of logic in between. This is a rough estimate that ignores skew and wire length. The IMEM address of the 3-stage core depends combinationally on the branch result, so the macro sits at both ends of one long path.

### How the 5-stage core avoids this path

`rv32_core5` has no combinational path from the redirect to the IMEM pins (contract H1, `spec/core5.md` section 3). The instruction goes from `Q` of the macro straight into the ID flop, and the address is issued from the flop `if_pc_q`. The paths through the macro are `Q` plus flop setup, and flop plus macro setup, both short. The critical path moves inside the core (ALU, forward, multiplier), and a new synthesis will show the real frequency.

### Limits of the data

- The macro has only one typical corner, so there are no slow and fast numbers for paths through the macro.
- The 0.20 ns hold at every macro input pin is the source of more than a thousand hold violations before CTS in V1 (`docs/implementation/place_and_route.md` section 1). The clock tree skew (131 ps in the final layout) subtracts directly from these 0.30 to 0.40 ns margins.
- The ninth macro of the second core (`u_core1_imem`) uses the same macro and adds no new constraint (`spec/v2_map.md` section 6).
