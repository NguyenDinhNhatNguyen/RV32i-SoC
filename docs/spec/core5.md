# 5-stage core `rv32_core5` (V2)

RTL: `rtl/core5/` (`rv32_core5.v`, `rv32_btb5.v`, `rv32_ras5.v`, `rv32_hpm5.v`). Shared blocks come from `rtl/core/`
(decoder, ALU, register file, CSR, MUL/DIV, LSU). Contract: R04 (R04 takes precedence over R03).
Enable it with `CORE5=1` for every simulation and lint run. The 3-stage core `rv32_core` is unchanged.

## 1. Pipeline

| Stage | Main work |
| --- | --- |
| IF | `if_pc_q` (flop) is the IMEM address. `if_req_o = ~sleep_q`. Looks up the BTB and the return table by `if_pc_q` and selects the next PC. A grant is used only when ID accepts the packet (`id_go`). If a grant is dropped, the same PC is read again (R04 H1). |
| ID | Latches the packet `{pc, instr, err, prediction}` of the exact grant, or takes it from the 1-entry hold slot. Decode, register file read with WB → ID bypass, computes `pc + imm`. |
| EX | Forward from MEM and WB (youngest producer only), ALU, dedicated branch comparator, prediction check, redirect, load/store address and lane, MUL/DIV. |
| MEM | Issues the data request from a flop. Attaches interrupts (R04 H4). |
| WB | Waits for the response, aligns load data, writes the register file, CSR, trap, MRET, FENCE.I, WFI. |

## 2. Hazards and forwarding (R04 H2)

- Each source considers only the youngest producer: MEM if MEM writes `rd`, otherwise WB.
- If the producer in MEM is a load or a CSR instruction, the data is not available yet and EX stalls.
- If the producer in WB is a load: the data is available when the response returns without error. `LOAD_FWD = 1` uses it right in that cycle. `LOAD_FWD = 0`
  latches it into the operand register and uses it in the next cycle.
- When EX stalls, the held operand is refreshed only when the youngest producer has data.
- Exceptions that depend on operand values (misaligned jump target, misaligned load/store) are reported only after the hazard is gone (H2.8).

## 3. A redirect from EX costs 3 cycles

A jump resolved in EX in cycle t:

1. t: `ex_redirect`. The last edge of t writes the target into `if_pc_q`.
2. t + 1: IMEM receives the address from the flop. There is no combinational path from the redirect to the IMEM pin (H1), which keeps the IMEM critical path short.
3. t + 2: the synchronous-read SRAM returns the instruction, and ID latches it.
4. t + 3: ID decodes and moves the instruction to EX.
5. t + 4: the target instruction is in EX.

EX is empty at t + 1, t + 2, t + 3. A correct prediction in IF (BTB, RAS) removes all 3 cycles. A redirect from WB (trap, MRET, FENCE.I,
WFI) kills both MEM and EX, but is rare.

## 4. Branch prediction: 16-entry BTB and 4-entry RAS

- BTB `rv32_btb5`: direct-mapped, 16 entries by default for core5 (the 3-stage core stays at 8). The tag is the full PC, so a hit is exactly that instruction.
  It stores only branches and JAL. Each entry has a 2-bit counter and a `call` bit (JAL with `rd` = x1 or x5).
- A 4-entry fully-associative return table (RT) in `rv32_ras5`: PC of the return instruction (JALR pop, imm = 0) and a push bit
  (pop then push). It is written when a return resolves in EX but was not in the table at fetch time, with round-robin replacement. Returns are kept separate because in a 16-entry
  direct-mapped BTB they push branches out and make Dhrystone slower.
- The RAS has two copies. The speculative copy changes in IF when a grant is used. The architectural copy changes when an instruction resolves in EX. `ex_redirect` copies the
  architectural copy (with the instruction in EX applied) to the speculative copy. `wb_redirect` clears both. FENCE.I clears the BTB, RAS and RT.
- Call/return follow the RISC-V hint table (link = x1 or x5).
- IF: predicts a return when the PC hits the RT and the RAS is not empty, and the target is the top of the RAS. The RT compares in parallel with the BTB tag compare, and the RAS is read from flops.
  The next PC gains only one 2:1 mux.
- EX check: a return is correct when `rs1[31:2]` equals the predicted target. Branch and JAL check the direction. A misprediction redirects as before.

## 5. MEM, WB (R04 H3) and `MEM_OVERLAP`

- `MEM_OVERLAP = 0` (default, exactly R04 H3.1): MEM issues a request only when WB holds no data transaction at the start of the cycle.
- `MEM_OVERLAP = 1`: MEM may issue an additional request in the cycle in which WB receives the response of its own transaction. An error response sets `wb_redirect = 1` in the same
  cycle, so a younger instruction does not touch the bus after the bus error of an older one. There is still at most 1 outstanding transaction. `sys_bus` already accepts a new request
  in the response cycle (rule 3). Enabling it by default needs a change to H3.1 and STA results.
- `wb_commit` is used for register file writes, CSR and `minstret`. An instruction that traps does not commit.

## 6. Interrupts (R04 H4)

An interrupt attaches to the instruction in MEM when that instruction has no exception and has not yet shown a request. An instruction carrying an interrupt does not issue a request, and traps in WB
with `mepc` equal to its PC.

## 7. Performance counters (R04 H11, `ENABLE_HPM`)

- `ENABLE_HPM = 0` (default): `rv32_csr` keeps the V1 logic, and every HPM CSR is illegal.
  Checked with Yosys (02 Dec): `equiv_make` + `equiv_induct` between `rv32_csr` of `0f28ae8~1` (before HPM) and the current version
  with `ENABLE_HPM = 0`, for both `ENABLE_M = 0` and 1: 422/422 `$equiv` cells proved. The control run with `ENABLE_HPM = 1` gives
  73 cells not proved, as expected. Conformal on 03 Dec compares again on the netlist.
- `ENABLE_HPM = 1`: `rv32_csr` adds `mcountinhibit` (0x320, bit 0 CY, bit 2 IR, bits 3 to 6). The 64-bit counters are in
  `rv32_hpm5`, which listens to the same CSR write port, so the `rv32_csr` ports do not change and the 3-stage core needs no extra connection.

| Counter | Event |
| --- | --- |
| `mhpmcounter3` | Cycles stalled by memory (WB waits for a response, MEM waits for `ready` or is blocked by H3.1) |
| `mhpmcounter4` | Each `ex_redirect`, once per instruction |
| `mhpmcounter5` | Cycles stalled by MUL/DIV or by waiting for operands in EX |
| `mhpmcounter6` | WFI sleep cycles |

- HPM3, 5, 6 are mutually exclusive with priority WFI, memory, MUL/DIV. Nothing is counted in a `wb_redirect` cycle.
- `mhpmevent3–6` read 3 to 6, writes are dropped. `hpmcounter3–6` (0xC03…) are read-only.
- A CSR write wins over an increment in the same cycle (if either half is written, the whole counter does not increment in that cycle, like `mcycle`).

## 8. Parameters

| Parameter | core5 default | Meaning |
| --- | --- | --- |
| `ENABLE_M` | 0 | RV32M |
| `ENABLE_WFI_SLEEP` | 1 | WFI sleeps until an interrupt is pending |
| `ENABLE_BTB` | 1 (`RV5_ENABLE_BTB_DEFAULT`, if not set it takes `RV_ENABLE_BTB_DEFAULT`) | 1 has a BTB. 0 or 2 means no prediction |
| `BTB_ENTRIES` | 16 | A Makefile `BTB_N` other than 8 applies to core5. To get 8: `-DRV5_BTB_ENTRIES_DEFAULT=8` |
| `ENABLE_RAS` | 1 | RAS and return table. Needs the BTB. Turn off: `-DRV5_ENABLE_RAS_DEFAULT=0` |
| `LOAD_FWD` | 1 | Forward load data WB → EX in the response cycle |
| `MEM_OVERLAP` | 0 | Section 5. Turn on: `-DRV5_MEM_OVERLAP_DEFAULT=1` |
| `ENABLE_HPM` | 0 | Section 7. Turn on: `-DRV5_ENABLE_HPM_DEFAULT=1` |
| `RESET_PC` | `0x0001_0000` | Boot ROM. `tb_core` overrides it to the start of IMEM |

Set the `RV5_*` macros with the variable `CORE5_DEFS` (section 11). The Makefile writes `CORE5_DEFS` to `tb/core/out/btb.cfg`, so changing the value
rebuilds the `.vvp` files automatically.

## 9. Cycle counts

`make bench-core`, `tb_core` with 1-cycle IMEM and DMEM, using the benchmark's internal measurement window (the `BENCH ...: cycles` line).
Cycles (CPI), rv32im:

| Configuration | CoreMark | Dhrystone |
| --- | --- | --- |
| 3-stage core, BTB 8 | 1007398 (1.072) | 315528 (1.141) |
| core5, BTB 16, no RAS | 1176189 (1.251) | 388559 (1.405) |
| core5 default (BTB 16 + RAS) | 1160547 (1.235) | 384059 (1.389) |
| core5 default + `MEM_OVERLAP = 1` | 1106108 (1.177) | 359059 (1.298) |

The 5-stage core aims at a higher frequency. A real performance comparison must be multiplied by the F_max of each core (R04 H13).

## 10. Tests and run commands

| Command | Content |
| --- | --- |
| `make lint-core CORE5=1` | Verilator `-Wall` for core5 and each block, 0 warnings |
| `make isa-core CORE5=1` | riscv-tests, 4 M/W configurations, nominal and 3 stall modes |
| `make fw-core CORE5=1` | asm tests in `fw/tests/asm` |
| `make fw-core CORE5=1 BTB=0` | No branch prediction |
| `make fw-soc CORE5=1`, `make fw-bus CORE5=1`, `make sim-boot CORE5=1` | SoC, bus, boot ROM |
| `make bench-core CORE5=1` | CoreMark, Dhrystone rv32i and rv32im |

The asm tests are written for core5 and run on both cores:

- `c5_ctrl`: control flow, exceptions, fetch errors, FENCE.I, ECALL.
- `c5_fwd`: forward, hazards, fields that are not sources (H2.6).
- `c5_ras`: nested call/return, RAS full and empty, wrong target, trap/IRQ/FENCE.I/WFI between call and return, x5, wrong branch, alias.
- `c5_prec`: H2.8 in both directions, WB → ID bypass, grant while ID stalls and then redirect, `minstret` counting only commits, interrupt timing.
- `c5_hpm`: HPM CSRs illegal when off. When on: correct counting, inhibit, carry into the high half, read-only CSRs, comparing HPM6 with the sleep counter
  of `tb_core`.

## 11. Configuration parameters for synthesis

After the RTL is frozen, every adjustment based on Genus results changes only macros, not the RTL. The default keeps exactly the logic of `15d538c`.
A single variable `CORE5_DEFS` (a list of `NAME=VALUE` separated by spaces) is shared by the Makefile (simulation, lint) and
`syn/scripts/synth_soc.tcl` (Genus). The older `CORE5_OVERLAP=1` of `synth_soc.tcl` still works.

| Macro | Default | Valid values | PPA effect (Dhrystone rv32im, default 384059 cycles) |
| --- | --- | --- | --- |
| `RV5_LOAD_FWD_DEFAULT` | 1 | 0, 1 | 0: removes the path SRAM Q → byte align → forward mux → ALU, adds 1 cycle after a load that is used immediately. 398059 (+3.6%) |
| `RV5_ENABLE_BTB_DEFAULT` | Takes `RV_ENABLE_BTB_DEFAULT` (1, changed by `BTB=` of the Makefile) | 0, 1 (2 is treated as 0) | 0: removes the BTB, RAS and RT (about 1340 flops). 468035 (+21.9%) |
| `RV5_BTB_ENTRIES_DEFAULT` | 16 | Power of 2, from 2 (8 and 16 have been run). Takes effect only when `BTB_N` = 8 (default) | 8: saves 472 BTB flops. 393035 (+2.3%) |
| `RV5_ENABLE_RAS_DEFAULT` | 1 | 0, 1 (needs the BTB) | 0: saves the RAS and RT (about 380 flops) and one 2:1 mux at the next PC. 388559 (+1.2%) |
| `RV5_MEM_OVERLAP_DEFAULT` | 0 | 0, 1 | 1: the request depends on `d_rsp_valid_i` in the same cycle, with a longer path to the bus. 359059 (−6.5%) |
| `RV5_ENABLE_HPM_DEFAULT` | 0 | 0, 1 | 1: adds 4 64-bit counters (256 flops) and `mcountinhibit` (bits 0, 2 in `rv32_csr`, bits 3 to 6 in `rv32_hpm5`). The cycle count does not change. 384059 |

How the values are passed:

- Makefile: `CORE5=1` adds `-DCORE5` and `$(addprefix -D,$(CORE5_DEFS))` to `IVERILOG` and `VERILATOR`.
- `synth_soc.tcl`: when `CORE5=1`, `read_hdl -define` receives `CORE5`, `RV5_MEM_OVERLAP_DEFAULT=1` if `CORE5_OVERLAP=1`, and
  each entry of `CORE5_DEFS`. The Genus log prints the line `SYN: rv32_core5 defines ...` for checking.
- `soc_top` passes only `ENABLE_M` and `ENABLE_WFI_SLEEP` to the core, and the other parameters take their defaults from the macros.

Example commands:

```sh
make isa-core fw-core fw-soc CORE5=1 CORE5_DEFS="RV5_LOAD_FWD_DEFAULT=0 RV5_BTB_ENTRIES_DEFAULT=8"
make bench-core CORE5=1 CORE5_DEFS="RV5_MEM_OVERLAP_DEFAULT=1"
CORE5=1 CORE5_DEFS="RV5_LOAD_FWD_DEFAULT=0" PERIODS="6.667 5.5" make synth-soc-sweep     # server
CORE5=1 CORE5_DEFS="RV5_ENABLE_RAS_DEFAULT=0" SYN_OUT=syn/out_soc_ras0 make synth-soc     # server
```

LEC of RTL against the netlist must read the RTL with the same defines as used in synthesis.

## 12. Flip-flop based memories

The only macro is `sram_2k_macro`: 1024 × 32 bit, 1 port, 1-cycle read latency (Q appears at the next clock edge), whole-word writes (no
byte mask). The small memories below use flip-flops because they do not fit this macro:

| Memory | Size | Bits | Why `sram_2k_macro` is not used |
| --- | --- | --- | --- |
| Register file `rv32_regfile` | 31 × 32 (x0 tied to 0) | 992 | Needs 2 read ports and 1 write port per cycle, with a combinational read in ID/EX |
| BTB `rv32_btb5` (core5) | 16 × 60 (valid, tag 26, target 30, counter 2, call) | 960 | Combinational lookup from `if_pc_q` in the same cycle, with parallel update from EX |
| BTB `rv32_btb` (3-stage core) | 8 × 60 (valid, tag 27, target 30, counter 2) | 480 | Same as above |
| RAS `rv32_ras5` | 2 copies × 4 × 30, pointer and count | 250 | Reads the top from flops, copies the whole architectural copy to the speculative copy in 1 cycle |
| Return table (RT) `rv32_ras5` | 4 × 32 (valid, push, PC 30), pointer 2 | 130 | Compares all 4 entries in parallel (fully-associative) |
| HPM `rv32_hpm5` (when `ENABLE_HPM = 1`) | 4 × 64, bits 3 to 6 of `mcountinhibit` | 260 (256 + 4) | Each counter increments independently every cycle |
| `uart_fifo` (TX and RX) | 2 × 8 × 8 | 128 | Too small, with read and write in the same cycle. Cells are not reset (read when not empty) |

Each block above is smaller than 1 Kbit, while one macro is 32 Kbit and about 80 µm wide, so using the macro would waste more than 95% of its capacity,
add 1 cycle of latency to the prediction or forward path, and leave no room in the macro row of the floorplan.

Structural check on 02 Dec (Yosys `proc; flatten` on `soc_top`, 3-stage core and default core5): 0 latches, `check` reports 0 problems
(no combinational loops, no multiple drivers). The only flops without reset are the memory cells of the two `uart_fifo` instances. There is no
`initial`, `$display` or `$readmem` in `rtl/`.
