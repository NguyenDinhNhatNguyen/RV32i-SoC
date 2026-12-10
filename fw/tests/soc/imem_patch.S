// imem_patch.S - self-modifying code with FENCE.I on tb/soc/tb_soc.v (docs/report/core.md
// section X.8). The BTB keeps the target of a JAL by its full PC and is cleared only by FENCE.I,
// so software must run FENCE.I after a store to IMEM. This test checks that way:
//   1. The JAL at patch_site jumps to target_a (a0 = 1). Called 8 times, so the BTB holds it.
//   2. The software encoder gives back the original word of the JAL (checks the encoder).
//   3. sw a new JAL to target_b over it, FENCE.I: 8 calls give a0 = 2.
//   4. sw a non-jump (addi a0, zero, 3) over it, FENCE.I: 8 calls run on to the ret after it.
//   5. sw the original JAL back, FENCE.I: 8 calls give a0 = 1 again.
// Any trap ends the test with FAIL.
#include "test_macros.h"

    .option norelax

#define ADDI_A0_3   0x00300513          // addi a0, zero, 3

// Call patch_site 8 times, every call must give a0 = exp. Uses a3, a0, ra.
#define CALL8(n, exp)            \
    li   TESTNUM, n;             \
    li   a3, 8;                  \
1:  jal  ra, call_patch;         \
    li   x7, exp;                \
    bne  a0, x7, fail;           \
    addi a3, a3, -1;             \
    bnez a3, 1b

// rd = JAL x0 with offset off (J-type). Uses t1.
.macro ENC_JAL rd, off
    li   \rd, 0x6F
    srli t1, \off, 20
    andi t1, t1, 1
    slli t1, t1, 31
    or   \rd, \rd, t1
    srli t1, \off, 1
    andi t1, t1, 0x3FF
    slli t1, t1, 21
    or   \rd, \rd, t1
    srli t1, \off, 11
    andi t1, t1, 1
    slli t1, t1, 20
    or   \rd, \rd, t1
    srli t1, \off, 12
    andi t1, t1, 0xFF
    slli t1, t1, 12
    or   \rd, \rd, t1
.endm

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    la   s0, patch_site
    lw   s1, 0(s0)                      // Original JAL to target_a

    CALL8(1, 1)

    la   t0, target_a
    sub  t0, t0, s0
    ENC_JAL s2, t0
    li   TESTNUM, 2
    bne  s2, s1, fail

    la   t0, target_b
    sub  t0, t0, s0
    ENC_JAL s2, t0
    sw   s2, 0(s0)
    fence.i
    CALL8(3, 2)

    li   t0, ADDI_A0_3
    sw   t0, 0(s0)
    fence.i
    CALL8(4, 3)

    sw   s1, 0(s0)
    fence.i
    CALL8(5, 1)

    TEST_PASS
    TEST_FAIL

handler:
    j    fail

call_patch:
    li   a0, 0
patch_site:
    j    target_a
    ret                                 // Reached only when the site holds a non-jump
target_a:
    li   a0, 1
    ret
target_b:
    li   a0, 2
    ret

TEST_DATA_BEGIN
