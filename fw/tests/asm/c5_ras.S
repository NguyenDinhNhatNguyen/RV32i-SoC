// c5_ras.S - calls and returns for the return address stack of the 5-stage core (rv32_ras5).
// Also valid on the 3-stage core. The prediction never changes the result, so the test checks
// that every call and return lands on the right instruction in the right order.
// STEP(k) appends the octal digit k to s1, so s1 records the exact order of the steps.
// The body runs twice (s0), the second pass with a trained BTB.
// Cases: return with an empty RAS after reset, nested calls 1 to 4 levels, recursion 6 levels
// (RAS full and overwritten), a callee that changes ra, a trained return with an empty RAS
// (after a trap) and with a wrong RAS top, calls and returns behind a load-use stall (dropped
// grant, hold slot), ECALL and misaligned load inside a callee and right before ret, an
// interrupt swept over a call chain, FENCE.I that turns a trained ret into addi, FENCE.I inside
// a callee, WFI inside a callee, x5 as link (pop, pop then push, push only, jalr imm != 0),
// lw ra right before ret, calls and returns on a wrong path, two returns 64 bytes apart, more
// returns than return table entries.
//
// Handler (uses only t3, t4, s10, s11): mcause -> s11. Exception: returns to mepc + 4.
// Interrupt: counts in s10, clears the tb interrupt level, returns to mepc.
#include "test_macros.h"

#define STEP(k)  slli s1, s1, 3; addi s1, s1, k
#define PUSHRA   addi sp, sp, -16; sw ra, 0(sp)
#define POPRA    lw ra, 0(sp); addi sp, sp, 16
#define RET_INSN 0x00008067     // jalr x0, 0(x1)
#define ADDI_S1  0x00148493     // addi s1, s1, 1

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s10, 0

    // ---- Return with an empty RAS right after reset ------------------------------------
    la   ra, 1f
    ret
    li   TESTNUM, 1
    j    fail
1:
    li   s0, 2

pass:
    la   sp, stack_top
    la   s2, rdat

    // ---- Nested calls, 1 to 4 levels -----------------------------------------------------
    li   s1, 0
    jal  ra, f1
    CHECK(2, s1, 01)
    li   s1, 0
    jal  ra, f2
    CHECK(3, s1, 0213)
    li   s1, 0
    jal  ra, f3
    CHECK(4, s1, 042135)
    li   s1, 0
    jal  ra, f4
    CHECK(5, s1, 06421357)

    // ---- Recursion 6 levels: the RAS is full and overwritten -----------------------------
    li   s1, 0
    li   a0, 6
    jal  ra, rec
    CHECK(6, s1, 102)
    li   TESTNUM, 7
    la   t2, stack_top
    bne  sp, t2, fail

    // ---- The callee changes ra: return to the real target, the next return still right ----
    li   s1, 0
    jal  ra, fbad
    j    fail
    j    fail
    STEP(2)
    jal  ra, f2
    CHECK(8, s1, 012213)

    // ---- Trained return with an empty RAS (cleared by the ECALL trap) ---------------------
    li   s1, 0
    jal  ra, g
    jal  ra, g
    ecall
    la   ra, 2f
    j    g
    j    fail
2:  CHECK(9, s1, 0333)
    // Trained return with a wrong RAS top: the top is the return address of the jal below
    li   s1, 0
    jal  ra, fw
    j    fail
fw_back:
    CHECK(10, s1, 03)

    // ---- Calls and returns behind a load-use stall (dropped grants, hold slot) ------------
    // The instruction 2 after the stalled add goes to the hold slot, the one 3 after is a
    // dropped grant. Three rounds, so the BTB holds the calls and returns in rounds 2 and 3.
    li   s8, 3
9:  li   s1, 0
    lw   s3, 0(s2)
    add  s3, s3, s3
    jal  ra, g
    lw   s3, 0(s2)
    add  s3, s3, s3
    nop
    jal  ra, g
    lw   s3, 0(s2)
    add  s3, s3, s3
    nop
    nop
    jal  ra, g
    jal  ra, gl0
    jal  ra, gl1
    jal  ra, gl1
    jal  ra, gl2
    jal  ra, gl2
    CHECK(11, s1, 033345566)
    addi s8, s8, -1
    bnez s8, 9b

    // ---- Traps inside callees and right before ret ----------------------------------------
    li   s1, 0
    jal  ra, fe
    jal  ra, fm
    jal  ra, fm2
    STEP(6)
    CHECK(12, s1, 0123456)
    CHECK(13, s11, 4)

    // ---- Interrupt swept over a call chain (delay 0 to 47 cycles) -------------------------
    li   t3, 8
    csrw mie, t3                // MSIE
    li   s5, 0
irq_loop:
    li   s1, 0
    mv   s6, s10
    slli t3, s5, 16
    ori  t3, t3, TB_IRQ_MSI
    li   t4, TB_CTRL
    sw   t3, TB_IRQ(t4)
    csrsi mstatus, 8
    jal  ra, f3
    jal  ra, f2
    li   s7, 300
3:  bne  s10, s6, 4f
    addi s7, s7, -1
    bnez s7, 3b
    li   TESTNUM, 14
    j    fail
4:  csrci mstatus, 8
    CHECK(15, s1, 042135213)
    addi s6, s6, 1
    li   TESTNUM, 16
    bne  s10, s6, fail
    addi s5, s5, 1
    li   t3, 48
    blt  s5, t3, irq_loop

    // ---- FENCE.I turns a trained ret into addi, FENCE.I inside a callee -------------------
    li   s1, 0
    jal  ra, fp
    jal  ra, fp
    la   t3, fp_ret
    li   t4, ADDI_S1
    sw   t4, 0(t3)
    fence.i
    jal  ra, fp
    jal  ra, ff
    CHECK(17, s1, 01123)
    la   t3, fp_ret
    li   t4, RET_INSN
    sw   t4, 0(t3)
    fence.i

    // ---- WFI inside a callee (MIE = 0, MSIE = 1: wakes up without a trap) -----------------
    li   s1, 0
    jal  ra, fwfi
    STEP(3)
    CHECK(18, s1, 0123)

    // ---- x5 as link register (3 rounds: the return table predicts in rounds 2 and 3) ---------
    li   s8, 3
9:  li   s1, 0
    jal  t0, h5                 // Push (x5)
    STEP(2)
    j    5f
h5: STEP(1)
    jr   t0                     // Pop (x5)
5:  jal  t0, cr1                // Push
    STEP(4)
    ret                         // Pop, back into cr1
cr1:
    STEP(3)
    jalr ra, 0(t0)              // Pop then push (rd = x1, rs1 = x5)
    STEP(5)
    CHECK(19, s1, 012345)
    addi s8, s8, -1
    bnez s8, 9b
    li   s1, 0
    la   ra, h1
    jalr ra, 0(ra)              // Push only (rd = rs1 = x1)
    STEP(7)
    jal  ra, hs
    j    fail
    STEP(3)
    CHECK(20, s1, 06723)

    // ---- lw ra right before ret ------------------------------------------------------------
    li   s1, 0
    jal  ra, fl
    STEP(2)
    CHECK(21, s1, 0112)

    // ---- Call and return on a wrong path (exit of a trained loop branch) -----------------
    // gr starts with ret, so the wrong-path call and return both reach IF before the redirect
    li   s1, 0
    li   s4, 5
6:  addi s4, s4, -1
    bnez s4, 7f
    j    8f
7:  jal  ra, gr
    STEP(3)
    j    6b
8:  jal  ra, f2
    CHECK(22, s1, 03333213)

    // ---- Two returns with the same BTB index (64 bytes apart) ----------------------------
    li   s1, 0
    jal  ra, fa
    jal  ra, fb
    jal  ra, fa
    jal  ra, fb
    CHECK(23, s1, 01212)

    addi s0, s0, -1
    bnez s0, pass
    TEST_PASS
    TEST_FAIL

// ---- Callees ---------------------------------------------------------------------------
f1: STEP(1)
    ret
f2: PUSHRA
    STEP(2)
    jal  ra, f1
    STEP(3)
    POPRA
    ret
f3: PUSHRA
    STEP(4)
    jal  ra, f2
    STEP(5)
    POPRA
    ret
f4: PUSHRA
    STEP(6)
    jal  ra, f3
    STEP(7)
    POPRA
    ret

// rec(a0): s1 += 1 on the way down and 16 on the way up
rec:
    beqz a0, 1f
    PUSHRA
    addi s1, s1, 1
    addi a0, a0, -1
    jal  ra, rec
    addi s1, s1, 16
    POPRA
1:  ret

fbad:
    STEP(1)
    addi ra, ra, 8
    ret

g:  STEP(3)
    ret
gr: ret
fw: la   ra, fw_back
    j    g

gl0:
    STEP(4)
    lw   s3, 0(s2)
    add  s3, s3, s3
    ret
gl1:
    STEP(5)
    lw   s3, 0(s2)
    add  s3, s3, s3
    nop
    ret                         // Hold slot
gl2:
    STEP(6)
    lw   s3, 0(s2)
    add  s3, s3, s3
    nop
    nop
    ret                         // Dropped grant

fe: STEP(1)
    ecall
    STEP(2)
    ret
fm: STEP(3)
    lw   s3, 1(s2)              // Load misaligned, skipped by the handler
    STEP(4)
    ret
fm2:
    STEP(5)
    lw   s3, 1(s2)              // Traps while the ret behind it is in the pipeline
    ret

fp: STEP(1)
fp_ret:
    ret                         // Replaced by addi s1, s1, 1 at run time
    ret
ff: STEP(3)
    fence.i
    ret

fwfi:
    STEP(1)
    li   t3, (30 << 16) | TB_IRQ_MSI
    li   t4, TB_CTRL
    sw   t3, TB_IRQ(t4)
    wfi
1:  lw   t3, TB_IRQ(t4)         // WFI is a nop without sleep: wait for the level
    beqz t3, 1b
    sw   zero, TB_IRQ(t4)
    lw   t3, TB_IRQ(t4)
    lw   t3, TB_IRQ(t4)
    STEP(2)
    ret

h1: STEP(6)
    ret
hs: STEP(2)
    jalr x0, 4(ra)              // Pop with imm != 0, never in the BTB

fl: PUSHRA
    STEP(1)
    jal  ra, f1
    addi sp, sp, 16
    lw   ra, -16(sp)
    ret

    .balign 64
fa: STEP(1)
    ret
    .balign 64
fb: STEP(2)
    ret

handler:
    csrr s11, mcause
    bltz s11, 1f
    csrr t3, mepc
    addi t3, t3, 4
    csrw mepc, t3
    mret
1:  addi s10, s10, 1
    li   t3, TB_CTRL
    sw   zero, TB_IRQ(t3)
    lw   t4, TB_IRQ(t3)
    lw   t4, TB_IRQ(t3)
    mret

TEST_DATA_BEGIN
rdat:
    .word 5
    .balign 16
stack:
    .space 256
stack_top:
