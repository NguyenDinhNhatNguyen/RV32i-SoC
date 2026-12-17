# RV32I core design decision log

Each entry gives the context, the choice, the reason and the rejected alternatives. Entries are numbered in increasing order and old entries are never deleted. If a decision changes, a new entry is added that says "replaces D-xxx".

Copied from the core design log when the core was integrated into this repo. Entry numbers are kept. D-001 (location of the Lab accelerator RTL), D-005 (home machine environment) and D-013 (accelerator wrapper) are not part of the core and were not copied. "Section x.y" refers to a section of `docs/spec/core.md`.

---

## P1 – Project skeleton

### D-002. Constants use prefixed `` `define ``, not `localparam`

- **Context:** The core constants must live in `rtl/core/rv32_defs.vh`, with no bare numbers in the logic.
- **Choice:** `` `define `` macros with the prefix `RV_` and an include guard. The `.vh` file has no `` `timescale `` or `` `default_nettype `` because it is included in the middle of a `.v` file (which already has them).
- **Reason:** A `localparam` in an include file is declared again in every module, and a module that uses only some of them gets `UNUSEDPARAM` with `verilator -Wall` (violating 0 warnings). Macros do not have this problem, and the prefix avoids global name clashes.
- **Rejected:** SystemVerilog `package` (the RTL must be Verilog-2001), `localparam` with waivers (many pointless waivers).

### D-003. Lint strategy

- **Context:** Linting is needed from the time there are only small blocks, before `rv32_core` exists.
- **Choice:** `make lint-core` runs `verilator --lint-only -Wall` for **each** module in `rtl/core`, each module as its own top, with `rtl/core` as `-y`. `rv32_core` is linted together with the whole hierarchy. A module with `ENABLE_*` parameters is linted with every value declared in `CORE_LINT_CFG_<module>` (currently `rv32_core` and `rv32_decoder` with `ENABLE_M=0/1`). Verilator warnings are errors (default), so "pass" means 0 warnings.
- **Reason:** Linting each module catches unused inputs that linting from the top can hide through parameters.
- **Rejected:** Linting the top only.

### D-004. Parameter configurations for unit tests

- **Choice:** `CORE_UNIT_CFG_<tb>` in the Makefile lists the parameter sets. Each set is compiled separately with `iverilog -P<tb>.<P>=<V>`. A testbench passes when the log has a line starting with `PASS` and no `FAIL` line.
- **Reason:** One testbench serves both ENABLE_M=0 and 1, with no duplicated file.

---

## P2 – Basic blocks of the core

### D-006. ALU operation encoding = `{instr[30], funct3}`

- **Choice:** `RV_ALU_*` is 4 bits, bit 3 is the "alt" bit (SUB/SRA), bits 2:0 are funct3. ADD=0000, SUB=1000, SLL=0001, SLT=0010, SLTU=0011, XOR=0100, SRL=0101, SRA=1101, OR=0110, AND=0111.
- **Reason:** The decoder almost wires the instruction bits straight through, so the decode logic is minimal. For OP-IMM only, `instr[30]` is used when funct3=101 (for ADDI, bit 30 is an immediate bit and must not become SUB).
- **Rejected:** One-hot encoding (wider, no timing benefit for a 10-operation ALU).

### D-007. The ALU computes addresses and jump targets, the branch comparison is separate

- **Choice:** The ALU (ADD operation) computes the load/store address (rs1+imm), the JALR target (rs1+imm), the JAL/branch target (pc+imm), LUI (0+imm) and AUIPC (pc+imm). The branch condition comes from a separate comparator in `rv32_core`. The link address written to rd by JAL/JALR is PC+4 (`RV_WB_PC4`), computed by the core with a separate constant adder. The core clears bit 0 of the JALR target.
- **Reason:** Branch instructions use the ALU for nothing else, so the adder is shared, which saves area. The separate comparator runs in parallel with the target adder, not in series (critical path 2 in section 4.5).
- **Rejected:** Using the ALU SUB for the branch comparison and adding a separate target adder (the zero-detect after the subtractor lengthens the critical path and an extra adder is still needed).
- **ALU details:** SUB, SLT and SLTU share one 33-bit subtractor. SLTU = borrow bit. SLT = borrow when the signs are equal, otherwise the sign of a. Shifts use only `b[4:0]`.

### D-008. Decoder outputs

- **Choice:** The decoder outputs: the register fields, `funct3_o` (shared by the branch condition, load/store size and sign, CSR operation and M operation), `csr_addr_o`, `imm_type_o`, the ALU operand selects (`RV_ALU_A_RS1/PC/ZERO`, `RV_ALU_B_RS2/IMM`), `wb_sel_o` (`ALU/PC4/LOAD/CSR`, the M-unit result is muxed into the ALU branch already in EX), the flags `branch/jal/jalr/load/store/md/csr/csr_we/ecall/ebreak/mret/wfi/fence_i`, `illegal_o` and `rd_we_o`.
- **`rd_we_o` is already 0 when rd = x0:** the forwarding logic and the register file write only need to look at `rd_we`.
- **When `illegal_o=1`:** every flag with a side effect is forced to 0 inside the decoder, so the core handles a single signal.
- **FENCE:** executes as a NOP, so it has no flag of its own (not illegal, writes nothing).

### D-009. Scope of the illegal check in the decoder

- **Choice:** The decoder reports illegal for: `instr[1:0] != 11` (no C extension), unsupported opcodes, reserved funct3 in JALR, BRANCH, LOAD, STORE, MISC-MEM and SYSTEM (funct3=100), wrong funct7 in OP/OP-IMM (including SLLI/SRLI/SRAI with `shamt[5]=1`), and M instructions when `ENABLE_M=0`. In SYSTEM with funct3=000, only the exact words ECALL, EBREAK, MRET and WFI are accepted (SRET, URET, DRET, SFENCE.VMA, and ECALL with rd or rs1 ≠ 0 are all illegal).
- **FENCE/FENCE.I:** only funct3 is checked. rs1, rd and imm are ignored, following the forward-compatibility requirement of the Unprivileged specification (fence.tso and every pred/succ combination are valid).
- **CSR:** the existence of a CSR address and writes to read-only CSRs are checked only in `rv32_csr` (P4), because whether a write happens must be known. The decoder provides `csr_we_o`: CSRRW/CSRRWI always write, CSRRS/CSRRC/CSRRSI/CSRRCI write only when the rs1/uimm field ≠ 0 (section 4.7).

### D-010. Immediate generator

- **Choice:** `rv32_imm_gen` takes `instr[31:7]` and `imm_type` from the decoder. There are 6 formats: I, S, B, U, J and Z (CSR uimm = rs1 field zero-extended).
- **Reason:** The opcode is not needed (already decoded), so the port has no spare bits (avoiding `UNUSEDSIGNAL`). The Z format lets CSR*I share the immediate path.

### D-011. Register file

- **Choice:** 31 flop registers (x0 is not stored and reads as 0), each with an asynchronous reset to 0 and its own write enable (one-hot decode from rd). Two combinational read ports, with no internal write-to-read bypass.
- **Reason:** Deterministic reset for GLS. A separate enable per register lets Genus gate the clock by group. Bypassing is done by the WB→EX forwarding network of the core (section 4.5). A bypass inside the regfile would duplicate that function and lengthen critical path 2.
- **Rejected:** A `reg` array written in a `for` loop with reset (some Verilator versions report `BLKLOOPINIT`/`MULTIDRIVEN`), a regfile built from SRAM or latches (needs a macro, cannot be reset).

### D-012. Unit test method

- **ALU:** the reference model is written differently from the RTL (`$signed` compare, SRA by mask), with hand-written boundary vectors with known results, a sweep of all 64 shift values on boundary operands, every pair of boundary operands, and random values biased toward boundary values.
- **Imm gen:** checked in the reverse direction. The immediate value is encoded into an instruction following the bit layout in the specification (other bits random), then compared with the output. It has min/max boundaries for each format, walking-one and random values.
- **Decoder:** the independent model is the MASK/MATCH table of riscv-opcodes together with the expected control signals per instruction name. Every word that does not match the table must be illegal. Stimulus includes every instruction with random free fields (plus rd=x0 and rs1=x0 variants), hand-written illegal and near-valid codes, random words with a valid opcode, and fully random words. Coverage is checked for every entry in the table. Runs with ENABLE_M=0 and 1. "Don't care" signals (imm_type, ALU selects, wb_sel) are compared only when the instruction uses them.
- **Regfile:** array model. Checks the value after reset, x0 ignoring writes, a new value visible only after the clock edge (no bypass), back-to-back writes, random traffic, and an asynchronous reset in mid-cycle.
- **Sensitivity check:** 9 faults were injected into copies of the RTL (ADDI becomes SUB, csr_we always 1, rd=x0 mask removed, SLLI shamt[5] accepted, SLT with the wrong sign, SRA becomes SRL, wrong bit 11 of the B immediate, x0 writable, bypass added). The testbench caught all 9.
- Every testbench accepts `+seed=`, `+n=` and `+timeout=` and prints the seed for reproduction.

---

## P3 – 3-stage core (no CSR/trap yet)

### D-014. Pipeline control

- **Stall:** `wb_wait` = WB holds a load/store that has no `d_rsp_valid_i` yet. `ex_wait` = the bus request of EX has not been accepted yet (`d_req_valid_o && !d_req_ready_i`). `pipe_stall = wb_wait | ex_wait` stalls IF and EX. WB holds its instruction only on `wb_wait`. When there is only `ex_wait`, the instruction in WB still completes and WB receives a bubble. P7 adds the M-unit wait condition to `ex_wait`.
- **Tracking the instruction in EX:** `ex_fetch_q` = in the previous cycle a granted fetch happened (`if_req_o && if_gnt_i`), with no stall and no redirect. The IMEM output counts as an instruction only when this bit is 1, so a wrong-path instruction (PC+4 after a taken jump) and an IMEM cycle taken over by the data bus both become bubbles, with no NOP mux on the instruction path.
- **Hold register:** in the first stall cycle, `if_rdata_i`/`if_err_i` are latched into `ex_instr_hold_q`/`ex_ferr_hold_q` and `ex_hold_q`=1. EX reads the hold register until the end of the stall. `if_pc_q` does not change during the stall, so in the cycle the stall ends the IMEM is reading exactly the next instruction. An instruction fetched during a stall cycle is dropped and fetched again.
- **Stall even when EX is empty:** when WB waits and EX is a bubble, IF still stalls. This is simpler (one shared stall signal) and costs at most 1 cycle in this case.
- **Redirect:** `ex_redirect = ex_go & ex_valid & ex_jump & ~ex_exc`, only in the cycle the instruction leaves EX. The jump target goes into the `if_pc_q` flop. A jump to exactly PC+4 still costs 1 cycle (the target is not compared, to save logic on critical path 2).
- **`if_req_o` = 1 constant in P3.** Making `if_req_o` depend on `pipe_stall` would wire `d_req_ready_i` combinationally to the IMEM enable pin (a long path through sys_bus/APB). P4 clears `if_req_o` during WFI sleep (the signal comes from a flop).
- **WB-stage flops** load only when there is a real instruction (`ex_go & ex_valid`). This is the enable for clock gating, and it keeps X values from the idle IMEM output out of the flops (GLS).
- **WB→EX forwarding** also takes the value when WB is a load that is still waiting. At that moment EX is stalled, `d_req_valid_o` is blocked by `wb_wait`, and branches are blocked by `ex_go`, so the old value has no side effect.
- **Rejected:** an IF/EX instruction register (adds one stage, contrary to section 4.3), replaying `ex_pc` onto the IMEM during a stall instead of the hold register (the IMEM address would pass through a combinational mux from `ready`).

### D-015. Data bus request from the core

- `d_addr_o` is the full byte address (the slave uses `addr[31:2]` and `be`). `d_be_o` is meaningful for reads too (by size), so that `apb_bridge` can reject byte/half accesses by checking `be != 4'b1111`.
- Write data is **replicated** onto every lane (`{4{rs2[7:0]}}`, `{2{rs2[15:0]}}`) instead of shifted. The lane selected by `be` is always right, so no shifter is needed. Section 4.6 only requires the data to be in the right byte lane.
- `d_req_valid_o = ex_valid & (load|store) & ~ex_exc & ~wb_wait`: it depends combinationally on `d_rsp_valid_i` (rule 3, a new request is issued in the same cycle as the response) but not on `d_req_ready_i` (rule 5). A misaligned instruction does not issue a request.
- A store completes in WB when `rsp_valid` arrives (so P4 can catch `err` as a store access fault). A load with `err` does not write rd.

### D-016. Instructions not yet executed in P3 and exceptions

- **Context:** P3 has no CSR/trap yet, and the specification allows SYSTEM instructions to stop the simulation.
- **Choice:** EX detects exceptions in the priority order of the Privileged specification (instruction access fault > illegal > EBREAK > ECALL > instruction misaligned (jump target with bit 1 set) > load misaligned > store misaligned) and tags `wb_exc_q`/`wb_cause_q`. CSR instructions, MRET, WFI, FENCE.I and RV32M tag `wb_unsup_q`. A tagged instruction does not write rd, does not issue a bus request and does not redirect. `tb_core` stops (FAIL) when such an instruction reaches WB.
- **Reason:** P4 only needs to add the handling in WB (CSR, trap, redirect from WB). The detection path in EX already exists and has been checked.
- **Ports not present in P3:** `irq_*_i`, `mtime_i`, `core_sleep_o` and the parameter `ENABLE_WFI_SLEEP` are added in P4 together with the logic that uses them (an unused port or parameter would produce `UNUSED*` with `-Wall`).
- **Lint waiver:** the signals used only from P4 (`ex_csr_addr`, `ex_csr_we`, `wb_pc_q`, `wb_instr_q`, `wb_exc_q`, `wb_cause_q`, `wb_unsup_q`, `wb_retire`) are gathered in `wire unused_p4`. Verilator by default ignores signals whose name contains `unused`, so this is the only waiver. The waiver has a reason comment in the RTL and is removed step by step as P4 uses the signals.

### D-017. `tb_core`

- **Memory:** IMEM and DMEM are `sram_1rw_model`. IMEM is shared by the instruction port and the data bus like `imem_port`: a data request to IMEM (even during a wait state) makes `if_gnt=0`. A fetch outside IMEM → `if_err`. Data: IMEM, DMEM, UART DATA (prints the character at once), anything else returns `err`.
- **Simulated slow bus:** `+if_stall=%` (no fetch grant), `+d_stall=%` (`d_req_ready=0`), `+rsp_delay=N` (response delayed by an extra 0..N cycles, the SRAM data is latched in the cycle after acceptance). Random decisions change on the falling edge, with a fixed seed.
- **Protocol checks:** a request must stay unchanged while `ready=0` (rule 1), no second request while a response is pending (rule 3), no X on `valid`, address or write data, no X written to rd, a load/store completes only in the cycle with `rsp_valid`.
- **`+strict_timing`** (run without stall): between two consecutive completed instructions there must be exactly 1 bubble after a really taken jump (taken from `ex_redirect`, so a jump to PC+4 still counts), exactly 1 bubble after a data access to IMEM, and 0 otherwise. This proves there is no load-use stall, back-to-back loads every cycle, and a branch penalty of exactly 1 cycle.
- **Finish:** a store to `tohost` completes in WB. Prints the cycle count, instruction count and CPI. `+trace` prints a trace in the Spike commit log format (`core 0: 3 pc (instr) xN value`), taken by hierarchical reference.
- `make fw-core`: each test × `ENABLE_M` = 0/1 × 4 modes (nominal with strict timing, 3 stall sets with different seeds).

### D-018. Software build for the assembly tests

- `fw/common/link.ld` follows the layout of section 10.1 exactly (C firmware can reuse it, adding crt0). `.data` has load address = run address in DMEM, and the testbench loads `dmem.hex` directly.
- `scripts/elf2hex.py` reads ELF32 itself (no pyelftools needed), places sections by VMA, takes the base and region sizes from `tb/core/core_tb_map.vh` (D-020), writes the whole region (padded with 0) so that `$readmemh` gives no warning, and prints `tohost=<hex>`.
- `tb/models/sram_1rw_model.v`: the initial content is 0 before the file is loaded (closer to hardware after bootloader/crt0 than X propagating into branches). On a write, `rdata_o` keeps the old value. The plusarg name for loading the file is the parameter `INIT_PLUSARG`.
- Assembly tests use riscv-tests style macros (`fw/tests/asm/test_macros.h`). The expected values of the auto-generated part of `smoke.S` were computed by an independent Python model when the test was written, and written directly into the file.

### D-019. P3 verification evidence

- `smoke.S` (about 550 checks: every RV32I instruction except SYSTEM/FENCE.I with boundary operands, link addresses and JAL/JALR targets, x0, data access to IMEM) and `hazard.S` (ALU/load forwarding into rs1, rs2 or both, newest value priority, no forwarding for x0, load→load address, load→store data and address, store→load same address, branch/JALR using a load result, wrong-path instructions with no effect, consecutive jump chains, a linked-list loop).
- 17 faults were injected into copies of the core (rs1/rs2 forwarding removed, forwarding even when rd_we=0, wrong-path instruction not squashed, hold register removed, request issued while a response is pending, WB not cleared on `ex_wait`, BGE becomes BGEU, JALR keeps bit 0, link = pc, redirect during a stall, PC increments without a grant, rd written before the response, LH zero-extends, SB does not replicate lanes, SH wrong lane, wrong load shift) and 5 faults into `rv32_lsu_align`. `make fw-core` and `tb_rv32_lsu_align` caught all 22. Faults that show up only with a slow bus (hold register, redirect during a stall) were caught only in stall mode, as expected.

---

## Integration into the project repo

### D-020. File locations and address map for tb_core

- **Context:** The core was moved into the project repo. The repo has its own structure (`fw/` instead of `sw/`, testbenches and simulation models in `tb/`). The earlier version took the address regions from `rtl/soc/soc_defs.vh`, a file that also holds the peripheral and accelerator register maps. The accelerator register map in it differs from `rtl/accel/accel_wrapper.v` and `fw/accel.h` of the project.
- **Choice:**
  - `rtl/core/*` is kept as is. Unit tests are in `tb/unit/tb_rv32_*.v`, `tb_core` and its header are in `tb/core/`, `sram_1rw_model` is in `tb/models/`, assembly tests are in `fw/tests/asm/`, `link.ld` is in `fw/common/` and `elf2hex.py` is in `scripts/`.
  - `soc_defs.vh` is not copied. It is replaced by `tb/core/core_tb_map.vh`, which contains only what `tb_core` and `elf2hex.py` need: base and size of IMEM and DMEM, and the UART DATA address. The macros have the prefix `CORE_TB_` so they do not clash with a later SoC header.
  - Makefile targets have their own prefix (`lint-core`, `unit-core`, `fw-core`, `clean-core`) and variables have the prefix `CORE_`. They are only appended at the end of the Makefile and a line is added to `make help`, with no change to existing targets. The core recipes need bash, so `SHELL` is set only for these targets.
  - Simulation results go to `tb/unit/out/core` and `tb/core/out`, already covered by the `tb/**/out/` pattern in `.gitignore`.
  - Code comments follow the repo convention. The RTL and testbench logic is unchanged, except for renaming the address macros in `tb_core`.
- **Reason:** The full SoC address map belongs to the bus/memory part and the accelerator part. Copying `soc_defs.vh` as is would create a second source that conflicts with the project accelerator RTL. When a shared SoC header exists, `core_tb_map.vh` only needs to match it or point to it.
- **Rejected:** Copying `rtl/soc/soc_defs.vh` as is (conflicts with the accelerator map and overlaps other parts), putting the address regions in `rtl/core` (the core does not depend on the address map, it only has `RESET_PC`).

---

## P4 – CSR, trap, interrupts, WFI

### D-021. `rv32_csr` block with a check port in EX and a read/write port in WB

- **Context:** Section 4.7 makes CSR instructions execute in WB. D-009 leaves the CSR address check to `rv32_csr`.
- **Choice:** `rv32_csr` has two ports. The check port (combinational) takes `ex_csr_addr` and `ex_csr_we` from the decoder and reports a nonexistent CSR or a write to the read-only range `addr[11:10]=11`. This error is merged into the illegal of EX, so it takes the same exception path as every other error. The read/write port uses the address `wb_instr_q[31:20]`, reads the old value and writes according to RW/RS/RC in WB. The old value goes into `wb_rd_data`, so it is forwarded to EX like an ALU result.
- **Reason:** Detecting in EX keeps the model of D-016, "the exception is tagged in EX and handled in WB". WB needs no extra trap condition, so `d_req_valid_o` does not depend on the CSR decode result.
- **Rejected:** Checking in WB (adds a trap source in WB, lengthens the path `wb_redirect` → `d_req_valid_o`), reading the CSR in EX (a CSR instruction writing in WB in the same cycle would need its own bypass, and counters change every cycle).
- **Timing to watch:** The forwarding path now has an extra CSR read mux (about 23 sources) from the `wb_instr_q` flop. It is shorter than critical path 1 (DMEM clk→Q → alignment) but must be checked at synthesis.

### D-022. Values carried to WB and mtval

- **Choice:** `wb_result_q` carries extra information, with no new 32-bit flop.
  - CSR instruction: the write operand (`funct3[2] ? uimm : rs1`).
  - JAL/JALR with an exception: the jump target with bit 0 cleared, instead of PC+4.
  - Load/store and branch: the ALU result (address, target).
- **mtval:** illegal = instruction code (`wb_instr_q`), instruction access fault = PC, misalignment and access fault of load/store = `wb_result_q`, ECALL, EBREAK and interrupts = 0. This matches section 4.8. EBREAK changes to PC in D-035.
- **mcause** stores bit 31 and a 5-bit code (WLRL, only valid values 0..11 need to be kept). **mtvec** resets to 0, direct mode. **mepc** and **mtvec** do not store bits 1:0.
- CSRs outside the table of section 4.7 (mstatush, mcounteren, mcountinhibit, PMP, debug, S/U CSRs) are illegal. The riscv-tests env `p` tolerates this because it always sets `mtvec` before touching those CSRs.

### D-023. Redirect from WB

- **Choice:** `wb_redirect = trap | MRET | FENCE.I | WFI (when ENABLE_WFI_SLEEP=1)`, only in the cycle the instruction leaves WB. Target: `mtvec` (trap), `mepc` (MRET), PC+4 (FENCE.I, WFI). It has priority over `ex_redirect` at `if_pc_q`. The instruction in EX is squashed (`wb_valid_q` does not load), the instruction being fetched is squashed (`ex_fetch_q`), and `d_req_valid_o` is blocked combinationally by `wb_redirect`.
- **Bus rule 1 is not violated:** `wb_redirect` happens only in the first cycle of an instruction in WB, or in the cycle with its own response. Before that, the request of EX was already blocked by `wb_wait`, so no request of EX is in a wait state when it is squashed.
- **Consequence:** `d_req_valid_o` depends combinationally on `d_rsp_err_i` (a bus error becomes a trap). The dependence on `d_rsp_valid_i` has existed since P3, and rule 5 forbids only a dependence on `ready`.
- **Penalty:** 2 empty cycles after an instruction that redirects from WB. tb_core checks exactly this number in nominal mode (D-028).
- **FENCE.I:** In the tb and the SoC, an IMEM write goes through the same port as instruction fetch, so an instruction fetched after a store always sees the new value. The redirect still follows the specification and is a safety condition when another IMEM write source exists.
- `minstret` increments when an instruction leaves WB without a trap. A trapped instruction (including one that is interrupted) does not count.

### D-024. Interrupts

- **Choice:** `ex_irq = ex_valid & MIE & (mip & mie != 0) & ~wb_irq_block & ~ex_req_wait_q`. An interrupted instruction is not executed, issues no bus request, does not redirect and does not write rd. The interrupt code (MEI > MSI > MTI) is latched into `wb_cause_q` when the instruction leaves EX, because the interrupt line may drop before the instruction reaches WB.
- **`wb_irq_block`:** WB is writing mstatus or mie. EX reads the CSR value from the flop, so in that cycle it still sees the old value. The block keeps the instruction right after `csrci mstatus, MIE` from being interrupted. When MIE is enabled, the interrupt is taken at the latest at the second instruction after the enabling instruction (the `irq` test checks this). **Replaced by forwarding in D-038.**
- **`ex_req_wait_q`:** In the previous cycle, the bus request of the instruction in EX was already shown but not yet accepted. This instruction is not interrupted any more, because bus rule 1 forces the master to keep the request unchanged. The instruction completes, then the interrupt is taken at the next instruction.
- **Rejected:** Latching the interrupt decision into a flop (1 cycle later than the instruction writing mstatus/mie, so compensating logic would be needed), taking the interrupt in WB (the instruction already executed in WB would have to be squashed, which loses store precision).
- The interrupt path goes combinationally into `d_req_valid_o`. The SoC interrupt ports come from flops of Timer, UART and GPIO, so this does not form a long path.

### D-025. WFI sleep

- **Choice:** `ENABLE_WFI_SLEEP` defaults to 1. WFI in WB redirects to PC+4 and sets `sleep_q`. `if_req_o = ~sleep_q`, taken from a flop. Wake-up when `(mip & mie) != 0`, without looking at `mstatus.MIE`. While asleep, EX and WB are empty, so the pipeline flops and the regfile hold their values (enable = 0). `mcycle` and `mtime` keep running.
- After waking, the instruction at PC+4 is fetched again. If MIE=1, that instruction is interrupted with mepc = PC(WFI)+4. If MIE=0 it runs on.
- Sleep lasts at least 1 cycle even when an interrupt is already pending (the interrupt is not fed combinationally into `sleep_q`/`if_req_o`). From the moment the interrupt rises until the PC+4 instruction reaches WB takes 3 cycles.
- `ENABLE_WFI_SLEEP=0`: WFI is a NOP, with no redirect.

### D-026. Counters

- `mcycle` and `minstret` are 64 bits. An instruction writing the low half or the high half replaces the increment in that cycle (Zicntr specification, riscv-tests `instret_overflow` checks the high half too). Writing the low half does not change the high half.
- `cycle`, `instret` and the high halves are read-only aliases. `time` and `timeh` read `mtime_i` directly.

### D-027. New ports and lint waivers

- Added `irq_software_i`, `irq_timer_i`, `irq_external_i`, `mtime_i[63:0]`, `core_sleep_o` and the parameter `ENABLE_WFI_SLEEP`. The `unused_p4` waiver of D-016 is removed because every signal is now used.
- The only remaining waiver is `unused_p7 = wb_unsup_q`, the flag "RV32M instruction not executed yet", read only by tb_core. P7 removes it.
- `lint-core` runs `rv32_core` with all 4 combinations of `ENABLE_M` × `ENABLE_WFI_SLEEP`, and `rv32_csr` with `ENABLE_M=0/1`.
- `irq_cause_o` is written with `assign` instead of `always @(*)`: Icarus does not run `always @(*)` at time 0 if the inputs do not change, so the output would be X in simulation even though the logic is right.

### D-028. tb_core for P4

- **Configuration:** named `M<ENABLE_M>W<ENABLE_WFI_SLEEP>`. `fw-core` runs all 4 configurations × 4 modes.
- **Control block of the tb** at `CORE_TB_CTRL_BASE` (0x2FFF_0000, exists only in the tb): writes the level of the 3 interrupt lines with a wait cycle count, reads the sleep cycle count, reads the configuration. `mtime_i` increments every cycle.
- **A valid trap** is one taken when the program has set `mtvec`. A trap while `mtvec` is still 0 (the reset value) is a FAIL, so a P3 test with no handler still stops as soon as it meets an exception.
- **New checks:** an instruction that takes a trap must not access the bus (unless that access itself is the error), while asleep there is no fetch, no bus access and WB is empty.
- **Strict timing:** adds 2 cycles after a redirect from WB and adds the sleep cycle count. The tb infers the redirect from the instruction code (MRET, FENCE.I, WFI) and the trap flag, and does not take `wb_redirect` from the core, so that a missing redirect is caught.
- **Parallel runs:** `scripts/core_run.sh` runs one simulation, and the Makefile calls it through `xargs -P` (variable `CORE_JOBS`). Results are in `tb/core/out/<target>.summary`.
- The PASS line also prints the sleep cycle count when it is not 0.

### D-029. riscv-tests

- **Submodule** `fw/riscv-tests` pins commit `3df703cd52d5`, runs the original env `p`, and no file of the submodule is changed.
- **`fw/common/link_isa.ld`:** every section is in IMEM. `rv32ui-p-fence_i` writes instructions into `.data` and then jumps there, but the core fetches instructions only from IMEM/boot ROM (section 4.3). With `.data` in DMEM this test gets an instruction access fault. Load/store to IMEM still goes through the data bus, and DMEM is already covered by `smoke` and `hazard`.
- **`make isa-core`:** the test list comes from the directories `isa/rv32ui`, `isa/rv32mi`, `isa/rv32um` minus `CORE_ISA_SKIP`. Runs configurations M0W0 and M1W1 (each parameter has both values), 4 modes. rv32um runs only when ENABLE_M=1.
- **Excluded with a reason:** `rv32ui-p-ma_data` (needs misaligned load/store to work, contrary to section 4.1), `rv32mi-p-breakpoint` (needs a debug trigger), `rv32mi-p-pmpaddr` (needs PMP). Details are in `docs/verification/regression.md`.
- **`tb_rv32_csr`:** sweeps all 4096 addresses × read/write at the check port against the table of section 4.7 rewritten with numbers, the reset values and the interrupt priority.

### D-030. P4 verification evidence

- `make isa-core` 440/440, `make fw-core` 80/80 (5 tests × 4 configurations × 4 modes), `make unit-core` 8/8, `make lint-core` 0 warnings.
- 24 faults were injected into copies of the RTL (interrupt not blocked when writing mstatus/mie, interrupt drops a request in a wait state, interrupted instruction still issues a bus request, WB redirect does not block the bus request, instruction in EX not squashed, instruction being fetched not squashed, FENCE.I does not redirect, WFI does not sleep, wakes only when MIE=1, `if_req_o` not cleared while asleep, trapped instruction still increments minstret, load with a bus error still writes rd, mtval of a misaligned address is 0, mtval of a misaligned jump is wrong, CSR check disabled, writes to read-only CSRs allowed, wrong interrupt priority, MRET does not set MPIE, writing minstreth does not replace the increment, mcycle does not carry into the high half, RC becomes RS, bit 31 of mcause lost on interrupts, plus 2 faults that are logically equivalent). All 22 non-equivalent faults were caught. The faults "interrupted instruction issues a bus request" and "FENCE.I does not redirect" were caught only after the two checks of D-028 were added.

---

## P7 – RV32M

### D-031. `rv32_muldiv` block

- **Location:** in EX, the operands are `ex_rs1`, `ex_rs2` after forwarding. The result is muxed into `ex_result` (as noted in D-008), passes through `wb_result_q` and is forwarded like an ALU result. With `ENABLE_M=0` the block is not created (generate), and the decoder already reports illegal for M instructions.
- **2-cycle multiply:** the operands are extended to 33 bits with a sign according to the operation. Cycle 1 computes two partial products `A × B[15:0]` (49 bits) and `A × B[32:16]` (low 48 bits) and latches them into a register. Cycle 2 adds them into a 64-bit product. Each cycle has only half a multiplier, so no multicycle path is needed (section 4.9). EX stalls for exactly 1 cycle.
- **Divide 1 bit/cycle:** restoring division on absolute values, 1 load cycle, 32 steps, and the last cycle fixes the sign. EX stalls for 33 cycles. Divide by 0 and the overflow `-2^31 / -1` give the specified result without a special branch: the unsigned quotient is all ones and the sign does not change when the divisor is 0, `|-2^31| / 1 = 2^31` with a sign change is still `-2^31`, and the remainder is 0.
- **Interface:** `req_i = ex_valid & ex_md & ~ex_trap & ~wb_redirect`. An operation starts when `req_i & ~busy & ~hold_i`, with `hold_i = wb_wait` because while WB still waits for a response, the operand forwarded from the load is not yet available. `req_i = 0` (instruction squashed, took a trap or was interrupted) returns the block to idle. The block becomes idle again after the cycle `done & go`.
- **Rejected:** a 33 × 33 multiply in one cycle (the path would be twice as long and a multicycle path would have to be declared in the SDC, contrary to section 4.9), radix-4 divide (twice as fast but needs a quotient selection table, not needed at 50 MHz), non-restoring divide (saves one mux but needs a final remainder correction step).
- **Timing to watch:** cycle 1 of multiply is forward mux → 33 × 17 multiplier → flop. The absolute value of divide is forward mux → 32-bit subtractor → flop. Cycle 2 is 64-bit adder → `ex_result` mux → `wb_result_q`. Needs to be reviewed when the core is synthesized.

### D-032. Interrupt while the M-unit is running

- `ex_req_wait_q` (D-024) latches only the bus wait state (`ex_bus_wait`), not the M-unit wait time. A running divide can still be interrupted: the instruction takes the trap with mepc = its own PC, the operation is dropped and restarts from the beginning after MRET. The interrupt latency does not gain 33 extra cycles.
- The first version of P7 used `ex_wait` for `ex_req_wait_q`, so an interrupt had to wait for the divide to finish. The `muldiv` test still passed (just slower), and the fault was found by counting the mepc of the interrupts in the trace.
- Consequence: interrupts that repeat faster than about 34 cycles plus the handler time would keep a divide from ever finishing. The SoC interrupts (Timer, UART, GPIO) are much slower, so this is accepted.
- `ex_hold_q` does not latch the instruction in the `wb_redirect` cycle. In the current design `pipe_stall` is always 0 in that cycle. The extra condition makes this invariant independent of whether `md_req` blocks `wb_redirect`.
- The flag `wb_unsup_q` and the waiver `unused_p7` are removed. The only waiver left in `rtl/core` is `unused_ok` of the regfile (the enable bit of x0, present since P2).

### D-033. P7 verification evidence

- `make isa-core` 472/472 (adds rv32um 8 tests × 4 modes, nominal with strict timing). `make fw-core` 96/96 (6 tests × 4 configurations × 4 modes). `make unit-core` 9/9 (adds `tb_rv32_muldiv`). `make lint-core` 0 warnings.
- tb_core strict timing adds 1 cycle for MUL* and 33 for DIV/REM, inferred from the instruction code. An M instruction interrupted midway is not considered.
- `tb_rv32_muldiv`: 144 boundary operand pairs × 8 operations, 20000 random operations with bias, exact cycle counts (2 and 34), `hold_i`, `go_i = 0` holding the result, an operation squashed midway. The reference model uses the 64-bit multiply/divide of Verilog.
- 11 faults were injected: MULHSU treats rs2 as signed, divide by 0 flips the quotient sign, remainder sign follows the divisor, partial product shifted wrongly, 31 divide steps, not returning to idle when squashed, starts while WB waits for a load, an interrupted M instruction still holds the M-unit, `go_i` ignored, M result not selected, missing multiply stall. The system tests caught 8 faults. The two faults about `go_i` and about squashing were caught by `tb_rv32_muldiv` (inside the core `go_i = 0` does not occur when the block is done). The fault "an interrupted M instruction still holds the M-unit" only makes the interrupt wait for the divide to finish and the result is still right, so no test can catch it (like the fault met in D-032).

### D-035. mtval of EBREAK = PC

- **Choice:** EBREAK writes mtval = the PC of the EBREAK instruction itself (`wb_pc_q`), like an instruction access fault. This replaces the convention "EBREAK = 0" of D-022.
- **Reason:** The privileged specification allows both 0 and PC. Spike and Sail write PC, and the trap handler of riscv-arch-test 3.10.0 also assumes by default that the tval of a breakpoint is an address in the code region. With mtval = 0, the test `privilege/ebreak` has a signature mismatch and the handler abandons the test (docs/verification/riscof.md). The hardware only adds one label to the existing PC branch of the mtval mux.
- **Rejected:** keeping mtval = 0 and clearing the breakpoint bit in `SET_REL_TVAL_MSK` of `model_test.h`. The test runs to the end but still differs from Spike by one word, so there is no clean compliance evidence.
- Check: test 31 of `trap.S` compares mtval with the address of the EBREAK instruction. No unit test checks mtval because the mux is inside `rv32_core`.

---

## PPA – Timing and clock gating (home flow)

### D-036. Do not optimize the decision path in EX without Genus numbers

- **Context:** Timing was estimated with Yosys and OpenSTA with Nangate45 (Nangate45, Yosys and OpenSTA). The critical path for ENABLE_M=0 goes from the branch comparison and the low ALU bits through `ex_exc`, `ex_trap`, `d_req_valid_o`, `pipe_stall` to `ex_go`, then to the enable of every pipeline register. The critical path for ENABLE_M=1 is in the multiplier and in the path regfile → ALU → `wb_result_q`.
- **Tried:** a separate 2-bit adder for the low address bits (`ex_addr_lo`), and `d_req_valid_o`, `md_req` and `ex_redirect` using the exception per instruction group (`ex_ok`) instead of `ex_trap`. The trial version is formally equivalent to the original RTL (except 2 bits into `rv32_lsu_align` when the instruction is not ADD, which nobody uses), passes the whole regression, and CPI is unchanged.
- **Choice:** do not keep the RTL change, keep only the numbers.
- **Reason:** ENABLE_M=0 is about 5% faster, ENABLE_M=1 does not improve. The variation of abc for small RTL edits is about ±3%, so the benefit is unclear. The requirement is only 50 MHz and the core already has a large margin. Keeping the RTL simpler carries less risk for integration.
- **Rejected:** keeping the trial version only because M0 is a little faster (it adds a condition that relies on a property of the decoder, which whoever edits the decoder later must remember). Changing the multiplier path (already split into 2 cycles by D-031).
- Trial patch: `syn/run_timing/opt2_decision_path.patch`, kept locally and git-ignored. Re-apply it if Genus reports a setup violation on this path.

### D-037. The high half of `mcycle` and `minstret` has its own enable

- **Context:** 99.8% of the core flops already have an enable according to Yosys. But the upper 32-bit half of the two counters shared its enable with the lower half, so it was enabled every cycle (`mcycle`) or every instruction (`minstret`), and Genus clock gating could not block anything.
- **Choice:** each 32-bit half has its own always block. The high half loads only when it is written or when the low half is all ones and incrementing. The priority order is kept as before: the half that is written takes the written value, the other half holds and does not increment.
- **Reason:** about 58 flops receive the clock less often per cycle (estimated with CPI 1.2), the read value is unchanged, and timing is unchanged (the difference is within noise).
- **Rejected:** blocking the counter entirely when it is not read (breaks the specification, only `mcountinhibit` may do that). Splitting into separate `_lo_q`, `_hi_q` registers (Genus sees the same structure, it only adds new names when viewing waves). Blocking `wb_instr_q` when the instruction does not need it (`tb_core` uses `wb_instr_q` to print the instruction trace and to recognize M instructions, MRET and FENCE.I, so the testbench would have to change too).
- **Check:** formally equivalent to the old counter (Yosys `equiv_induct`, 0 unproven points, for both ENABLE_M=0 and 1). Full regression, benchmark cycle counts unchanged. Tests 83 and 84 of `trap.S` check the carry into the high half of `mcycle`.

### D-038. Forward MIE and mie for the interrupt check, WFI does not sleep when an interrupt is already pending

- **Context:** `fw/bench/accel_bench.c` waits for an interrupt with a race-free loop: `csrc MIE`, check the flag, `wfi`, `csrs MIE`, repeat. This loop never takes the interrupt. The cause is `wb_irq_block` of D-024: the instruction right after `csrs mstatus` (here the `csrc mstatus` of the next iteration) cannot be interrupted, so MIE is 1 for exactly one instruction that cannot be interrupted. WFI does not sleep forever: when the interrupt is already pending, `sleep_q` is set for 1 cycle and then cleared (the priority of `wb_wfi` is higher than the wake-up condition), so it sleeps only 1 extra cycle. The Privileged specification allows an interrupt to be taken late, but software (the wait loop above, an operating system doing `local_irq_enable` then disabling at once) needs this one-instruction window.
- **Choice:** remove `wb_irq_block`. `rv32_csr` takes `fwd_i` (WB holds a CSR write instruction, from flops only) and computes the 4 bits MIE, MSIE, MTIE, MEIE after that write from `op_i` and `wdata_i` (which is `wb_result_q`), without going through the `rdata_o` mux. `irq_take_o` and `irq_cause_o` use these bits. `irq_pending_o` (WFI wake-up) still uses the register. WFI sets `sleep_q` only when `(mip & mie) == 0`.
- **Result:** disabling interrupts still takes effect at the next instruction (as before). Enabling interrupts also takes effect at the next instruction. `csrsi mstatus` right before WFI with an interrupt already pending traps at WFI (mepc = PC(WFI)). With MIE=0 and an interrupt already pending, WFI goes on like a NOP, with 0 sleep cycles. This is correct for both `ENABLE_WFI_SLEEP=0` and 1.
- **Reason:** a CSR instruction writing in WB will complete (a faulty CSR instruction was already tagged in EX, and then WB redirects and squashes EX), so using the new value early is safe. The added path is only a few gates starting from WB flops (`wb_result_q`, `wb_instr_q`). `make sta-core-nangate` after the change (Yosys 0.33, OpenSTA 2.3.1, `-D 2000`, re-measured in WSL on 27 Oct with the same numbers): M0 2.856 ns (before 2.855), M1 3.113 ns (before 3.007, +3.5%, close to the ±3% noise of abc). Area M0 16,929 µm² (before 16,995), M1 27,876 µm² (before 28,463) (Nangate45, Yosys and OpenSTA). The critical path of M1 is `ex_hold_q` → `u_muldiv.cnt_q`, which does not start from the forwarding logic.
- **Rejected:** keeping `wb_irq_block` and requiring firmware to insert a `nop` after `csrs mstatus` (easy to forget, standard software does not do it). Latching the interrupt decision into a flop (already rejected in D-024).
- **Check:** `fw/tests/asm/wfi_pending.S` (FAIL before the fix: W=1 sleeps 1 cycle in test 2, W=0 and W=1 have the wrong mepc in test 8), `tb_rv32_csr` adds forwarding checks (clear, enable MIE, write mie, cause according to the new mie, no forwarding from another CSR). `irq.S` still checks that the instruction after `csrci mstatus` is not interrupted. The workaround `nop` in `accel_bench.c` is removed.

---

## P8 – UART bootloader

### D-039. UART bootloader in the boot ROM, selected by the strap pin `gpio_i[0]`

- **Context:** A 1 KB boot ROM (256 words) at 0x0001_0000 is the reset vector. Only the instruction fetch port can read the ROM. IMEM is writable from the data port, so `soc_top` needs no change. The constants in the ROM are the same for every simulation, but `tb_soc` (which must not be modified) runs every test through the ROM with a timeout of 200,000 cycles. Icarus runs `soc_top` at about 5,000 cycles per second (re-measured 27 Oct, `docs/evaluation/benchmarks.md`), so a timeout of 100,000 cycles already adds about 20 s to every `fw-soc` test.
- **Choice:**
  - Pure assembly, registers only, no stack, no DMEM. 127 / 256 words.
  - Strap pin `gpio_i[0]`: 0 jumps straight to 0x0 as the ROM base, 1 boots through the UART with a timeout of 1 s (50,000,000 cycles at 50 MHz, measured with `mcycle`). `mtvec` points to the IMEM jump branch while running, so a bus error when reading GPIO (a build without GPIO such as `tb_core_bus`) also jumps to IMEM. Before the jump, `mtvec` and the used registers are cleared.
  - Protocol: MAGIC (repeated until READY), SYNC, addr, len, data, CRC-32. ACK/NAK after the header and after the CRC. A wrong header gets a NAK before IMEM is written. After a NAK, wait for SYNC again, with no timeout.
  - Build parameters (`BOOT_CLK_HZ`, `BOOT_BAUD`, `BOOT_TIMEOUT`) go through `make boot-gen`, and IMEM is taken from `soc_map.vh`. `make sim-boot` also uses a simulation ROM built from the same source (timeout 20,000 cycles, BAUDDIV 1), included before `rtl/mem` through `-I`. The committed ROM still runs the strap 0 test and one load at 115200 baud.
- **Reason:** The strap keeps the old tests as fast as before (about 35 extra cycles) while silicon still has a wait window long enough for a person to press reset. It is like the BOOT0 pin of many microcontrollers. Polarity 0 = run IMEM is mandatory, because `tb_soc` has `PAD_IN[0] = 0` and `tb_core_bus` gets a bus error when reading GPIO. CRC-32 catches errors better than a byte sum, costs only 9 instructions and matches `zlib.crc32` on the PC side. NAK right after the header keeps the PC from sending the whole packet for nothing. The repeated MAGIC with gaps lets the UART receiver resynchronize if reset is released in the middle of a byte.
- **Rejected:**
  - A fixed short timeout in the ROM (100,000 cycles = 2 ms): `fw-soc` would be about 20 s slower per test, and on a board the window is too short for the user.
  - `` `ifdef `` in `boot_rom_init.vh` so that simulation uses a different timeout: simulation would differ from silicon and the file format would break.
  - Changing `tb_soc` to send something or raising its timeout: out of scope.
  - Reading `.data`/`.rodata` from the ROM: the data port cannot read the ROM, so every constant uses `li`.
  - Allowing loads into DMEM: the course requirements call for a NAK on every address outside IMEM. A program with `.data` in DMEM needs the later version.
- **Check:** `make sim-boot` 6 tests PASS (load, wrong CRC, 4 kinds of wrong address, timeout, strap 0, load at the real baud rate). With a fault injected that removes the addr + len check, `badaddr` FAILs. With the new ROM: `lint-core`, `unit-core`, `fw-core`, `isa-core`, `fw-soc` 127/127, `fw-bus` 124/124, `bench-soc`, `lint-soc`, `lint-bus` PASS. `unit-bus` FAILs in `tb_imem_port` because this testbench compares against the content of the ROM base and needs to be updated (see `docs/design/boot_rom_and_loader.md` section 8).

### D-040. The bootloader also loads DMEM, multi-segment programs

- **Context:** D-039 allows writing only IMEM, so a C program with `.rodata` and `.data` in DMEM (per `fw/common/link.ld`) cannot be loaded. New requirement: allow writing DMEM as well.
- **Choice:**
  - The header gains an entry field (4 bytes, included in the CRC). `0xFFFF_FFFF` means more segments follow: the bootloader ACKs and waits for the next SYNC. Any other value is the last packet, must be divisible by 4 and lie in IMEM, and after the ACK the bootloader jumps there.
  - Each segment must lie wholly in IMEM or wholly in DMEM (`SOC_DMEM_BASE`, `SOC_DMEM_SIZE` from `soc_map.vh`, also checked in `gen_boot_rom.py`). Every other address and any range that runs past the end of a region gets a NAK before any write.
  - `uart_pack.py` reads the ELF: each section with content is one packet, in address order, and the last packet carries the entry of the ELF. A `.bin` file still works (one packet, entry = addr).
- **Reason:** The old packet only gains 4 bytes, so the host model and `uart_pack.py` keep their structure. The entry is in the header so it is checked before writing, and a bad packet is still never run. `.bss` is not sent because crt0 clears it.
- **Rejected:**
  - A separate end packet (entry only): adds a packet type and a branch in the ROM.
  - Merging adjacent sections into a `PT_LOAD` segment: the gaps between sections (such as the 64-byte alignment of `.tohost`) would have to be sent as useless zeros.
  - Allowing the entry in DMEM: the core fetches instructions only from IMEM and the boot ROM.
- **Check:** ROM 143 / 256 words. `make sim-boot` 7 tests PASS, adding `celf` (C, 4 segments) and 4 new NAK kinds in `badaddr`.

### D-041. Branch prediction with an 8-entry BTB, enabled for the submitted version

- **Context:** every jump instruction costs 1 cycle. Data was needed to decide whether to add branch prediction. The full data is in `docs/design/branch_prediction.md`.
- **Choice:**
  - Parameter `ENABLE_BTB` of `rv32_core`: 0 no prediction, 1 BTB (`rv32_btb`, `BTB_ENTRIES` default 8, which is the default of `ENABLE_BTB`, fixed on 07 Nov), 2 static prediction (backward branches taken). The default comes from a macro in `rv32_defs.vh` so it can be enabled for `soc_top` with `-D`, with no change to `soc_top`.
  - EX still decides the branch and redirects only on a misprediction, with a penalty of 1 cycle as before. Only branches and JAL are predicted. The BTB uses a full tag and is cleared on FENCE.I, so EX only compares the direction, not the target.
  - The BTB is looked up in IF with `if_pc_q`, so `if_addr_o` still comes from a flop.
- **Reason:** the parameter value 0 keeps the verified version (Yosys proves equivalence with the old RTL). Both options were measured for real instead of chosen by feel. Result: a gain of 7 to 11%, and the 8-entry BTB adds about 4,400 µm² (Nangate45).
- **Decision for the submitted version (07 Nov):** enable the 8-entry BTB, decided before running Genus. Branch prediction is an optional feature selected in `docs/spec/requirements.md`. The SoC flow had never been run, so deciding before the Genus run costs no extra flow iteration. The 16-entry BTB and the static option are not used (`docs/design/branch_prediction.md` section 5).
- **Rejected:**
  - Static prediction through a flop: the instruction is known only in EX, in the same cycle EX decides the branch, so no cycle is gained. The static version that does gain (`ENABLE_BTB=2`) has to send the target combinationally to `if_addr_o`, creating an IMEM → IMEM path. It is kept only for comparison.
  - A shortened tag to reduce area: two PCs with the same shortened tag would hit wrongly, so EX would have to compare the whole 30-bit target and check the instruction type, adding logic on the critical path.
  - Predicting JALR, RAS: left for later if prediction is enabled.
- **Check:** `tb_rv32_btb` against a model (8 and 16 entries, FAILs when a fault is injected). All of lint, unit, isa, arch, fw-core, fw-soc, fw-bus and sim-boot PASS with `BTB=0`, 1 and 2. Table in `docs/design/branch_prediction.md` section 7.

## School flow

### D-042. Core sign-off on the server: LEC and GLS

- **Context:** first run on the server. `make synth-core` (with the 5 flop-keeping attributes below) ran on 28 Oct. `make lec-core` and `make gls-core` ran on 30 Oct on the netlist of that synthesis. The server has no git, so the fixes made there were redone in the repo. Details are in `docs/implementation/core_synthesis.md` sections 6 and 7.
- **Genus keeps every flop** (`syn/scripts/synth_core.tcl`, right before `syn_generic`): disables `optimize_merge_flops`, `optimize_merge_latches`, `optimize_constant_0_flops`, `optimize_constant_1_flops` and `delete_unloaded_seqs`. Each command is wrapped in `catch` because the attribute names may differ between Genus versions. Reason: Genus merges duplicate flops and removes constant flops, so the LEC key points do not match the RTL 1:1.
- **Conformal** (`lec/core_rtl2gate.do`):
  - Conformal 24.1 reports an error for `-incdir` in `read design`. Replaced by `add search path rtl/core -design -golden`, placed before `read design -golden`.
  - Added the flatten options `-seq_constant`, `-seq_constant_x_to 0`, `-nodff_to_dlat_zero`, `-nodff_to_dlat_feedback`, `-hier_seq_merge`, together with the existing `-gated_clock`.
  - `set analyze option -auto` is not used because it needs a Conformal_Ultra license, which the server does not have. The LEC run of 30 Oct used the dofile on the server that still had this line. The command reported a missing Conformal_Ultra error and had no effect. The dofile sets `set dofile abort off`, so the run continued and the result was not affected. The dofile in the repo has dropped this line and the server was synchronised on the afternoon of 30 Oct.
- **Dropped `.note.gnu.build-id`** in `fw/common/link_isa.ld` and `fw/boot/boot.ld` with `/DISCARD/`. The riscv gcc of Vitis on the server attaches this section by itself. The linker script has no place for it, so the linker puts it at address 0, before `_start`. The hex file then starts with `00000004 00000014 00000003 00554e47` instead of the `j` instruction, the core runs from garbage and every GLS test times out. The gcc on the home machine does not attach a build-id, so the hex at home is unchanged (md5 compared).
- **Also applied to `fw/common/link.ld` and `tb/riscof/rv32_core/env/link.ld`** (firmware, benchmark, bootloader test and riscv-arch-test). Hex and bin at home are unchanged (md5 compared).
- **Two fixes in `scripts/gls_core.sh`:**
  - The `timing` array is empty when there is an SDF. Bash 4.2 on the server with `set -u` reports an unbound variable at `"${timing[@]}"`, so it was changed to `${timing[@]+"${timing[@]}"}`.
  - The `.tohost` file is read after `cd "$OUT"`, so the relative path was wrong. Changed to `$REPO/$HEX_DIR`.
- **Result:**
  - LEC (Conformal 24.1, no Ultra): 2199 Equivalent, 0 Non-equivalent, 68 Abort. The aborted points are DFFs in the 32×32 multiply and divide block, which cannot be proven without the datapath analysis of Ultra. Mapping is complete: 2163 DFFs in golden equal those in revised, plus 58 unreachable ICG latches. The run took about 53 minutes.
  - GLS (Xcelium 24.03): 49/49 PASS (rv32ui and rv32um) on the Genus netlist with SDF, clock 20 ns. GLS checks the function of the multiply and divide block that LEC left aborted.
  - Reports and logs copied from the server: [`appendix/core_signoff/`](../../appendix/core_signoff/).
- **513611d** changed `wb_cause_q` to 4 bits, with no functional change, arch-core 21 Nov PASS on the new RTL.
- **Rejected:** editing files only on the server and copying them back by hand (easy to drift from the repo). Enabling `analyze datapath` (no license).

---

## Documentation

### D-034. Microarchitecture diagram generated by a script

- **Choice:** `docs/figures/core_microarch.svg` is generated from `docs/figures/core_microarch.py` (plain Python, hand-written coordinates). The figure is described in `docs/spec/core.md` section 4.2. Colors follow the line type: data, forwarding, PC redirect, core ports, stall.
- **Reason:** No drawing tool needs to be installed on the team machines. When the RTL changes, fixing it means editing a few lines and running again, and the diff is readable in git. The SVG displays directly on GitHub and can be inserted into reports.
- **Rejected:** draw.io (the XML source file is hard to review and an app must be installed), drawing by hand in Inkscape (costly to modify, and the exported SVG is hard to diff).
- The figure shows only the main blocks and lines. Detailed signals still come from the RTL and section 4.
