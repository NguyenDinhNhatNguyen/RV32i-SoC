# Chapter X. RV32I Core (`rv32_core`)

**Draft.** Every number cites its source file in the repo. The official core numbers come from Genus, Conformal and Xcelium at the university (`appendix/core_signoff/`).

Citation conventions:

- "Dx" is a decision in `docs/design/core_decisions.md`.
- "section x.y" is a section in `docs/spec/core.md`.
- D-041 and `docs/design/branch_prediction.md` are merged into main, default `ENABLE_BTB=1`, and the team decided to enable it on 07/11. Section X.8 cites numbers from there.

## X.1 Goals and ISA

Goals:

- A core that follows the RISC-V standard, with official compliance evidence (riscv-arch-test against Spike).
- Low CPI at the frequency the assignment requires (50 MHz, 20 ns period in the SDC).
- Reach GDS with the course Cadence flow. Verilog-2005 RTL, no latches, asynchronous active-low reset `rst_n`.
- Support power measurement while waiting for an interrupt (WFI really sleeps so that Genus can gate the clock).

ISA (sections 4.1, 4.7):

- RV32I, Zicsr, Zicntr, Zifencei. Machine mode only.
- RV32M when the parameter `ENABLE_M=1`.
- FENCE is a NOP. WFI puts the core to sleep when `ENABLE_WFI_SLEEP=1` and is a NOP when it is 0.
- Misaligned loads, stores and jumps raise an exception and are not handled in hardware.
- M-mode CSRs: mstatus, misa, mie, mip, mtvec (direct), mepc, mcause, mtval, mscratch, mcycle(h), minstret(h), the read-only aliases cycle, time, instret, and the ID group.

Core ports (section 4.10): the instruction fetch port `if_*` (synchronous read from IMEM or boot ROM), the valid/ready data bus `d_req_*`, `d_rsp_*`, 3 level interrupt lines, `mtime_i[63:0]`, `core_sleep_o`. Parameters `ENABLE_M`, `ENABLE_WFI_SLEEP`, `RESET_PC` (default 0x0001_0000, boot ROM). Also `ENABLE_BTB` (default 1) and `BTB_ENTRIES` (default 8), see section X.8.

The V2 version (RV32IM, two cores and optional blocks): see section X.11.

## X.2 3-stage microarchitecture

![rv32_core microarchitecture](../figures/core_microarch.svg)

*Figure X.1. Microarchitecture of `rv32_core`. The figure is generated from `docs/figures/core_microarch.py` (D-034).*

| Stage | Main job |
| --- | --- |
| IF | `if_pc_q` is a flop, driven straight to the IMEM address pin. Selects the next PC |
| EX | Takes the instruction straight from the IMEM output. Decode, regfile read, forward, ALU, branch compare, address calculation and misalignment check, issues the data bus request, M-unit |
| WB | Takes the read data, aligns and sign-extends it, writes the regfile, executes CSR, handles trap, MRET, FENCE.I, WFI |

Source: section 4.2.

Key points:

- **No IF/EX instruction register.** The SRAM has a synchronous read, so the IMEM output itself acts as the stage register. On a stall, the instruction is latched into `ex_instr_hold_q` (section 4.3, D-014).
- **WB → EX forward** for every rd write result, including load data taken straight from the bus after alignment. There is no load-use stall (section 4.5).
- **Redirect:** branch, JAL, JALR are decided in EX, with a 1-cycle penalty. Trap, MRET, FENCE.I, WFI redirect from WB, with a 2-cycle penalty (section 4.4, D-023).
- **Stall:** `pipe_stall = wb_wait | ex_wait`, holds IF and EX when the bus is slow or the M-unit is not done (D-014).
- **RV32M:** multiply takes 2 cycles (EX stalls 1), divide is restoring with 1 bit per cycle (EX stalls 33) (section 4.9, D-031).

## X.3 Key decisions

The 10 decisions with the most impact on CPI, timing and correctness. The full list is in `docs/design/core_decisions.md`.

| # | Decision | Reason | Rejected alternatives |
| --- | --- | --- | --- |
| 1 | **3 stages, no IF/EX register** (D-014, section 4.3) | Use the synchronous-read SRAM as the stage register. Branch penalty is only 1 cycle. The IMEM address comes from a flop, so the address path is short | Add an IF/EX stage (adds 1 cycle of branch penalty). Replay the PC on a stall (IMEM address would come combinationally from `ready`) |
| 2 | **Forward load data straight from the bus, no load-use stall** (section 4.5, D-014) | Lower CPI. 50 MHz leaves enough time for the load alignment and the forward mux | Stall 1 cycle after a load |
| 3 | **The ALU is shared for address and jump target, with a separate branch comparator** (D-007) | Saves one adder. The compare runs in parallel with the target add, not in series | Use ALU SUB to compare and then add a target adder (zero-detect lengthens the critical path) |
| 4 | **Regfile made of flops, separate enable per register, no internal bypass** (D-011) | Deterministic reset for GLS. Genus gates the clock by group. The bypass already exists in the forward network | Regfile in SRAM or latches (needs a macro, cannot be reset) |
| 5 | **valid/ready bus, `d_req_valid_o` does not depend on `ready`** (D-015, section 5.1) | Follows bus rule 5. Allows a new request in the same cycle the response is accepted, so back-to-back loads run every cycle | req/gnt bus where `valid` depends on `gnt` |
| 6 | **Exception flagged in EX, handled in WB, CSR check in EX** (D-016, D-021) | One common exception path. WB adds no trap source, so `d_req_valid_o` does not depend on CSR decode | Check CSR in WB (lengthens `wb_redirect` → `d_req_valid_o`) |
| 7 | **Precise exception: the redirect from WB combinationally blocks the EX bus request** (D-023, section 4.8) | The instruction after the trapping instruction does not write memory. Does not violate bus rule 1, because EX has no pending request at that time | Let the instruction after the trap run and then recover (not possible for stores) |
| 8 | **Interrupt taken in EX, forward MIE and mie from WB, do not interrupt a request in wait state** (D-024, D-038) | Enabling or disabling interrupts takes effect exactly from the next instruction. Keeps bus rule 1 | Latch the interrupt decision into a flop (1 cycle late). Take the interrupt in WB (loses precision for stores). Block interrupts while WB writes mstatus (first version, caused the bug in section X.4) |
| 9 | **WFI really sleeps by turning off the enable** (D-025, section 4.11) | `if_req_o = 0` from a flop, every pipeline flop holds so that Genus can gate the clock. Supports the polling versus WFI power comparison | WFI as a NOP (still supported when `ENABLE_WFI_SLEEP=0`) |
| 10 | **2-cycle multiply with an intermediate register, 1-bit-per-cycle divide** (D-031) | Each cycle has only half of the multiplier, no multicycle path needed in the SDC. Simple divide, enough for 50 MHz | Single-cycle 33 × 33 multiply (needs a multicycle path). Radix-4 divide (costs a quotient selection table) |

Two smaller decisions worth mentioning in the report:

- **D-035:** mtval of EBREAK = PC, to match Spike in riscv-arch-test (`docs/verification/riscof.md`).
- **D-037:** the upper half of `mcycle` and `minstret` has its own enable, so about 58 flops receive the clock less often each cycle (hand estimate, `docs/timing_core.md`).
- **D-038:** forward MIE and mie for the interrupt check, replacing the interrupt blocking rule of decision 8. See section X.4.

## X.4 Interrupts and WFI

### Interrupt acceptance rule

The core has 3 level interrupt lines: MEI (from the interrupt controller IRQC, which collects UART, accelerator, DMA), MTI (`mtime >= mtimecmp` of the Timer), MSI (the MSIP bit of the Timer) (`rtl/bus/soc_top.v`). The interrupt is taken in EX, without waiting for WB (section 4.8, D-024).

- **Condition:** `mstatus.MIE = 1` and `(mip & mie) != 0`. Priority MEI > MSI > MTI. The interrupt code is latched when the instruction leaves EX, because the interrupt line can drop before the instruction reaches WB.
- **Interrupted instruction:** a valid instruction in EX is marked "interrupted". It does not execute and does not issue a bus request. When it reaches WB it takes the trap with mepc = its own PC, so after MRET this instruction runs again from the start.
- **No interrupt is taken** while WB is redirecting (the instruction in EX will be flushed), and while the instruction in EX has a bus request waiting for `ready`. Bus rule 1 forces the master to hold a request that has already appeared, so that instruction must finish first (`ex_req_wait_q`, D-024).
- **A running divide is still interrupted** and runs again after MRET. This way the interrupt latency does not add 33 cycles (D-032).
- **Enabling and disabling interrupts takes effect on the very next instruction.** While WB is writing mstatus or mie, EX uses the 4 bits MIE, MSIE, MTIE, MEIE as they are after that write (forwarded from WB, D-038). After `csrci mstatus, MIE` the next instruction is not interrupted. After `csrsi mstatus, MIE` the next instruction is interrupted if an interrupt is pending.

### Forward MIE (D-038) and the `accel_bench` story

The first version (D-024) did not forward but fully blocked interrupts while WB was writing mstatus or mie (`wb_irq_block`). So disabling interrupts was still correct on the next instruction. Enabling interrupts was one instruction late. The Privileged spec allows a late interrupt, and the `irq` and `wfi` tests all PASS.

The bug only showed up when running the accelerator benchmark that uses interrupts (`fw/bench/accel_bench.c`, EVA-01). The firmware waits for an interrupt with a race-free loop, the standard embedded software pattern:

```text
loop: csrc mstatus, MIE     # disable interrupts
      check irq_done         # the handler sets the flag
      wfi                   # sleep, wake up on a pending interrupt even if MIE = 0
      csrs mstatus, MIE     # enable interrupts, the interrupt must be taken here
      j loop
```

This loop never enters the handler. The instruction right after `csrs mstatus` is the `csrc mstatus` of the next iteration, and that instruction cannot be interrupted because of `wb_irq_block`. So MIE is 1 for exactly one instruction that cannot be interrupted. The handler never runs, `irq_done` never becomes 1, so the `irq` version of the benchmark hangs in the wait loop. The `poll` version does not use interrupts, so it still ran correctly.

How it was handled:

- As a first step the bug was worked around with a `nop` after `csrs mstatus` in `accel_bench.c`. This is easy to forget and standard software does not do it (for example the operating system's `local_irq_enable` followed by an immediate disable).
- Fix the RTL (D-038): remove `wb_irq_block`. `rv32_csr` computes the 4 interrupt enable bits after the write from `wb_result_q` and the instruction code in WB, from flops only, not through the `rdata_o` mux. A CSR instruction that has reached WB is sure to complete (an illegal CSR instruction is flagged from EX), so using the new value early is safe.
- Write the test `fw/tests/asm/wfi_pending.S` that reproduces the bug. The test FAILs on the old RTL (W1 sleeps 1 extra cycle in test 2, W0 and W1 give a wrong mepc in test 8) and PASSes after the fix. The workaround `nop` is removed from `accel_bench.c`.
- Timing cost (home flow): ENABLE_M=0 2.856 ns (was 2.855), ENABLE_M=1 3.113 ns (was 3.007, +3.5%, close to the ±3% noise level of abc). The critical path of ENABLE_M=1 is still in the multiplier, not through the forward logic (D-038).

Lesson: unit tests and assembly tests only check what the author thought of. Running a real program that uses interrupts in the standard pattern is what exposed this gap.

### WFI (`ENABLE_WFI_SLEEP=1`)

- WFI is handled in WB as a serializing instruction: it flushes the instruction in EX, next PC = PC(WFI)+4, and sets `sleep_q` (section 4.11, D-025).
- While sleeping: `if_req_o = 0` from the flop `sleep_q`, and every pipeline flop, the regfile and the M-unit hold by turning off the enable, so that Genus can gate the clock. `mcycle` and `mtime` keep running. `core_sleep_o` reports to the SoC.
- **Wake up when `(mip & mie) != 0`**, without looking at mstatus.MIE, as the spec says. With MIE=1 the interrupt is taken on the next instruction with mepc = PC(WFI)+4. With MIE=0 execution continues with the instruction after WFI. The wait loop above uses exactly this MIE=0 case.
- **An interrupt that is already pending means no sleep** (D-038). If `(mip & mie) != 0` when WFI is in WB, then WFI only redirects to PC+4, with 0 sleep cycles. If MIE=1 and the interrupt is already pending while WFI is still in EX, then WFI itself is interrupted, mepc = PC(WFI).
- `ENABLE_WFI_SLEEP=0`: WFI is a NOP. Both configurations run the same tests `wfi`, `wfi_pending`, `irq`.
- Numbers (test `wfi`, nominal): with W1 the core sleeps 801 of 1003 cycles and runs only 177 instructions. With W0 the same test runs 625 instructions in 954 cycles (`docs/verification/regression.md`). The polling versus WFI power was measured on the whole chip in `docs/evaluation/accelerator_energy.md`: the WFI version is about 4% lower.

## X.5 UART bootloader (D-039, D-040)

The 1 KB boot ROM (256 words) at 0x0001_0000 is the reset vector of the core. The bootloader in ROM receives a program over UART, writes each segment into IMEM or DMEM through the data port, and then jumps to the entry. `soc_top` needs no change, because IMEM is writable from the data port (`docs/design/boot_rom_and_loader.md`).

![Bootloader state diagram](../figures/boot_fsm.svg)

*Figure X.2. State diagram of the bootloader in `fw/boot/boot.S`. The figure is generated from `docs/figures/boot_fsm.py`.*

### Strap pin `gpio_i[0]`

| `gpio_i[0]` | Behavior |
| --- | --- |
| 0 | Jump straight to 0x0000_0000, do not touch UART, same as the base boot ROM |
| 1 | Boot over UART: wait for MAGIC for at most `TIMEOUT_CYCLES` (1 s at 50 MHz), on timeout jump to 0x0000_0000 |

- Polarity 0 = run IMEM is mandatory. `tb_soc` has `PAD_IN[0] = 0`, so every old test runs straight from IMEM, adding only about 35 cycles. In the build without GPIO (`tb_core_bus`), reading GPIO gives a bus error and traps to the IMEM jump branch, because `mtvec` already points there (D-039).
- The approach is the same as the BOOT0 pin of many microcontrollers. On silicon there is a wait window long enough for a person to press reset, while simulation does not slow down.

### Protocol

All multi-byte numbers are little endian, UART 8N1.

| Step | Direction | Content |
| --- | --- | --- |
| 1 | PC → chip | MAGIC `0xA5`, repeated about 2 ms apart until READY arrives |
| 2 | chip → PC | READY `0x3E` |
| 3 | PC → chip | SYNC `0x5A`, then a 12-byte header: addr, len, entry |
| 4 | chip → PC | ACK `0x06` or NAK `0x15` for the header |
| 5 | PC → chip | data (len bytes), then the CRC-32 (like `zlib.crc32`) of addr, len, entry and data |
| 6 | chip → PC | ACK or NAK for the CRC |

- Each segment is one packet from SYNC to CRC. `entry = 0xFFFF_FFFF` means another packet follows. The last packet carries the real jump address (D-040).
- `scripts/uart_pack.py` reads the ELF and sends each section that has content (`.text`, `.rodata`, `.data`) as one packet at its run address, and the last packet carries the ELF entry. `.bss` is not sent because crt0 clears it.
- A header is valid when addr and len are divisible by 4, len > 0, the range [addr, addr + len) lies entirely inside IMEM or entirely inside DMEM (taken from `rtl/bus/soc_map.vh`), and entry is `0xFFFF_FFFF` or divisible by 4 and inside IMEM.
- After the ACK of the last packet, the bootloader waits for the ACK to leave the line, clears `mtvec` and the registers it used, runs `fence.i`, and then jumps.

### Error handling

- **Bad header** (outside the region, past the end of the region, misaligned, bad entry): NAK right after the header, memory is not written. The PC does not have to send the whole useless packet.
- **Bad CRC:** NAK after the data. The data has already been written to memory while it was received, but a faulty packet is never executed. The PC resends the whole packet from SYNC.
- After a NAK the bootloader goes back to waiting for SYNC and there is no timeout any more.
- Garbage bytes before MAGIC or before SYNC are ignored. MAGIC is repeated with gaps so that the UART receiver can resynchronize if reset is released in the middle of a byte.

### Size and load time

- Pure assembly, uses registers only, no stack, no DMEM. The data port cannot read the ROM, so every constant is loaded with `li`.
- ROM: **143 / 256 words** (572 bytes, 56%). `scripts/gen_boot_rom.py` reports an error if it exceeds 256 words.
- CRC-32 is computed bit by bit and costs only 9 instructions. Each byte is processed in about 100 cycles, much smaller than the 4,320 cycles of one byte at 115200 baud and 50 MHz.

At 115200 baud each byte takes 86.8 µs. Each packet adds 17 bytes (SYNC, header, CRC), and the whole stream adds 1 MAGIC byte (`docs/design/boot_rom_and_loader.md` section 6).

| Program | Bytes sent | Time |
| --- | ---: | ---: |
| `hello.S` (24 words), measured in test `rtl_load` | 113 (SYNC to ACK) | 496,232 cycles = 9.9 ms at 50 MHz |
| `cprog.c` (4 segments, 380 bytes of data) | 449 | 39 ms |
| Full 16 KB IMEM | 16,402 | 1.42 s |

### Verification

`make sim-boot` runs 7 tests on the real `soc_top`, all PASS: load `hello`, load a 4-segment C program (`celf`: initialized non-zero globals, constant array, constant string, `.bss` equal to 0), bad CRC then resend, 8 kinds of bad header get a NAK, timeout, strap 0, load at a real 115200 baud with the committed ROM. Each test also checks that the number of IMEM/DMEM writes equals len / 4 and that the first instruction fetch outside the ROM is at the right address. With a fault injected that removes the addr + len check, `badaddr` FAILs (D-039, D-040).

### Limitations

- The entry must be inside IMEM, because the core only fetches instructions from IMEM and the boot ROM.
- No program authentication (out of scope, the assignment excludes security). The CRC only catches transmission errors.
- After a NAK there is no timeout. If the PC disconnects midway, reset must be pressed.
- The speed is fixed at build time (`BOOT_BAUD`, `BOOT_CLK_HZ`). If the SoC clock changes, `make boot-gen` and `make sim-boot` must be run again.
- The board needs a jumper that pulls `gpio_i[0]` to 1 when loading is wanted. After boot, this pin is used as a normal GPIO.

## X.6 Verification method

Verification has 5 layers, from small blocks to official compliance evidence.

### Unit tests per block (`make unit-core`)

- Testbenches `tb/unit/tb_rv32_*.v` for ALU, imm_gen, decoder, regfile, lsu_align, csr, muldiv. Decoder and csr run with `ENABLE_M=0` and 1 (`Makefile`, `CORE_UNIT_CFG_*`). Total 9/9 passed (D-033).
- Each testbench has a reference model written differently from the RTL (D-012). For example the decoder is compared with the MASK/MATCH table of riscv-opcodes, and every word that does not match the table must be illegal. `tb_rv32_csr` sweeps all 4096 CSR addresses (D-029). `tb_rv32_muldiv` runs 144 boundary pairs × 8 operations and 20,000 random operations, and also checks the cycle count (D-033).

### Assembly tests on `tb_core` (`make fw-core`)

- 7 tests in `fw/tests/asm/`: `smoke`, `hazard`, `trap`, `irq`, `wfi`, `muldiv` (`docs/verification/regression.md`) and `wfi_pending` (D-038).
- Run with 4 configurations `M<ENABLE_M>W<ENABLE_WFI_SLEEP>`, each with 4 modes. Total 112/112 (96/96 before D-038, D-033).
- `tb_core` checks the bus protocol: the request is held while `ready=0`, there is no second request while a response is pending, no X on valid, address, write data and rd (D-017).
- The nominal mode turns on `+strict_timing`: the tb computes the correct number of bubbles itself (1 after a taken branch, 2 after a WB redirect, 1 after a data access into IMEM, 1 for MUL, 33 for DIV) and reports an error if they differ. This is the evidence that there is no load-use stall and that back-to-back loads run every cycle (D-017, D-028, D-033).

### Random stall modes

Three parameter sets in the `Makefile` (`CORE_PLUS_stall*`):

| Mode | Seed | Instruction fetch not granted | `d_req_ready = 0` | Extra response delay |
| --- | ---: | ---: | ---: | ---: |
| stall1 | 1 | 25% | 30% | 0..3 cycles |
| stall2 | 2 | 50% | 50% | 0..5 cycles |
| stall3 | 3 | 10% | 70% | 0..1 cycles |

Bugs that only show when the bus is slow (the instruction hold register, a redirect during a stall) are only caught in these modes (D-019).

### riscv-tests (`make isa-core`)

- The submodule `fw/riscv-tests` pins commit `3df703cd52d5`, env `p`, no file modified (D-029).
- Passed rv32ui-p 41/41, rv32mi-p 14/14, rv32um-p 8/8. Total 944/944 runs in V2 (4 configurations × 4 modes) (`docs/verification/regression.md`).
- 3 tests are excluded with a reason: `rv32ui-p-ma_data` (needs misaligned load/store to work), `rv32mi-p-breakpoint` (needs the debug trigger), `rv32mi-p-pmpaddr` (needs PMP).

### riscv-arch-test against Spike (`make arch-core`)

- riscv-arch-test 3.10.0 through RISCOF 1.25.3, reference Spike 1.1.1-dev (`docs/verification/riscof.md`).

| Configuration | Number of tests | Passed | Failed |
| --- | ---: | ---: | ---: |
| M0W1 (ENABLE_M=0) | 55 | 55 | 0 |
| M1W1 (ENABLE_M=1) | 63 | 63 | 0 |

- The first run differed on 2 tests. `privilege/ebreak` was due to mtval (RTL fixed, D-035). `privilege/misalign-jal-01` was only due to a different load address (the IMEM of tb_core was moved up to 0x8000_0000, the RTL was not touched).
- The 41 `pmp32` tests are filtered out because they need S/U-mode and PMP, and RISCOF cannot exclude them through the ISA yaml (`docs/verification/riscof.md`).

### Fault injection (checking the sensitivity of the testbench)

Faults are injected into a copy of the RTL and the test suite is run again to see whether the tests catch them.

| Phase | Faults injected | Caught | Source |
| --- | ---: | ---: | --- |
| P2, basic blocks | 9 | 9 | D-012 |
| P3, pipeline and `rv32_lsu_align` | 22 | 22 | D-019 |
| P4, CSR, trap, interrupt, WFI | 24 (2 logically equivalent) | 22/22 non-equivalent faults | D-030 |
| P7, RV32M | 11 | 10 | D-033 |

The P7 fault that was not caught is "an interrupted M instruction still holds the M-unit". This fault only makes the interrupt wait for the divide to finish, and the result is still correct (D-033). In P4, 2 faults were only caught after new checks were added to tb_core (D-030).

### Formal equivalence check (home flow)

The counter change of D-037 was proven equivalent to the old version with Yosys `equiv_induct`, 0 unproven points, for both `ENABLE_M=0` and 1 (`docs/timing_core.md`).

### Checks on the netlist at the university (LEC, GLS, 30/10)

The Genus netlist of `rv32_core` (`ENABLE_M=1`, 8-entry BTB) was checked in two complementary ways (`docs/implementation/core_synthesis.md` section 6, D-042):

- **LEC** (Conformal 24.1, no Ultra license): 2199 Equivalent, 0 Non-equivalent, 68 Abort. The mapping is complete: 2163 DFFs in the RTL equal those in the netlist, plus 58 unreachable ICG latches. The 68 abort points are DFFs in the 32×32 multiplier and divider, which cannot be proven without the datapath analysis of Ultra. To make the key points match 1:1, Genus was told to keep every flop (no flop merging, no removal of constant flops).
- **GLS** (Xcelium 24.03): `tb_core -DGLS` runs 49/49 rv32ui and rv32um tests PASS on the netlist with SDF, 20 ns clock. The rv32um tests check the function of the multiplier and divider that LEC leaves as abort.

## X.7 Benchmark results

### On `tb_core` (no wait state)

Measured on `tb_core`, memory with no wait state, GCC 13.2 `-O2`, cycle and instruction counts taken from `mcycle` and `minstret` in the measured region (`docs/evaluation/benchmarks.md`, core commit 2193cd1).

| Benchmark | Configuration | Cycles | Instructions | CPI | Performance |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 runs | rv32i, ENABLE_M=0 | 339,028 | 291,528 | 1.163 | 0.839 DMIPS/MHz |
| Dhrystone, 500 runs | rv32im, ENABLE_M=1 | 339,028 | 276,528 | 1.226 | 0.839 DMIPS/MHz |
| CoreMark, 3 iterations | rv32i, ENABLE_M=0 | 2,693,735 | 2,239,763 | 1.203 | 1.114 CoreMark/MHz |
| CoreMark, 3 iterations | rv32im, ENABLE_M=1 | 1,085,261 | 939,989 | 1.155 | 2.764 CoreMark/MHz |

Remarks:

- CPI from 1.155 to 1.226. The part above 1 comes from the 1-cycle branch penalty, the 2-cycle WB redirect, and stalls waiting for the M-unit in the rv32im version. There is no load-use stall.
- RV32M makes CoreMark about 2.5 times faster because the matrix part has many multiplies (`docs/evaluation/benchmarks.md`).
- Dhrystone giving the same cycle count in both configurations is a coincidence. The rv32im version has fewer instructions but stalls 33 cycles waiting for DIV (`docs/evaluation/benchmarks.md`).
- WFI (test `wfi`, nominal): with W1 the core sleeps 801 of 1003 cycles and runs only 177 instructions. With W0 the same test runs 625 instructions in 954 cycles (`docs/verification/regression.md`).

A preliminary comparison with PicoRV32 using the same Yosys script (`docs/yosys_compare.md`):

| Core | Configuration | Cells (Yosys) | Flip-flops | DMIPS/MHz |
| --- | --- | ---: | ---: | ---: |
| rv32_core | ENABLE_M=0 | 11,017 | 1,469 | 0.839 |
| rv32_core | ENABLE_M=1 | 19,595 | 1,673 | 0.839 |
| PicoRV32 | IM | 19,156 | 2,238 | 0.516 (PicoRV32 README, not re-measured) |

This table is not fair: the two cores differ in CSR features and memory interface (`docs/yosys_compare.md`).

### On `soc_top` (SRAM macro, bus, APB)

Same source and build flags, run on `tb/soc/tb_soc.v` with `make bench-soc`. The rv32i version runs on ENABLE_M=0, the rv32im version on ENABLE_M=1, both with ENABLE_WFI_SLEEP=1. The monitor module `scripts/bench_soc_mon.v` counts bus stall cycles, the number of SB/SH instructions, the number of blocked instruction fetches and the number of APB accesses in the measured region (`docs/evaluation/benchmarks.md`).

| Benchmark | Configuration | `tb_core` cycles | `soc_top` cycles | Instructions | `tb_core` CPI | `soc_top` CPI |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone, 500 runs | rv32i | 339,028 | 355,528 | 291,528 | 1.163 | 1.220 |
| Dhrystone, 500 runs | rv32im | 339,028 | 355,528 | 276,528 | 1.226 | 1.286 |
| CoreMark, 3 iterations | rv32i | 2,693,735 | 2,697,382 | 2,239,763 | 1.203 | 1.204 |
| CoreMark, 3 iterations | rv32im | 1,085,261 | 1,088,908 | 939,989 | 1.155 | 1.158 |

| Benchmark | Configuration | `tb_core` | `soc_top` | Difference |
| --- | --- | ---: | ---: | ---: |
| Dhrystone | rv32i and rv32im | 0.839 DMIPS/MHz | 0.800 DMIPS/MHz | −4.6% |
| CoreMark | rv32i | 1.114 CoreMark/MHz | 1.112 CoreMark/MHz | −0.1% |
| CoreMark | rv32im | 2.764 CoreMark/MHz | 2.755 CoreMark/MHz | −0.3% |

Both versions check that the result is correct (the CRC of CoreMark, the final values of Dhrystone).

**Analysis of the difference.** The instruction count on `soc_top` equals `tb_core` exactly, so the instruction stream is identical. The whole difference is bus stall cycles, and the monitor module counts exactly the difference:

| Benchmark | Extra cycles | SB/SH in measured region | Data bus stall cycles | Blocked instruction fetches | APB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone (both versions) | 16,500 (+4.9%) | 16,500 | 16,500 | 0 | 0 |
| CoreMark (both versions) | 3,647 (+0.1% and +0.3%) | 3,647 | 3,647 | 0 | 0 |

- **SB/SH cost exactly 1 extra cycle.** The GPDK45 SRAM macro has no byte write pin, so `sram_wrap` does read-modify-write for SB and SH (bus rule 6). This is the only memory wait state on `soc_top`. Word reads and writes add no cycle.
- **Dhrystone is hit the most** because it has 33 byte-write instructions per run: 31 in `strcpy` (copying a 30-character string and the final 0 byte, one byte at a time), 1 in `Proc_4`, 1 in `Proc_5`. 33 × 500 = 16,500 cycles, 4.9% slower. CoreMark almost only writes words, so it is only 0.1 to 0.3% slower.
- **Instruction fetch is not blocked** because `.rodata` is in DMEM (`fw/common/link.ld`), so no data read into IMEM competes with instruction fetch for the port.
- This is a real hardware cost, not a measurement error. To remove it, use a word-based `strcpy` when the address is aligned, and the hardware does not need to change.

### Accelerator speedup

The problem in `fw/bench/accel_bench.c`: C = A × B where A and B are 16 × 16 signed int8 matrices and C is int32. The `sw` version is 3 `for` loops in C. The `poll` and `irq` versions split the work into 4 × 4 blocks, each C block accumulates 4 block multiplies on the accelerator, for a total of 64 block multiplies. The `irq` version waits with WFI, and the interrupt goes through IRQC. Both accelerator versions give results identical to the software version (all 256 elements compared), and the `irq` version receives exactly 64 interrupts (`docs/evaluation/benchmarks.md`).

| Configuration | sw (cycles) | poll | irq | Speedup poll | Speedup irq |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 577,522 | 23,046 | 25,471 | 25.06× | 22.67× |
| rv32im, ENABLE_M=1 | 39,039 | 23,100 | 25,458 | 1.69× | 1.53× |

![Accelerator cycles](../figures/accel_breakdown.svg)

*Figure X.3. (a) Cycles of one 4 × 4 block multiply (poll, measured with `mcycle`). (b), (c) Total cycles for the 16 × 16 multiply. The figure is generated from `docs/figures/accel_breakdown.py`.*

| Step of one block multiply | Cycles | Note |
| --- | ---: | --- |
| Load A and B | 41 | 8 DMEM read instructions and 8 APB write instructions |
| START to DONE | 24 | The accelerator computes for 12 cycles, the rest is the START write and the STATUS read over APB |
| Read C and accumulate | 164 | 16 APB read instructions, about 10 cycles per word |
| Clear DONE | 6 | 1 APB write instruction |
| Total | 235 | |

**APB overhead analysis.**

- The accelerator computes for only 12 of 235 cycles per block. About 95% of the time is data transfer over APB. Reading the 16 words of C alone takes 70%.
- The C read step costs about 10 cycles per word, including the APB read instruction and the accumulate part. Reading a word from DMEM adds no cycle.
- The number of APB accesses matches the hand calculation. Poll: 64 × (8 + 1 + 16 + 1) + 192 STATUS reads = 1,856. Irq: 64 × (8 + 1 + 16) + 3 handler accesses each time = 1,792.
- The accelerator version still has 1,024 SB instructions (clearing the accumulate array with a byte-by-byte `memset`), costing 1,024 cycles of wait state, about 4% of the time.

**Why rv32i is 25 times faster but rv32im only 1.7 times.** The 16 × 16 multiply has 4,096 multiply-accumulates.

- The rv32i version multiplies with the software function of libgcc, about 140 cycles per multiply-accumulate (577,522 / 4,096). The accelerator wins by a wide margin despite the APB cost.
- The rv32im version uses the 2-cycle MUL instruction, and software costs only about 9.5 cycles per multiply-accumulate (39,039 / 4,096). The accelerator version costs about 5.6 cycles per multiply-accumulate (23,100 / 4,096), almost all of it APB cost. So it is only 1.69 times faster.
- If all the APB cost is removed (only 64 × 12 = 768 compute cycles left), the upper bound is about 51 times compared with rv32im.
- Directions to raise the speedup: read several C elements per read (pack 2 16-bit results into 1 word if they fit), or use DMA to copy C back to DMEM. Both need an accelerator RTL change or an added DMA.

**Poll versus irq.** The irq version is about 37 cycles per block slower: entering the trap, the handler clearing DONE and reading `PENDING` over APB, `mret`, and waking up after WFI. In return the core sleeps while waiting and can do other work. The race-free wait loop only works thanks to D-038 (section X.4).

Measurement limits: RTL simulation with Icarus, without the real delay of macros and wires. CoreMark only runs 3 iterations, so it is not an official CoreMark score (the rules need at least 10 seconds).

## X.8 Branch prediction exploration (D-041)

Branch prediction is a bonus feature the team chose in `docs/spec/requirements.md`. The original core always predicts not taken, every taken jump costs 1 cycle, and this is most of the bubbles in Dhrystone and CoreMark. Two options were tried through the `ENABLE_BTB` parameter of `rv32_core` (numbers in `docs/design/branch_prediction.md`):

| `ENABLE_BTB` | Option | How it works |
| --- | --- | --- |
| 0 (default) | No prediction | The original RTL. Yosys proved it equivalent to the version before the parameter was added |
| 1 | 8 or 16 entry BTB | `rtl/core/rv32_btb.v`. Direct mapped, full tag, 30-bit target, 2-bit saturating counter. Looked up in IF with `if_pc_q`, updated when a branch or JAL leaves EX. FENCE.I clears all entries |
| 2 | Static: backward branches and JAL are treated as taken | The target `ex_pc_q + imm` goes combinationally from EX to `if_addr_o` |

All three options still decide the branch in EX. A wrong prediction redirects, with a 1-cycle penalty as before. A correct prediction means the instruction at the target is already in IF, with no cycle lost. Only branches and JAL are predicted, because their target is fixed by the PC, so EX only compares the direction, not the 30 target bits. JALR is not predicted.

**Software must run FENCE.I after writing into IMEM.** The BTB is only cleared when FENCE.I reaches WB. The tag is the full PC, so on a hit EX only compares the direction, not the target (`rtl/core/rv32_btb.v:11-13`). If a jump instruction that is already in the BTB is overwritten without running FENCE.I, the result is undefined. For example, if a JAL is changed to a JAL with a different target, the core may still jump to the old target. The bootloader already runs `fence.i` before jumping into the program that was just loaded (`fw/boot/boot.S:197`, `fw/boot/boot_sec.S:296`). The test `imem_patch` checks the correct way (section X.11).

Note on the static option: the instruction is only known once it is in EX, exactly the cycle in which EX decides the branch. If the target went through a flop like every other redirect, the result would be identical to the original core. So static prediction in this pipeline only helps when there is a combinational path from the IMEM output back to the IMEM address.

### Performance

![CPI and performance gain of the configurations](../figures/bench_configs.svg)

*Figure X.4. CPI and the gain in DMIPS/MHz and CoreMark/MHz over base, on `soc_top`. The figure is generated from `docs/figures/bench_configs.py`.*

| Benchmark on `soc_top` | Metric | Base | BTB 8 | BTB 16 | Static |
| --- | --- | ---: | ---: | ---: | ---: |
| Dhrystone rv32i | DMIPS/MHz | 0.800 | 0.856 | 0.858 | 0.884 |
| Dhrystone rv32im | DMIPS/MHz | 0.800 | 0.857 | 0.865 | 0.884 |
| CoreMark rv32i | CoreMark/MHz | 1.112 | 1.223 | 1.232 | 1.235 |
| CoreMark rv32im | CoreMark/MHz | 2.755 | 2.967 | 2.992 | 2.969 |
| CoreMark rv32im | CPI | 1.158 | 1.076 | 1.067 | 1.075 |
| CoreMark rv32im | Correct predictions | 39.8% | 79.8% | 84.1% | 80.1% |

"Correct predictions" is the ratio of branch, JAL, JALR instructions that leave EX without a redirect. This ratio is the same on `tb_core` and `soc_top`, because prediction does not depend on wait states.

- Both options raise performance by 7 to 11%. The remaining wrong predictions are mostly JALR (the `ret` instruction). For example Dhrystone rv32i with BTB 8: 24,503 redirects, of which 8,001 are JALR.
- Static wins in Dhrystone because Dhrystone calls many functions. Every JAL is predicted correctly, while the 8-entry BTB is pushed out by the calls.
- BTB wins in CoreMark rv32im. For forward branches that are often taken (for example an `if` in a loop) the BTB learns them, while static prediction is always wrong.
- Going from 8 to 16 entries adds only about 1%.

### Area and timing (home flow, trend only)

`make sta-core-nangate`, Yosys and OpenSTA with Nangate45. Area at abc target `-D 2000`. The base in this table is the branch `feat/nhan-btb` with `ENABLE_BTB=0`. It is logically equivalent to main but differs in source structure, so abc gives slightly different numbers from the table in section X.9 (ENABLE_M=1 3.235 ns versus 3.113 ns, about the abc noise level). To compare the options with each other, use the base from the same branch. The flop-to-flop period is taken as the min to max range when sweeping `-D` = 1500 to 3000 ps, because abc fluctuates by about ±0.3 ns.

| Configuration | Area (µm²) | Added | Flop to flop (ns) | `if_rdata_i` → `if_addr_o` (ns) |
| --- | ---: | ---: | --- | ---: |
| ENABLE_M=0, base | 16,981 | | 2.46 to 2.94 | none |
| ENABLE_M=0, BTB 8 | 21,557 | +4,576 (+27%) | 2.66 to 3.32 | none |
| ENABLE_M=0, static | 17,530 | +549 (+3%) | 3.07 to 3.67 | 1.89 |
| ENABLE_M=1, base | 28,339 | | 3.24 to 3.68 | none |
| ENABLE_M=1, BTB 8 | 32,652 | +4,313 (+15%) | 3.28 to 3.67 | none |
| ENABLE_M=1, BTB 16 | 37,189 | +8,850 (+31%) | 3.13 to 3.49 | none |
| ENABLE_M=1, static | 27,985 | about 0 | 3.27 to 3.73 | 1.89 |

- The 8-entry BTB has about 480 flops (8 × (1 + 27 + 30 + 2)). Most of the added area is the flops of the tag and the target.
- The BTB does not clearly slow the flop-to-flop path: ENABLE_M=1 is in the same range, ENABLE_M=0 is 0 to 0.4 ns slower, about the abc noise zone. `if_addr_o` still comes from a flop (0.14 ns versus 0.12 ns for base).
- The static option creates a new path from IMEM back to IMEM: SRAM clock → Q, plus 1.9 ns inside the core, plus the mux of `imem_port`, then to the SRAM address setup. At 20 ns it still fits, but it ties the timing of the SRAM macro to the core logic, so the floorplan and SDC must account for this path.

### Trade-off and decision

| Criterion | BTB 8 | BTB 16 | Static |
| --- | --- | --- | --- |
| CoreMark/MHz gain rv32im (`soc_top`) | +7.7% | +8.6% | +7.8% |
| DMIPS/MHz gain rv32i (`soc_top`) | +7.0% | +7.3% | +10.5% |
| Added area, ENABLE_M=1 | +15% | +31% | about 0 |
| `if_addr_o` comes from a flop | Yes | Yes | No |
| Must rerun the university flow | Yes | Yes | Yes, plus an IMEM → IMEM path constraint |

**Decision: enable the 8-entry BTB (`ENABLE_BTB=1`) for the submitted version, decided on 07/11, before running Genus (STA-03 from 9/11).** Reasons:

- Branch prediction is a bonus feature the team chose. The 8-entry BTB raises CoreMark/MHz and DMIPS/MHz by 7 to 10% on `soc_top`.
- The first Genus run of `soc_top` at the university (29/10) already used the 8-entry BTB and reached 20 ns. Deciding before STA-03 keeps this configuration, with no extra flow round.
- The cost is about 4,400 µm² (+15% for the core with RV32M) in the home flow, small compared with the whole SoC. `if_addr_o` still comes from a flop, and timing at 50 MHz has plenty of margin.
- The BTB is well verified: `tb_rv32_btb` against the model, 3 injected faults all caught, lint, unit, isa, arch, fw-core, fw-soc, fw-bus, sim-boot all PASS with `BTB=0`, 1 and 2. `ENABLE_BTB=0` is still formally proven equivalent to the old RTL (4,512 points with ENABLE_M=0, 5,247 points with ENABLE_M=1), so if it must be turned off later, only one define needs to change back.
- The 16-entry BTB costs twice the area of the 8-entry BTB for about 1% extra gain. Not worth it.
- The static option is cheap in area and fastest in Dhrystone, but it breaks the rule "`if_addr_o` comes straight from a flop" (section 4.3) and makes the floorplan and SDC harder. Not used.
- The next cheap step is a return address stack (RAS) with 2 to 4 entries for `ret`, because JALR makes up about 1/3 of the remaining wrong predictions in Dhrystone.

Main already uses `ENABLE_BTB=1` as the default (a separate commit, easy to revert). The BTB was decided on 07/11, so the performance tables in section X.7 switch to the BTB 8 column and the official number table in section X.9 uses the configuration with the BTB.

## X.9 Timing, area, power

### Trend at home (Yosys, Nangate45, OpenSTA)

**The numbers in this section are only for trends, not official numbers.** The library is Nangate45 (an open 45 nm library, typical corner 1.1 V, 25 °C), not GPDK45. There is no cell placement or routing, wire delay follows the default wire load, and the clock is ideal. The official numbers come from Genus and Innovus at the university (`docs/timing_core.md`).

Measurement environment: WSL, Yosys 0.33, OpenSTA 2.3.1, `make sta-core-nangate`, abc target `-D 2000`. RTL on main after D-038, re-measured on 27/10 (`docs/timing_core.md`):

| Configuration | Flop to flop | F_max trend | Area |
| --- | ---: | ---: | ---: |
| ENABLE_M=0 | 2.856 ns | about 350 MHz | 16,929 µm² |
| ENABLE_M=1 | 3.113 ns | about 321 MHz | 27,876 µm² |

- The assignment needs 50 MHz (20 ns). The core has about 6 times margin in the home flow, and even if GPDK45 and routing slow it down several times, it is still enough.
- abc fluctuates by about ±3% on small RTL edits and ±0.3 ns when `-D` changes, so only changes larger than this can be compared.
- The critical path of ENABLE_M=0: instruction hold → forward → branch compare → `ex_exc` → `ex_trap` → `d_req_valid_o` → `pipe_stall` → `ex_go` → enable of every pipeline register. The critical path of ENABLE_M=1 is in the multiplier (`ex_hold_q` → `u_muldiv`) and the path regfile → ALU → `wb_result_q` (`docs/timing_core.md`, D-038).
- An attempt to shorten the ENABLE_M=0 path gained about 5%, only slightly above the noise level, so the RTL change was not kept (D-036). The patch is still stored, to be reapplied if Genus reports a violation on this path.
- One cross-check with OpenROAD (rough cell placement, `repair_design`): the flop-to-flop path is 2.4 to 2.6 ns, close to the number of the wire load flow. The simple flow is enough to see the trend.
- Clock gating: 99.8% of flops have an enable according to Yosys. D-037 gives the upper half of the counters their own enable, so about 58 flops receive the clock less often each cycle (hand estimate, `docs/timing_core.md` task 3).

History of the numbers (same flow, different versions, not directly comparable with the table above):

| Time | ENABLE_M=0 | ENABLE_M=1 | Note |
| --- | --- | --- | --- |
| Original, `abc -fast`, `-D 2000` | 2.529 ns, 17,112 µm² | 3.054 ns, 28,039 µm² | `docs/timing_core.md` task 1 |
| After D-037, `abc -fast` | 2.575 ns, 17,032 µm² | 3.067 ns, 28,559 µm² | Within the noise level |
| After D-037, switched to `abc` | 2.855 ns, 16,995 µm² | 3.007 ns, 28,463 µm² | Yosys in Docker does not accept `abc -fast` |
| After D-038, `abc` (table above) | 2.856 ns, 16,929 µm² | 3.113 ns, 27,876 µm² | D-038, re-measured 27/10 with the same numbers |

Changing `abc -fast` to `abc` made ENABLE_M=0 10.9% slower even though the RTL did not change. This is the clearest example that the home flow numbers are only for trends.

### Official numbers (Genus, Innovus, GPDK45)

The numbers of the standalone core come from `appendix/core_signoff/` (Genus 28/10, LEC and GLS 30/10, `ENABLE_M=1`, 8-entry BTB, clock gating on). The core was only synthesized standalone with `ENABLE_M=1`, the configuration of the submitted version. The post-layout numbers of the whole chip are in chapter Y.

Already available from the Genus run of `soc_top` by Phát on 29/10: the critical path is 17.57 ns long, from the CLK of the IMEM macro through the ALU to `if_pc_q[31]`, slack +2.18 ns at the 20 ns period, F_max about 57 MHz (`docs/implementation/timing_results.md`). This is the path of branch compare and then PC redirect. This is the number when Genus only had to reach 20 ns. The period sweep of 30–31/10 (`docs/implementation/timing_results.md` section 4) gives a post-synthesis F_max of about 200 MHz: 5 ns passes, 4 ns misses by 0.69 ns. The critical path is still from the macro through the branch compare to `if_pc_q`, and at 8 ns alone it is the multiplier `u_muldiv`. All are post-synthesis numbers, without wire delay. This number is for the whole SoC after synthesis, not the number of the standalone core or after route, so it is not yet filled into the table.

| Metric | ENABLE_M=0 | ENABLE_M=1 |
| --- | --- | --- |
| Area after synthesis (µm²) | Not run | 30,226 (9,974 cells, 2,221 sequential cells) |
| Area in GE (kGE) | Not run | 29.46 (divided by 1.026 µm² of NAND2X1) |
| Setup slack after synthesis at 20 ns | Not run | +0.321 ns, TNS 0 |
| Setup, hold slack after route | Not run | Not measured separately (the core only goes through layout inside `soc_top`, chapter Y) |
| Estimated F_max | Not run | Not measured separately (the core only goes through layout inside `soc_top`, chapter Y) |
| Density after placement | Not run | Not measured separately (the core only goes through layout inside `soc_top`, chapter Y) |
| Number of ICGs, ratio of gated flops | Not run | 58 ICGs, 2,146/2,163 flops (99.2%) |
| Power (mW) at 50 MHz, CoreMark | Not run | 0.219 mW from Genus with default activity, not CoreMark. The CoreMark power of the whole chip is in chapter Y |
| EPI (pJ/instruction) | Not run | Not measured separately for the core. The EPI of the whole chip is in chapter Y |
| Power while waiting for an interrupt: polling versus WFI | Not run | Measured on the whole chip with the accelerator: WFI is about 4% lower in power than polling (`docs/evaluation/accelerator_energy.md`) |
| LEC RTL ↔ netlist | Not run | 2199 Equivalent, 0 Non-equivalent, 68 Abort (multiplier, divider) |
| GLS netlist with SDF, 20 ns | Not run | 49/49 PASS (rv32ui, rv32um) |

How the derived metrics are computed:

- **GE (gate equivalent):** the cell area of the core divided by the area of the smallest NAND2 cell of GPDK45. Used to compare with other cores in other technologies (PicoRV32, Ibex, SERV).
- **Estimated F_max:** 1 / (20 ns − setup WNS) from the post-route timing report.
- **EPI (energy per instruction):** EPI = P / (f / CPI) = P × CPI / f. P is the average power while running CoreMark (Genus or Innovus reading VCD/SAIF), f = 50 MHz, CPI from section X.7 on `soc_top` (1.158 for rv32im, 1.204 for rv32i). An example to illustrate the units: P = 1 mW, CPI = 1.158 gives EPI = 1 mW × 1.158 / 50 MHz = 23.2 pJ/instruction. The real measurement on the layout of the submitted version is in chapter Y: 15.85 pJ/instruction with CoreMark at 10 ns.
- **Power while waiting for an interrupt:** the same testcase waiting for the Timer interrupt, one polling version (W0) and one WFI version (W1). According to section X.4, the W1 version sleeps 801 of 1003 cycles. The power numbers are in `docs/evaluation/accelerator_energy.md`.

The BTB was decided to be on (section X.8), so this table uses the numbers of the `ENABLE_BTB=1` configuration, which ran from the first Genus run.

## X.10 Known limitations

- **No hardware support for misaligned access.** Misaligned loads and stores trap (section 4.1). So `rv32ui-p-ma_data` is excluded (`docs/verification/regression.md`).
- **M-mode only.** No S/U-mode, PMP, debug trigger. `rv32mi-p-breakpoint`, `rv32mi-p-pmpaddr` and the 41 `pmp32` tests are excluded (`docs/verification/riscof.md`).
- **CSRs outside the table of section 4.7 are illegal** (mstatush, mcounteren, mcountinhibit...) (D-022).
- **Interrupts repeating too fast keep the divide from ever finishing.** An interrupt is taken in the middle of a divide and the divide is rerun after MRET. If the interrupt arrives faster than about 34 cycles plus the handler time, the divide does not finish. The interrupts of Timer, UART, GPIO are much slower, so this is accepted (D-032).
- **A jump to exactly PC+4 still costs 1 cycle**, because the target is not compared, to keep the critical path short (D-014).
- **When WB waits and EX is empty, IF still stalls**, losing at most 1 cycle (D-014).
- **SB/SH cost 1 extra cycle on `soc_top`** because the SRAM macro has no byte write pin (section 5.1 rule 6). Dhrystone is 4.9% slower, CoreMark 0.1 to 0.3% (section X.7). A data read into IMEM also takes the instruction fetch port, which the current benchmarks do not hit because `.rodata` is in DMEM.
- **The rv32i CoreMark has only about 1.4 KB of IMEM to spare** in the 16 KB configuration of tb_core (`docs/evaluation/benchmarks.md`).
- **mcause keeps the value that was written.** When a CSR instruction writes mcause, the hardware keeps bit 31 and the low 5 bits exactly as written, even for unsupported codes such as 31. Bits 30 to 5 always read 0 (`rtl/core/rv32_csr.v:256-257`, read at line 139). This field is WLRL, the spec forbids software from writing an invalid code and lets hardware read back any value, so this approach follows the standard. The comment at `rv32_csr.v:68` says "keeps only legal codes (0..11)", which is wrong, but it is not fixed because the RTL is frozen. The test `csr_edge` checks this behavior (section X.11).
- **Overflow of the lower half of `minstret`** is only checked by formal proof, with no simulation test (it needs 2^32 instructions). Overflow of `mcycle` has a test (`trap.S` tests 83, 84) (`docs/timing_core.md`).
- **`wb_instr_q` (32 bits) is loaded for every instruction** even though it is only needed for CSR instructions and the mtval of illegal. It is not gated because `tb_core` uses it to print the trace (`docs/timing_core.md`, D-037).
- **The accelerator is limited by APB.** 95% of the time of each block is data transfer, so with rv32im it is only 1.69 times faster (section X.7).
- **Branch prediction only predicts branches and JAL.** The 8-entry BTB is decided to be on (section X.8) and recovers 7 to 10%. JALR (the `ret` instruction) is still not predicted, so it still costs 1 cycle.
- **The bootloader does not authenticate the program** and has no timeout after a NAK (section X.5).
- **The timing numbers at home are only a trend.** The official core numbers are in section X.9 (`appendix/core_signoff/`) and the whole chip numbers are in chapter Y.

## X.11 V2 version: RV32IM, two cores and options

The sections above describe the V1 core. This section describes the core part and the two-core part of V2. The synthesis, layout and sign-off numbers of `soc_top` are in chapters Y, W and Z.

Additional citation conventions for this section:

- "map section x" is `docs/spec/v2_map.md`, "periph section x" is `docs/spec/periph.md`, "core5 section x" is `docs/spec/core5.md`.
- "dual section x" is `docs/verification/dual_core_tests.md`, "flags section x" is `docs/evaluation/benchmark_flags.md`, "bench" is `docs/evaluation/benchmarks.md`.
- "Rerun" is the run at `fbf81ab`, GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020, on 08/12.

Core 1 is the main core (hart 0), core 2 is the added core (hart 1).

### Core configuration

The submitted core is the 3-stage core `rv32_core`, RV32IM + Zicsr, 8-entry BTB (D-041, `docs/implementation/timing_results.md` section 8.4). The 5-stage core `rv32_core5` is an extension, built only when `CORE5=1` (`docs/implementation/timing_results.md` section 8.4).

| Parameter | Submitted version | Other value | Source |
| --- | --- | --- | --- |
| `CORE5` | 0, 3-stage core | 1, 5-stage core `rv32_core5` | `Makefile`, `rtl/bus/soc_top.v` |
| `ENABLE_M` | 1, with RV32M | 0, RV32I only | `rtl/bus/soc_top.v`, D-031 |
| `ENABLE_WFI_SLEEP` | 1 | 0, WFI is a NOP | `rtl/bus/soc_top.v`, D-025 |
| `ENABLE_BTB`, `BTB_ENTRIES` | 1 and 8 | Section X.8 | D-041, V2-21 (`docs/design/branch_prediction.md` section 4) |
| `RESET_PC` of core 1 | `0x0001_0000`, boot ROM | | Section X.1 |
| `CORE1` | Default 0 | 1, adds core 2 (V2-26) | map section 7.1 |
| `EXTRA` | 0 | 1, enables all 3 extension blocks | map section 9 |

- The final layout uses 1 core (decided 12/12). The two-core RTL is kept as an extension. The two-core layout D9 was not signed off at submission. It passes the sign-off checks at 140 MHz since 23/12 (`appendix/signoff_d9_140/`).
- The 5-stage core has by default a 16-entry BTB, a 4-entry RAS, `LOAD_FWD=1`, `MEM_OVERLAP=0`, `ENABLE_HPM=0` (core5 sections 4 and 8).
- Reason for keeping the 3-stage core: with CoreMark rv32im, the 5-stage core runs 1,100,950 cycles versus 934,641, which is 1.178 times more (`docs/v2_cpi_estimate.md` section 8). The extra frequency does not make up for this (`docs/implementation/timing_results.md` section 8.4).
- The 5-stage core loses extra cycles in three places: a redirect costs 3 cycles instead of 1, load-use, and back-to-back memory accesses when `MEM_OVERLAP=0` (V2-05, `docs/design/performance_counters.md` sections 3 and 4).

### Two cores (`CORE1=1`, V2-26, V2-28)

Core 2 is the same type as core 1. With `CORE1=0`, APB slot 11 returns a bus error and IRQC bit 6 is always 0 (map section 8).

| Part | How it works | Source |
| --- | --- | --- |
| Instruction memory of core 2 | 4 KB IMEM1 at `0x0000_8000`, 1 macro, 9 macros in total | map sections 5 and 6 |
| Reset of core 2 | `RESET_PC` = `0x0000_8000`. Core 2 is held in reset until `CORE1_CTRL.RUN = 1` | map section 7.1, periph section 12 |
| Bus | `sys_bus` with 4 master ports: core 1, DMA, core 2, one port left empty | map section 7.1 |
| Spinlock | 8 locks `LOCK0` to `LOCK7` in `smp_apb`, `0x2000_9000`, slot 11 | periph section 13 |
| Mailbox | `MBOX0` (core 1 sends to core 2), `MBOX1` (core 2 sends to core 1), each box 1 word | periph section 13 |
| Timer | `timer_apb` with `N_HART = 2`, shared `mtime`, each core has its own `mtimecmp` and `msip` | periph section 1 |

**Core 2 boot.** The boot ROM only starts core 1 and does not accept IMEM1 as a load target (dual section 2.3). The program on core 1 copies the code of core 2 into IMEM1 over the data bus, and then writes `CORE1_CTRL.RUN = 1`. `BOOT_LOCK` blocks writes to both IMEM and IMEM1 (map section 3), so loading must finish before locking.

**Spinlock.** Reading `LOCKn` tries to take the lock: it returns 0 and takes the lock if it is free, and returns 1 if someone already holds it. Writing 0 releases it. This read is atomic because `sys_bus` has only 1 request waiting for a response, so the core does not need the A extension (periph section 13).

**Interrupts of each core** (`rtl/bus/soc_top.v`, map section 8):

| Interrupt | Core 1 | Core 2 |
| --- | --- | --- |
| MTI | `mtime >= mtimecmp` | `mtime >= mtimecmp1` |
| MSI | `MSIP` (offset `0x10`) | `MSIP1` (offset `0x1C`) |
| MEI | IRQC, collecting all peripherals and mailbox 1 (bit 6) | Mailbox 0, wired directly |

- MTI and MSI go straight from `timer_apb` into the core, not through IRQC.
- IRQC has `SOC_IRQ_N = 7` sources. With `EXTRA=1` it is 9 sources (`rtl/bus/soc_map.vh`).
- `mhartid` of both cores reads 0. Software tells the two cores apart by `RESET_PC` (V2-27 not done, map section 8).

### V2 verification

| Command | Result | Source |
| --- | --- | --- |
| `make isa-core` | 944 pass, 0 fail, 3 riscv-tests skipped (a) | Rerun |
| `make fw-core` | 192 pass, 0 fail, 0 skip | Rerun |
| `make fw-bus` | 124 pass, 0 fail, 3 riscv-tests skipped (a) | Rerun |
| `make fw-soc` | 156 pass, 0 fail, 18 skipped runs (b), 3 riscv-tests skipped (a) | Rerun at `133ae0b`, 10/12 (e) |
| `make fw-soc CORE1=1` | 172 pass, 0 fail, 2 skipped runs (b), 3 riscv-tests skipped (a) | Rerun at `133ae0b`, 10/12 (e) |
| `make sim-boot` | 7 pass, 0 fail, 3 skip (c) | Rerun |
| `make sim-boot CORE1=1` | 8 pass, 0 fail, 2 skip (c) | Rerun |
| `make regress` | 17 targets pass, 0 fail, 0 skip | Rerun at `133ae0b`, 10/12 (e) |
| `make regress CORE5=1` | 17 targets pass, 0 fail, 0 skip | Rerun at `31de447`, 09/12 (d) |
| `make regress EXTRA=1` | 17 targets pass, 0 fail, 0 skip | Rerun at `82371ba`, 09/12 (d) |
| `make trace-core` (3-stage core versus 5-stage core) | 1,140 PASS, 0 FAIL | V2-11, `docs/verification/trace_comparison.md` section 3 |

The skipped tests are not selected at build time, they are not run and then skipped (`Makefile`):

- (a) `rv32ui-p-ma_data`, `rv32mi-p-breakpoint`, `rv32mi-p-pmpaddr`, the reason is in `docs/verification/regression.md`.
- (b) 8 `dual_*` tests in 2 configurations (16 runs) need `CORE1=1`. `dma` and `dma_edge` do not run at M0W0 (2 runs) because this configuration has no DMA.
- (c) `dual_boot` needs `CORE1=1`. `secboot_ok` and `secboot_bad` need the SHA-256 block (`EXTRA=1`).
- (d) Same GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020. `82371ba` differs from `31de447` only in `docs/`, `appendix/` and `README.md`, with no change to RTL, tests or firmware. The run was at `3121d21`, a commit that changed its hash to `82371ba` when rebased onto `origin/main`. With `EXTRA=1`, `sim-boot` does run `secboot_ok` and `secboot_bad`.
- (e) Same GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020. Run on `133ae0b` plus 7 new boundary tests (the next commit). The RTL is identical to `fbf81ab`. Before that, `fw-soc` was 146 pass and `fw-soc CORE1=1` was 158 pass (rerun at `fbf81ab`, 08/12).

With `EXTRA=0`, the test `dual_ipc_fifo` checks nothing and always PASSes, accounting for 2 of the 172 runs. `ipc_fifo`, `sha256` and `pmu` only check that an access to a disabled block reports an error.

Since `b3f4b25`, `make regress` has 17 targets. The two new targets are `fw-soc-core1` (`make fw-soc CORE1=1`) and `sim-boot-core1` (`make sim-boot CORE1=1`) (`scripts/regress.sh`). Since 19/12, `make regress` has 20 targets.

The main two-core tests (V2-29, dual section 2):

| Test | What it checks |
| --- | --- |
| `dual_core` | Core 1 loads IMEM1 and releases core 2, MSIP1 and mtimecmp1 interrupts, spinlock, mailbox |
| `dual_bus` | Two cores and DMA contend for the bus, 40 lock acquisitions per core, the shared counter must be 80 |
| `dual_wdt` | Watchdog reset while core 2 is writing DMEM, stop and restart core 2 with `RUN` |
| `dual_mbox_irq` | Mailbox 1 wakes core 1 from WFI through IRQC bit 6 |
| `dual_boot` | Load over UART with the real bootloader, a packet pointing into IMEM1 gets a NAK |

4 faults were injected into the two-core RTL, and every fault was caught by at least one test (dual section 4).

Boundary tests added on 10/12 (`fw/tests/soc/`, run in `make fw-soc`, 5 tests in both M0W0 and M1W1, 2 `dual_*` tests only when `CORE1=1`):

| Test | What it checks |
| --- | --- |
| `irq_storm` | A timer interrupt lands on every cycle of a block containing SB, APB, DIVU, MUL, REMU (skipped when `misa` has no M), a BTB branch, IMEM read and write, JAL, JALR. 200 iterations, each iteration takes the interrupt exactly once, mcause = MTI, and the block result is correct. At least 40 iterations must be interrupted inside the block (68 measured at M0W0, 148 at M1W1) |
| `csr_edge` | Write `mcycleh`, `minstreth` and let the lower half carry, and the upper half increases by exactly 1. mcause keeps code 31 as written, bits 30 to 5 read 0 (section X.10) |
| `imem_patch` | Change a JAL already in the BTB into a JAL with a different target, into a non-jumping instruction, and then restore it, each time with FENCE.I. The core runs the new instruction correctly (section X.8) |
| `irq_clear` | The handler clears `DONE` of the accelerator and DMA and reads `STATUS` back before MRET. Each time the interrupt is taken only once. The DMA part is skipped when the build has no DMA |
| `periph_edge` | The empty regions in A_BUF, B_BUF, C_BUF of the accelerator read 0, writes are ignored, no trap. A write to INFO is ignored. An SPI write to `DATA` while `BUSY` is ignored |
| `dual_run_toggle` | Toggle `RUN` of core 2 24 times at different points in its bus-using loop. The bus does not hang, and core 2 restarts from the beginning each time |
| `dual_spin400` | Each core adds to a shared variable 200 times under `LOCK0`, the total must be 400 |

### V2 performance

Measured on `soc_top`, one 3-stage core, rv32im, CoreMark 3 iterations, Dhrystone 500 runs. Build flags: `-march=rv32im_zicsr -mabi=ilp32 -O2 -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns` (`Makefile`, `BENCH_CFLAGS`), original `strcpy`. Both GCC columns run the same core configuration (BTB 8). RTL does not change the cycle count: GCC 13.2 rerun at `15d538c` (the flags measurement) and at `fbf81ab` gave the same result.

| Benchmark | Metric | GCC 16.1 (Docker) | GCC 13.2 (WSL) |
| --- | --- | ---: | ---: |
| CoreMark | Cycles | 934,641 | 1,011,045 |
| CoreMark | Instructions | 854,541 | 939,989 |
| CoreMark | CPI | 1.094 | 1.076 |
| CoreMark | CoreMark/MHz | 3.210 | 2.967 |
| Dhrystone | Cycles | 322,521 | 332,028 |
| Dhrystone | Instructions | 267,521 | 276,528 |
| Dhrystone | CPI | 1.206 | 1.201 |
| Dhrystone | DMIPS/MHz | 0.882 | 0.857 |

Source: the GCC 16.1 column is from bench (RTL `6f02f2b`, 12/11, commit `fcd6057`), flags sections 3 and 4 measured at `15d538c` gave the same numbers. The GCC 13.2 column is `make bench-soc` rerun at `fbf81ab`, GCC 13.2.0, 08/12.

- **The difference is due to the GCC version, not the RTL.** The GCC 13.2 version runs 85,448 more CoreMark instructions (+10.0%).
- The CPI of the GCC 13.2 version is lower but the total cycles are larger, because there are more instructions. So the comparison must use cycles or CoreMark/MHz, not CPI.
- The `.text` of CoreMark is 14,232 B with GCC 16.1 and 12,944 B with GCC 13.2 (bench, and rerun).
- `-O3` is not used: CoreMark rv32im overflows IMEM by 3,804 B, and Dhrystone rv32i only gains 0.5% (flags sections 3 to 5).
- Word-based `strcpy` takes Dhrystone rv32im from 0.882 to 1.024 DMIPS/MHz. This number is reported separately and does not replace the official number (flags sections 3 and 5).
- CoreMark only runs 3 iterations, so it is not an official score (bench, section "Measurement limits").

### Optional extension blocks (`EXTRA=1`)

These three blocks are **off by default**. Turn on all three with `EXTRA=1`, or turn on each block with its own define (map section 9).

| Block | Address | APB slot | IRQC bit | Enabling define | Job | Details |
| --- | --- | ---: | ---: | --- | --- | --- |
| `ipc_fifo_apb` | `0x2000_A000` | 12 | 7 | `SOC_HAS_IPC_FIFO` | 4-word queue between the two cores, with a threshold interrupt | periph section 14 |
| `sha256_apb` | `0x2000_B000` | 13 | 8 | `SOC_HAS_SHA256` | SHA-256 hash, used for secure boot | periph section 15, `docs/design/boot_rom_and_loader.md` section 9 |
| `pmu_apb` | `0x2000_C000` | 14 | None | `SOC_HAS_PMU` | Turns off the two blocks above with an enable, counts the WFI sleep cycles of core 1 | periph section 16 |

- By default `SOC_APB_N = 12`, `SOC_IRQ_N = 7`. With `EXTRA=1` they are 15 and 9 (`rtl/bus/soc_map.vh`).
- Turning on `SOC_HAS_SHA256` changes the boot ROM from `boot.S` to `boot_sec.S` (`Makefile`, `rtl/mem/boot_rom.v`). By default the boot ROM does not change.
