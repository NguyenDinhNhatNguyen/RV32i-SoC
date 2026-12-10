// irq_storm.S - timer interrupt at every position of a mixed block on tb/soc/tb_soc.v.
// Each round arms mtimecmp one cycle later than the round before, then runs the same block:
// SB (read-modify-write in sram_wrap), an APB write and read (WDT_LOAD of SYSCTRL), DIVU, MUL
// and REMU (skipped when misa has no M), a short loop the BTB predicts, a load from IMEM, a
// store to IMEM read back, JAL and JALR. The interrupted instruction is rerun after MRET, so the
// block must still give the right values. Checks for every round:
//   - The interrupt is taken exactly once, with mcause = 0x8000_0007 (MTI).
//   - Every value in the block is right.
// At the end at least MIN_IN rounds must have been interrupted inside the block (mepc between
// block_start and block_end), so the sweep really covers the block.
// Handler (uses t3..t6 only): mcause -> s10, mepc -> s8, increments s11, turns MTI off by
// writing MTIMECMP_HI = 0xFFFF_FFFF and reads it back before MRET (the timer irq is 1 flop late).
#include "test_macros.h"

    .option norelax
    .option arch, +m

#define TIMER       0x20000000
#define T_MTIME_LO  0x00
#define T_CMP_LO    0x08
#define T_CMP_HI    0x0C
#define SYSCTRL     0x20007000
#define S_LOAD      0x10
#define CAUSE_MTI   0x80000007
#define N_ROUND     200                 // Rounds, one cycle apart
#define MIN_IN      40                  // Rounds that must land inside the block

// Wait n loops. Uses a3.
#define DELAY(n)                 \
    li   a3, n;                  \
1:  addi a3, a3, -1;             \
    bnez a3, 1b

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, TIMER
    li   s1, SYSCTRL
    la   s2, scratch
    csrr s9, misa
    srli s9, s9, 12
    andi s9, s9, 1                      // s9 = 1 with RV32M
    li   s3, 0                          // Round
    li   s4, 0                          // Rounds interrupted inside the block
    li   s11, 0
    li   t0, -1
    sw   t0, T_CMP_HI(s0)
    li   t0, 0x80
    csrw mie, t0                        // MTIE
    csrsi mstatus, 8

round:
    // Arm: mtimecmp = mtime + 1 + round. MTIME_HI stays 0 for the whole test.
    li   t0, -1
    sw   t0, T_CMP_HI(s0)
    lw   t1, T_MTIME_LO(s0)
    addi t1, t1, 1
    add  t1, t1, s3
    sw   t1, T_CMP_LO(s0)
    sw   zero, T_CMP_HI(s0)

block_start:
    // SB: read-modify-write of one DMEM word
    li   a0, 0x11223344
    sw   a0, 0(s2)
    li   a1, 0xAB
    sb   a1, 1(s2)
    lw   a2, 0(s2)
    CHECK(2, a2, 0x1122AB44)
    // APB write and read
    sw   s3, S_LOAD(s1)
    lw   a3, S_LOAD(s1)
    li   TESTNUM, 3
    bne  a3, s3, fail
    // DIVU, MUL, REMU
    beqz s9, 1f
    li   a4, 1000003
    li   a5, 7
    divu a6, a4, a5
    mul  a7, a6, a5
    remu t0, a4, a5
    add  a7, a7, t0
    li   TESTNUM, 4
    bne  a7, a4, fail
    CHECK(5, a6, 142857)
1:  // Loop with a branch the BTB predicts
    li   t0, 3
    li   t1, 0
2:  addi t1, t1, 5
    addi t0, t0, -1
    bnez t0, 2b
    CHECK(6, t1, 15)
    // Load from IMEM
    la   t2, imem_const
    lw   a0, 0(t2)
    CHECK(7, a0, 0x5A5AC3C3)
    // Store to IMEM, read back
    la   t2, imem_scratch
    sw   s3, 0(t2)
    lw   a0, 0(t2)
    li   TESTNUM, 8
    bne  a0, s3, fail
    // JAL and JALR
    jal  ra, blk_sub
    addi x7, s3, 7
    li   TESTNUM, 9
    bne  a1, x7, fail
    la   t2, blk_sub2
    jalr ra, 0(t2)
    xori x7, s3, 0x55
    li   TESTNUM, 10
    bne  a2, x7, fail
block_end:

    // Late rounds take the interrupt after the block
    li   TESTNUM, 11
    li   a4, 2000
3:  bnez s11, 4f
    addi a4, a4, -1
    bnez a4, 3b
    j    fail
4:  DELAY(40)
    li   TESTNUM, 12
    li   x7, 1
    bne  s11, x7, fail                  // Exactly one interrupt
    li   TESTNUM, 13
    li   x7, CAUSE_MTI
    bne  s10, x7, fail
    la   t0, block_start
    la   t1, block_end
    bltu s8, t0, 5f
    bgeu s8, t1, 5f
    addi s4, s4, 1
5:  li   s11, 0
    addi s3, s3, 1
    li   t0, N_ROUND
    blt  s3, t0, round

    csrci mstatus, 8
    csrw mie, zero
    li   TESTNUM, 14
    li   x7, MIN_IN
    blt  s4, x7, fail

    TEST_PASS
    TEST_FAIL

blk_sub:
    addi a1, s3, 7
    ret
blk_sub2:
    xori a2, s3, 0x55
    ret

handler:
    csrr s10, mcause
    csrr s8, mepc
    addi s11, s11, 1
    li   t3, TIMER
    li   t4, -1
    sw   t4, T_CMP_HI(t3)               // MTI off
    lw   t4, T_CMP_HI(t3)               // Read back: the irq flop has dropped before MRET
    mret

// Data words in IMEM, never executed
    .align 2
imem_const:
    .word 0x5A5AC3C3
imem_scratch:
    .word 0

TEST_DATA_BEGIN
    .align 2
scratch: .word 0
