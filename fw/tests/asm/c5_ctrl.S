// c5_ctrl.S - control flow, exceptions and fetch of the 5-stage core (R04 H1, H3, H5).
// Also valid on the 3-stage core.
// Cases: taken branch to a misaligned target traps (mcause 0, mtval = target), the same
// branch not taken does not trap, JALR clears bit 0, JALR to target + 2 traps, fetch
// outside IMEM traps (mcause 1, mtval = PC), a load with a bus error does not write rd and
// the younger store does not happen, a store with a bus error kills the younger load,
// self-modifying code with FENCE.I, a trained loop branch, ECALL.
//
// Handler (uses only s9, s11): mcause -> s11, mtval -> s9, returns to s6.
#include "test_macros.h"

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    la   x1, cdat

    // ---- Taken branch, misaligned target: trap at the branch ------------------------
    li   s11, -1
    la   s6, 1f
c_br_taken:
    .word 0x00000363            // beq x0, x0, .+6
    nop
    nop
1:  CHECK(2, s11, 0)
    la   t1, c_br_taken
    addi t1, t1, 6
    li   TESTNUM, 3
    bne  s9, t1, fail

    // ---- Same branch not taken: no trap ---------------------------------------------
    li   s11, -1
    .word 0x00001363            // bne x0, x0, .+6 (not taken)
    CHECK(4, s11, -1)

    // ---- JALR clears bit 0 -----------------------------------------------------------
    la   t1, 2f
    addi t1, t1, 1
    jalr x0, 0(t1)
    li   TESTNUM, 5
    j    fail
2:

    // ---- JALR to target + 2: trap, mtval = target + 2 ---------------------------------
    li   s11, -1
    la   s6, 3f
    la   t1, 3f
    addi t1, t1, 2
    jalr x0, 0(t1)
    nop
3:  CHECK(6, s11, 0)
    li   TESTNUM, 7
    bne  s9, t1, fail

    // ---- Fetch outside IMEM: instruction access fault, mtval = PC ---------------------
    li   s11, -1
    la   s6, 4f
    li   t1, 0x05000000
    jalr x0, 0(t1)
    nop
4:  CHECK(8, s11, 1)
    li   TESTNUM, 9
    li   t1, 0x05000000
    bne  s9, t1, fail

    // ---- Load bus error: rd unchanged, the younger store does not happen ---------------
    li   s11, -1
    li   x10, 0x1111
    li   x11, 0x2222
    sw   x0, 0(x1)
    li   x20, 0x50000000        // Not mapped in tb_core: the response has err = 1
    la   s6, 5f
    lw   x10, 0(x20)
    sw   x11, 0(x1)             // Must not reach memory
    nop
5:  CHECK(10, s11, 5)
    CHECK(11, x10, 0x1111)
    lw   x12, 0(x1)
    CHECK(12, x12, 0)

    // ---- Store bus error: the younger load does not write rd ---------------------------
    li   s11, -1
    li   x12, 0x3333
    la   s6, 6f
    sw   x11, 0(x20)
    lw   x12, 0(x1)
    nop
6:  CHECK(13, s11, 7)
    CHECK(14, x12, 0x3333)

    // ---- Self-modifying code: store, FENCE.I, run the new instruction -----------------
    la   t1, patch
    li   t2, 0x02a00513         // addi x10, x0, 42
    sw   t2, 0(t1)
    fence.i
    li   x10, 0
    jal  ra, patch
    CHECK(15, x10, 42)

    // ---- Backward loop branch (trains the BTB, then mispredicts at the exit) -----------
    li   x10, 0
    li   x11, 20
7:  addi x10, x10, 1
    bne  x10, x11, 7b
    CHECK(16, x10, 20)

    // ---- ECALL ---------------------------------------------------------------------
    li   s11, -1
    la   s6, 8f
    ecall
    nop
8:  CHECK(17, s11, 11)

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s11, mcause
    csrr s9, mtval
    csrw mepc, s6
    mret

patch:
    addi x10, x0, 1             // Replaced by addi x10, x0, 42 at run time
    ret

TEST_DATA_BEGIN
cdat:
    .word 0
    .word 0
