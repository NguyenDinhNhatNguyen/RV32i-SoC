# RV32I Core Oral Defense Questions

Use this for review before the defense. Each answer is short and points to a decision or a document for more reading.
"Dx" is an entry in `docs/design/core_decisions.md`, "section x.y" is a section in `docs/spec/core.md`. The full report chapter is `docs/report/core.md`. D-041 and `docs/design/branch_prediction.md` are merged into main.

## Pipeline

**1. Why 3 stages and not 5 stages?**
The synchronous-read SRAM already latches the instruction at its output, so the IMEM output acts as the IF/EX register. Merging ID, EX and MEM into one stage gives a branch penalty of only 1 cycle and no load-use stall. At 50 MHz the 20 ns cycle is long enough for the longest path. The in-house estimate is about 2.5 to 2.9 ns with ENABLE_M=0 (`docs/timing_core.md`, `docs/design/branch_prediction.md`). See D-014, sections 4.2, 4.3.

**2. Why is there no load-use stall?**
Load data goes straight from the bus output through the alignment block and is forwarded to EX in the same cycle (section 4.5). The forwarding path becomes longer, but it still has a large margin against 20 ns. `+strict_timing` in tb_core shows that back-to-back loads and load-use both have 0 bubbles (D-017).

**3. Where does the instruction in EX come from when the pipeline stalls?**
In the first stall cycle, the instruction at the IMEM output is latched into `ex_instr_hold_q`, and EX reads this hold register until the stall ends. `if_pc_q` does not change, so when the stall ends the IMEM is reading the correct next instruction (D-014, section 4.3).

**4. How many cycles is the branch penalty? Is there branch prediction?**
The RTL on main uses an 8-entry BTB by default (`ENABLE_BTB=1`). With `ENABLE_BTB=0` it always predicts not-taken. The BTB and static prediction were both tried, and the proposal is to keep the 8-entry BTB for the submitted version, see questions 33 to 37. A taken branch costs 1 cycle, including a jump to PC+4, because the target is not compared, which keeps the critical path short. Trap, MRET, FENCE.I and WFI redirect from WB, so they cost 2 cycles (D-014, D-023).

**5. Why does the IMEM address come from the flop `if_pc_q`?**
So that the jump decision and the stall signal do not go combinationally into the SRAM address pin. With the address coming from a flop, the path into the macro is short and easy to meet the macro setup (section 4.3, D-014).

**6. Does `if_req_o` depend on the stall signal?**
No. If it depended on `pipe_stall`, then `d_req_ready_i` would go combinationally to the IMEM enable pin through sys_bus and APB. `if_req_o` is 0 only during WFI sleep, and comes from the flop `sleep_q` (D-014, D-025).

**7. Where is the critical path?**
In the in-house flow, with ENABLE_M=0 the critical path is branch compare → `ex_trap` → `d_req_valid_o` → `pipe_stall` → `ex_go` → pipeline register enable. With ENABLE_M=1 the critical path is in the multiplier. A shortening of the ENABLE_M=0 path was tried, about 5% faster, but it was not kept because it is only slightly above the abc noise (D-036, `docs/timing_core.md`). The Genus `soc_top` run on 29/10 (GPDK45) gives a critical path of 17.57 ns from the CLK of the IMEM macro through the ALU to `if_pc_q[31]`, slack +2.18 ns at 20 ns, F_max about 57 MHz (`docs/implementation/timing_results.md`). This is the number when Genus only has to meet 20 ns. The cycle sweep on 30–31/10 (`docs/implementation/timing_results.md` section 4) gives a post-synthesis F_max of about 200 MHz: 5 ns passes, 4 ns misses by 0.69 ns. The critical path is still from the macro through the branch compare to `if_pc_q`, except at 8 ns where it is the multiplier `u_muldiv`. All are post-synthesis numbers, without wire delay.

## ALU, regfile, decoder

**8. Why does the ALU compute both the address and the jump target, while the branch compare is separate?**
A branch instruction does not need the ALU for anything else, so it shares the adder, which saves one 32-bit adder. The separate comparator runs in parallel with the target adder. If the ALU did SUB and then zero-detect, the two steps would be in series (D-007).

**9. Why is the regfile built from flops and not SRAM?**
It needs 2 read ports and 1 write port in the same cycle, and the course SRAM macro has only 1 read/write port (`docs/design/sram_macro_flow.md`). Flops have a defined reset for GLS and a separate enable per register so Genus can gate the clock by group. There is no internal bypass because the WB → EX forwarding network already covers it (D-011).

**10. How does the decoder handle an illegal instruction?**
Every flag with a side effect is forced to 0 when `illegal_o=1`, so the core only has to look at one signal. The decoder checks opcode, funct3, funct7, the SYSTEM codes, and M instructions when ENABLE_M=0. A non-existent CSR or a write to a read-only CSR is checked by `rv32_csr` in EX (D-008, D-009, D-021).

## Exceptions, interrupts, CSR

**11. How are precise exceptions guaranteed?**
The exception is flagged in EX and the trap is taken in WB. In the cycle when WB redirects, `d_req_valid_o` of the instruction in EX is blocked combinationally, and the instruction in EX and the instruction being fetched are flushed. So no instruction after the trapping instruction can write memory or the regfile (section 4.8, D-023).

**12. Does blocking the bus request this way break bus rule 1 (hold the request while `ready=0`)?**
No. `wb_redirect` happens only in the first cycle of an instruction in WB or in the cycle of its own response. Before that, the EX request is already blocked by `wb_wait`, so no request is in a wait state when it is flushed (D-023).

**13. What is the exception priority order?**
Following the Privileged spec: instruction access fault > illegal > EBREAK > ECALL > misaligned jump > misaligned load > misaligned store (D-016). A bus error on a load or store becomes an access fault in WB (section 4.8).

**14. At which stage is an interrupt taken?**
In EX. A valid instruction in EX is marked "interrupted": it is not executed, it issues no bus request, and when it reaches WB it takes the trap with mepc = its PC. Priority is MEI > MSI > MTI. The interrupt cause code is latched when the instruction leaves EX, because the interrupt line may drop before the instruction reaches WB (section 4.8, D-024).

**15. When WB is writing mstatus or mie, which value does the interrupt check in EX use?**
The value after that write. EX reads the CSR from a flop, so in that cycle it still sees the old value. The first version blocked interrupts entirely in this cycle (D-024). The current version forwards the 4 bits MIE, MSIE, MTIE, MEIE from WB, so both disabling and enabling interrupts take effect on the very next instruction (D-038, question 31).

**16. Can an instruction that is waiting for `ready` be interrupted?**
No. Bus rule 1 requires the master to hold a request that has already been shown, so that instruction must complete, and the interrupt is taken at the next instruction (`ex_req_wait_q`, D-024). But a running divide is still interrupted and restarts after MRET, so the interrupt latency does not grow by 33 cycles (D-032).

**17. Why does a CSR instruction execute in WB?**
If the CSR is read in EX, a CSR instruction that is writing in WB in the same cycle needs its own bypass, and the counters change every cycle. When it executes in WB, the old value goes into `wb_rd_data` and is forwarded like an ALU result (section 4.7, D-021).

**18. What is the mtval of EBREAK, and why?**
The PC of the EBREAK instruction. The spec allows both 0 and the PC. Spike writes the PC, so when 0 was written, the `privilege/ebreak` test of riscv-arch-test had a signature mismatch (D-035, `docs/verification/riscof.md`).

**19. How do the `mcycle` and `minstret` counters work, and what do they have to do with clock gating?**
They are 64 bits, and writing a half replaces the increment in that cycle (D-026). The upper half has its own enable and loads only when it is written or when the lower half overflows. So Genus can gate the clock of the 64 upper-half flops almost every cycle (D-037).

## WFI and power

**20. What does WFI do when `ENABLE_WFI_SLEEP=1`?**
WFI in WB redirects to PC+4 and sets `sleep_q`. While asleep, `if_req_o=0`, and all pipeline flops and the regfile hold their values because the enables are turned off so that Genus can gate the clock. `mcycle` and `mtime` keep running (section 4.11, D-025).

**21. When does the core wake up? What if MIE=0?**
It wakes when `(mip & mie) != 0`, without looking at mstatus.MIE, as the spec says. With MIE=1 the PC+4 instruction is interrupted with mepc = PC(WFI)+4. With MIE=0 it continues with the instruction after WFI (D-025). If an interrupt is already pending when WFI reaches WB, the core does not sleep for any cycle (D-038).

**22. Is there data showing that WFI is useful?**
The `wfi` test in nominal mode: with W1 the core sleeps 801 of 1003 cycles and runs only 177 instructions. With W0 (waiting in a loop) it runs 625 instructions in 954 cycles (`docs/verification/regression.md`). Power of polling versus WFI: [PENDING GENUS].

## RV32M

**23. Why is the multiply 2 cycles and not 1 cycle?**
A 33 × 33 multiply in one cycle is twice as long and would need a multicycle path declared in the SDC, which goes against section 4.9. It is split into two 33 × 17 products, latched into registers, and added in the next cycle. Each cycle has only half of the multiplier (D-031).

**24. How does the divider handle divide by zero and overflow?**
It is restoring, 1 bit per cycle, on absolute values. Divide by zero gives a quotient of all 1 bits and no sign change. `-2^31 / -1` gives `|-2^31| / 1 = 2^31`, and after the sign change it is still `-2^31`, with remainder 0. This matches the spec without a special branch (D-031, section 4.9).

## Bus

**25. Why use a valid/ready bus, and which rule matters most to the core?**
Valid/ready lets a slave insert wait states (SB/SH into SRAM, APB) without the master knowing in advance (section 5.1). Rule 5 forbids `req_valid` from depending combinationally on `req_ready`, so there is no combinational loop through the bus. `d_req_valid_o` depends only on `d_rsp_valid_i` (rule 3, issue a new request in the same cycle as the response) and `d_rsp_err_i` (D-015, D-023).

**26. Which lane does byte and half write data go to?**
It is replicated on all lanes (`{4{rs2[7:0]}}`, `{2{rs2[15:0]}}`) instead of shifted. The lane selected by `be` is always correct, so no shifter is needed (D-015).

## Verification

**27. What does core verification include?**
9/9 unit tests, 112/112 assembly tests (7 programs × 4 configurations × 4 modes), riscv-arch-test against Spike 55/55 and 63/63, plus fault injection to check sensitivity (D-033, `docs/verification/regression.md`, `docs/verification/riscof.md`). Those are the V1 numbers. In V2, riscv-tests 944/944 runs (4 configurations × 4 modes), `fw-core` 192/192, `make regress` 17 targets pass (`docs/report/core.md` section X.11).

**28. What is the random stall mode for?**
Three parameter sets (stall1..3) make the bus refuse instruction fetch, `d_req_ready=0`, and give random response delay. Bugs in the hold register and in redirect during a stall show up only in this mode, not in nominal mode (D-019, `Makefile` `CORE_PLUS_stall*`).

**29. How do we know the testbench is strong enough?**
Faults are injected into a copy of the RTL and the tests are rerun. In total 66 faults over 4 phases, and every non-equivalent fault was caught except 1. That fault (an interrupted M instruction still holds the M-unit) only makes the interrupt wait until the divide finishes, and the result is still correct (D-012, D-019, D-030, D-033).

**30. Why were 3 riscv-tests tests and 41 `pmp32` tests excluded?**
`ma_data` needs misaligned load/store to run correctly, and the core chooses to trap per section 4.1. `breakpoint` needs a debug trigger, and `pmpaddr` and `pmp32` need PMP and S/U-mode, while the core has only M-mode (`docs/verification/regression.md`, `docs/verification/riscof.md`).

## Interrupts and WFI (additional)

**31. Which interrupt bug was found thanks to `accel_bench`?**
The first version blocked interrupts while WB was writing mstatus. The race-free wait loop of `accel_bench` (`csrc MIE`, check the flag, `wfi`, `csrs MIE`) therefore never entered the handler: the instruction right after `csrs mstatus` is the `csrc mstatus` of the next iteration, and that instruction cannot be interrupted. The `irq` version hung. The fix forwards MIE and mie from WB and adds the test `wfi_pending.S` (FAIL before the fix, PASS after the fix) (D-038, report section X.4).

**32. Does forwarding MIE slow the core? Is it safe?**
The added path is only a few gates starting from WB flops (`wb_result_q`, `wb_instr_q`). In-house flow: ENABLE_M=0 2.856 ns (before 2.855), ENABLE_M=1 3.113 ns (before 3.007, close to the ±3% noise level), and the critical path is still in the multiplier. It is safe because a CSR instruction that has reached WB is certain to complete, and a faulty CSR instruction was already flagged in EX (D-038).

## Branch prediction

**33. Which branch prediction options were tried?**
The parameter `ENABLE_BTB`: 0 no prediction, 1 BTB with 8 or 16 entries with a 2-bit counter looked up at IF, 2 static prediction of backward branches and JAL as taken. All three decide the branch in EX, and a wrong prediction still costs only 1 cycle (D-041, `docs/design/branch_prediction.md`).

**34. Why not choose static prediction, even though it is the fastest on Dhrystone?**
The instruction is only known once it is in EX, the same EX cycle that decides the branch. To gain anything, the target must go combinationally from the IMEM output through decode and the adder back to `if_addr_o` (1.89 ns in the in-house flow). Going through a flop gives exactly the same result as the original core. An IMEM → IMEM path breaks the rule that "`if_addr_o` comes from a flop" and ties the timing of the SRAM macro to core logic (D-041).

**35. How much does the BTB gain and how much does it cost?**
8-entry BTB: CoreMark/MHz rv32im 2.755 → 2.967 (+7.7%), DMIPS/MHz 0.800 → 0.856 (+7.0%) on `soc_top`, correct predictions 39.8% → 79.8% on CoreMark rv32im. The added area is about 4,400 µm² in Nangate45 (+15% of a core with RV32M), about 480 flops. Timing has no clear change (`docs/design/branch_prediction.md` sections 3, 4).

**36. Does the submitted version enable the BTB? Why?**
Yes, with an 8-entry BTB. The team decided on 07/11, before the Genus run (STA-03 from 9/11). Branch prediction is a bonus the team chose, gaining 7 to 10%, and the first Genus `soc_top` run (29/10) already used the 8-entry BTB and met 20 ns, so deciding early costs no extra flow round. 16 entries cost twice as much for 1% more gain, and the static option creates an IMEM → IMEM path, so neither is used (D-041).

**37. Why does the BTB only need to compare direction in EX and not the target?**
The BTB stores the full tag, so a hit means it is that exact instruction. Only branches and JAL are predicted, and their targets are fixed by the PC. FENCE.I clears the whole BTB, so modified code (a bootloader loading a new program) is not predicted from the old version (D-041).

## SoC performance and accelerator

**38. Why do SB/SH add cycles on `soc_top`?**
The GPDK45 SRAM macro has no byte-write pin. `sram_wrap` must read the word, modify the byte, and write it back, which costs 1 extra cycle (bus rule 6). This is the only memory wait state. Word reads and writes add no cycles (`docs/evaluation/benchmarks.md`).

**39. Why is Dhrystone 4.9% slower on `soc_top` while CoreMark is only 0.1 to 0.3% slower?**
Dhrystone has 33 byte-store instructions per run, 31 of them in `strcpy` which copies byte by byte. 33 × 500 = 16,500 cycles, exactly the difference counted by the monitor module. CoreMark almost only writes words. DMIPS/MHz drops from 0.839 to 0.800 (`docs/evaluation/benchmarks.md`).

**40. Why is the accelerator speedup only 1.7 times with rv32im but 25 times with rv32i?**
The rv32i version multiplies with a software function, about 140 cycles per multiply-accumulate. The rv32im version uses MUL, which takes only about 9.5 cycles. The accelerator costs about 5.6 cycles per multiply-accumulate, mostly APB overhead, so it is only 1.69 times faster (`docs/evaluation/benchmarks.md`).

**41. How large is the APB overhead? How can it be reduced?**
Each 4 × 4 block takes 235 cycles, and the accelerator computes for only 12. About 95% is data transfer over APB, and reading the 16 C words alone takes 70%. Without any APB overhead the upper limit is about 51 times. Ways to reduce it: read several C elements per read, or use DMA to copy C to DMEM (`docs/evaluation/benchmarks.md`).

**42. The irq version is slower than poll, so what is irq for?**
Irq is slower by about 37 cycles per block (trap entry, handler, `mret`, wake after WFI). In return the core sleeps while the accelerator computes, the pipeline flops receive no clock when Genus gates the clock, and the core can do other work. Power gain: [PENDING GENUS].

## Bootloader

**43. How does the bootloader work and how is the mode chosen?**
A 1 KB ROM at the reset vector. If the strap pin `gpio_i[0]` = 0 it jumps straight to IMEM, if = 1 it waits for MAGIC over UART for at most 1 s. Each segment is a packet of SYNC, addr, len, entry, data, CRC-32, and the last packet carries the jump address. The ROM uses 143 / 256 words (D-039, D-040, `docs/design/boot_rom_and_loader.md`).

**44. How does the bootloader handle errors?**
A bad header (outside IMEM/DMEM, past the end of the region, misaligned, wrong entry) gets a NAK immediately, before any memory is written. A bad CRC gets a NAK after the data, a faulty packet is never executed, and the PC resends from SYNC. Garbage bytes before MAGIC or SYNC are skipped. A bus error when reading GPIO traps to the branch that runs IMEM (D-039, D-040).

**45. How long does loading a program take?**
At 115200 baud each byte takes 86.8 µs, and each packet adds 17 bytes. `hello` (24 words) takes 9.9 ms, a C program with 4 segments takes 39 ms, and a full 16 KB IMEM takes 1.42 s. The bootloader handles each byte in about 100 cycles, much faster than the 4,320 cycles of one byte on the wire (`docs/design/boot_rom_and_loader.md` section 6).

## PPA

**46. How is EPI computed?**
EPI = P / (f / CPI) = P × CPI / f. P is the average power while running CoreMark (Genus or Innovus reading VCD/SAIF), f = 50 MHz, CPI is taken on `soc_top` (1.158 with rv32im). For example P = 1 mW gives about 23 pJ/instruction. Real number: [PENDING GENUS].

**47. Why are the in-house timing numbers only a trend?**
They use Nangate45 and not GPDK45, there is no cell placement or routing, and abc varies by ±3%. Changing only `abc -fast` to `abc` made ENABLE_M=0 10.9% slower even though the RTL did not change. The official numbers (F_max, area, GE, power, EPI) wait for Genus and Innovus (`docs/timing_core.md`).

## V2: two cores, RV32IM and extension blocks

**48. A 5-stage core was built, so why is the 3-stage core still submitted?**
The 5-stage core needs more cycles: CoreMark rv32im 1,100,950 versus 934,641, which is 1.178 times (`docs/v2_cpi_estimate.md` section 8). The higher frequency does not make up for it, so performance is still lower and the area is larger. The 5-stage core is kept as the option `CORE5=1` (`docs/implementation/timing_results.md` section 8.4).

**49. Where does the 5-stage core lose cycles?**
In three places: each redirect costs 3 cycles instead of 1, there is a load-use stall, and two back-to-back memory accesses cost 1 extra cycle when `MEM_OVERLAP=0`. They were measured with the counters `mhpmcounter3` to `mhpmcounter5`, which explain all the extra cycles (V2-05, `docs/design/performance_counters.md` sections 3, 4).

**50. How does core 2 boot?**
After reset, core 2 is held in reset. Core 1 boots from ROM as usual, copies the code of core 2 into IMEM1 (`0x0000_8000`, 4 KB) over the data bus, and then writes `CORE1_CTRL.RUN = 1` in SYSCTRL. Core 2 starts at `RESET_PC` = `0x0000_8000`. The UART bootloader does not load directly into IMEM1 (`docs/spec/v2_map.md` sections 6, 7.1, `docs/verification/dual_core_tests.md` section 2.3).

**51. How does software know which core it is on?**
By the code address. `mhartid` reads 0 on both cores, because adding `HART_ID` would require editing `rv32_core.v`, which the repo rules forbid (V2-27). Core 2 fetches instructions only from IMEM1, so the programs of the two cores are fully separate (`docs/spec/v2_map.md` sections 6, 8).

**52. Without the A extension, how is an atomic spinlock done?**
The `smp_apb` hardware does it. A single `lw` from `LOCKn` both reads the old value and takes the lock: reading 0 means the lock was acquired, reading 1 means someone already holds it. `sys_bus` allows only 1 request waiting for a response, so the other core and the DMA cannot get in between. Write 0 to release. With the injected fault "read does not take the lock", both `dual_core` and `dual_bus` FAIL (`docs/spec/periph.md` section 13, `docs/verification/dual_core_tests.md` section 4).

**53. What is the difference between the mailbox and MSIP?**
The mailbox sends 1 word along with the signal, while MSIP only signals. Writing `MBOX0` sets the `FULL0` flag, which raises an external interrupt (MEI) for core 2 if enabled, and reading it clears the flag. `MBOX1` goes the other way, into IRQC bit 6 of core 1. Writing to a full box overwrites the old data, so `MBOX_STATUS` must be read first. MSIP is a bit in the Timer, raises a software interrupt (MSI), and the handler must write 0 itself to clear it (`docs/spec/periph.md` sections 1, 13).

**54. How do the two cores share the Timer?**
They share one `mtime`, but each core has its own `mtimecmp` and `msip`: `0x08` to `0x10` for core 1, `0x14` to `0x1C` for core 2. These two interrupts go directly into MTIP and MSIP of each core, not through IRQC. With `CORE1=0`, `0x14` to `0x1C` return `PSLVERR` (`docs/spec/periph.md` section 1).

**55. How many cycles do multiply and divide instructions take?**
Multiply takes 2 cycles (EX stalls 1). Divide and remainder take 34 cycles (EX stalls 33): 1 load cycle, 32 steps, 1 sign-fix cycle. The cycle count is fixed and does not depend on the operands. An interrupt arriving in the middle of a divide drops that divide and it reruns after MRET (D-031, D-032, D-033).

**56. Why is CoreMark sometimes reported as 3.210 and sometimes 2.967?**
Because of the GCC version, with the same RTL and build flags. GCC 16.1 in Docker runs 854,541 instructions, 934,641 cycles, giving 3.210 CoreMark/MHz. GCC 13.2 on WSL runs 939,989 instructions, 1,011,045 cycles, giving 2.967 (rerun at `fbf81ab`, 08/12). When reporting a number, state the GCC version and flags (report section X.11, `docs/evaluation/benchmarks.md`).

**57. Why are the 3 extension blocks off by default?**
So that the default version keeps the same boot ROM, number of APB slots (12) and number of interrupt sources (7), so the verified results are not affected. When needed, enable `EXTRA=1` or each `SOC_HAS_*`. With them off, `make regress` gives 17 targets pass, 0 fail (rerun at `133ae0b`, 10/12, with the 7 new edge tests). `make regress` also gives 17/17 with `CORE5=1` and with `EXTRA=1` (rerun at `31de447` and `82371ba`, 09/12, report section X.11). With them on, `make fw-soc EXTRA=1` gives 146 pass (before adding the 7 edge tests), 0 fail, and `make sim-boot EXTRA=1` gives 9 pass, 0 fail, 1 skip (`dual_boot` needs `CORE1=1`), rerun at `fbf81ab`, GCC 13.2.0, 08/12 (`docs/spec/v2_map.md` section 9, report section X.11).

**58. What is `SHA_ROUND_CYCLES` for?**
It selects the number of cycles per SHA-256 round. At 1 (default) it takes 64 cycles per block. At 2 the `T1` addition is latched through the flop `t1_q`, so the combinational path is shorter but it takes 128 cycles per block. Firmware does not need to change because it only waits for the `DONE` flag (`docs/spec/periph.md` section 15, `rtl/periph/sha256_apb.v`).

**59. What does the ROM `boot_sec.S` add over `boot.S`, and what are its limits?**
Before jumping, the ROM looks for the magic `"SECB"` at the start of the image. If found, it hashes the payload with `sha256_apb` and compares all 8 words. If they match, it sets `BOOT_LOCK` and jumps to the image address + `0x28`. If not, it sends NAK (UART) or stops at WFI (boot from IMEM). Limits: an image without `"SECB"` still runs as normal, and the hash sits inside the image itself, with no key. So the ROM only detects an image that is corrupted or modified, and cannot yet authenticate the publisher (`fw/boot/boot_sec.S`, `docs/design/boot_rom_and_loader.md` section 9).

## Notes for software

**60. The core has no instruction cache, so why must FENCE.I still be run after writing to IMEM?**
Because of the BTB. The BTB remembers the target of branches and JAL by PC, and is cleared only when FENCE.I reaches WB. The tag is the full PC, so on a hit EX only compares the direction, not the target (`rtl/core/rv32_btb.v:11-13`). Overwriting a jump instruction that is already in the BTB without FENCE.I gives an undefined result, for example a new JAL may still jump to the old target. The bootloader already runs `fence.i` before jumping (`fw/boot/boot.S:197`). The test `imem_patch` checks the correct procedure: patch a JAL, run FENCE.I, then check that the core follows the new target (report section X.8).

**61. Why can an interrupt handler that clears the interrupt source and re-enables MIE immediately be entered one more time? How to avoid it?**
Because the interrupt path goes through flops. With DMA, the `DONE` flag goes through the `irq` flop of `dma_apb` (`rtl/bus/dma_apb.v:194-195`), then through the `irq` flop of IRQC (`rtl/periph/irqc_apb.v:55-56`). After the `sw` that clears `DONE`, the MEI line into the core stays at 1 for 2 more cycles. If `mret` or `csrsi mstatus, MIE` takes effect within those 2 cycles, the core takes the interrupt again, and the second entry sees no source. To avoid it: after clearing, read back `STATUS` of the peripheral (or `PENDING` of IRQC) and only then enable MIE. An APB read takes several cycles, enough for the 2 flops to update. The test `irq_clear` checks this with DMA: each copy enters the interrupt exactly once.

**62. If an unsupported code, for example 31, is written to mcause, what is read back?**
It reads back exactly the value written in bit 31 and the low 5 bits, and bits 30 to 5 read 0 (`rtl/core/rv32_csr.v:256-257`). There is no trap. mcause is a WLRL field, the spec forbids software from writing an invalid code and lets hardware read back any value, so this behavior is compliant. The comment at `rv32_csr.v:68` saying "keeps only legal codes" is wrong, but the RTL is frozen so it is not edited. The test `csr_edge` checks this behavior (report section X.10).

## V2: GLS, power and frequency survey

**63. Why did the GLS with the V2-13 SDF time out?**
Because of the cell model, not the netlist. Calling `scripts/gls_soc.sh` directly loads the PDK model by default, and this model has no `specify` block, so the SDF can only assign wire delay and the CPU stalls right from the start. The log still shows 0 violations because the model has no timing checks. Three pieces of evidence: zero delay PASS, the Genus netlist with SDF also times out with the PDK model, and the `_ctrl` layout PASS when loading the Stratus model. Rerunning V2-13 with the Stratus model: 82/82 PASS at the max corner and 82/82 PASS at the min corner, 0 violations after reset release, and this time the timing checks are really on (`docs/implementation/gate_level_simulation.md` section 10).

**64. Why was the power remeasured (`MEAS_PERIOD`)?**
To test a suspicion, and the result showed the suspicion was wrong. `restoreDesign` reloads the PnR SDC, so the team worried that nets not in the SAIF were computed at 150 MHz instead of 100 MHz, which would be 1.5 times too high. After setting the measurement clock back to 10 ns, the V2-13 zero-delay CoreMark is still 1.041 mW, because the SAIF already annotated 99.5% of the nets. The real difference is in the SAIF type: with SDF it is 1.329 mW, 27.7% above zero delay, with internal +24%, switching +32%, and leakage almost unchanged. This is mostly glitch, which only simulation with delay can show, so the official number uses the SAIF with SDF (`docs/implementation/power_results.md` section 10).

**65. What is V2-F, how was the cycle time chosen, and why does it replace V2-13 only when sign-off is complete?**
V2-F is the search for the highest frequency on the same frozen RTL `31de447`, with six layout versions and Genus cycle times from 4.6 to 5.2 ns. The fastest version is `p52`, estimated at 174 MHz, then `opt52`, 172 MHz, 17 to 19% above V2-13. The team did not choose them because hold is negative in all six versions (Tempus from −0.09 to −0.53 ns), and hold does not depend on the cycle time, so lowering the frequency does not fix it. Those two versions also cost more: standard cell area is 27 to 28% larger, EPI is 25 to 38% higher, EDP is 123 and 134 versus 115 pJ·ns. V2-13 is signed off at 6.8 ns (147 MHz) with setup +0.021 and hold +0.011 ns, and has full GLS, Pegasus, LEC and IR on the same layout (`docs/evaluation/ppa_results.md` section 10). On 17/12 V2-13 was replaced by `s63eco3`: same RTL, resynthesized at 6.3 ns, signed off at 6.667 ns (150 MHz) with setup +0.022 and hold +0.019 ns, Pegasus DRC 0 and antenna 0. This is the submitted version.

**66. Where is the critical path of V2, and why not relax it with SDC?**
In V2-13: from the IMEM macro output, through the branch compare to the PC select (`if_pc_q`), and from IMEM to the multiplier/divider. In the submitted `s63eco3`: the worst path is inside the accelerator, from `state_reg[1]` of the wrapper to the accumulator register of a PE (+0.022 ns), followed by IMEM to the multiplier (+0.044 ns, `appendix/signoff_s63eco3/sta_p6p667/base/setup_top10.rpt`). A multicycle path is correct only when the destination flop waits an extra cycle. Here it does not: `p_lo_q` and `p_hi_q` load the partial products right in the `start` cycle, the first cycle of the MUL instruction in EX (`rtl/core/rv32_muldiv.v:48`, `:88-90`), and `if_pc_q` must have the correct PC at the very next clock edge. If a multicycle is declared, Tempus stops reporting errors but the chip still latches wrong values. So for V2-13 the team relaxed the cycle time: at 6.667 ns setup misses by 0.112 ns, at 6.8 ns (147 MHz) it has 0.021 ns margin and hold is still +0.011 ns. For `s63eco3` the team synthesized tighter (6.3 ns) so it meets 6.667 ns exactly. Going faster requires adding a flop stage in the RTL, but the RTL is frozen.
