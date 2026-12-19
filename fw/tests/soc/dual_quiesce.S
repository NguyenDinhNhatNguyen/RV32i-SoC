// dual_quiesce.S - core 1 is stopped and started again back to back while it has requests on the
// bus, on tb/soc/tb_soc.v, built only with CORE1=1. The code of core 1 is in the section .core1
// (link_dual.ld), preloaded into IMEM1 by tb_soc (+imem1).
// dual_run_toggle.S waits after every stop. Here RUN = 1 follows RUN = 0 in the next
// instruction, so an answer to the previous run of core 1 would reach the new run. At every
// start core 1 first loads 4 words with known values, and counts a wrong one in ERR.
// Then it loops on the accesses that take the longest: SB in DMEM and in IMEM1
// (read-modify-write), APB reads and loads. Core 0 stops it after a delay that changes by one
// cycle per round (N_RUN rounds), so each phase of these accesses gets hit.
//   2. Core 1 started in every round: START = round.
//   3. ERR = 0, no load of a new run got the answer of an old request.
//   4. The word next to the SB target in IMEM1 and DMEM did not change.
//   5. After the last stop nothing moves any more.
// tb/soc/dual_check.v checks the same on the bus (rules owner, orphan and c1_reset).
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_CORE1     0x20
#define TIMER       0x20000000
#define FLAG        0x10002000          // Upper half of DMEM
#define IMEM1_SB    0x00008FF0          // Scratch words at the end of IMEM1
#define N_RUN       160
// FLAG + n: 0 START, 4 ERR, 8 ready of this round, 12 BEAT, 16 SB target, 20 guard, 32..47 known

TEST_CODE_BEGIN
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s4, IMEM1_SB
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 12(s0)
    sw   zero, 16(s0)
    sw   zero, 0(s4)
    li   s5, 0x5A5A1234
    sw   s5, 20(s0)                     // Guard words
    sw   s5, 4(s4)
    li   t0, 0x11110001
    sw   t0, 32(s0)
    li   t0, 0x22220002
    sw   t0, 36(s0)
    li   t0, 0x33330003
    sw   t0, 40(s0)
    li   t0, 0x44440004
    sw   t0, 44(s0)
    li   s3, 0                          // Round
    li   s2, 1
    sw   zero, 8(s0)
    sw   s2, R_CORE1(s1)                // First start

round:
    addi s3, s3, 1
    li   TESTNUM, 1
    li   a4, 5000
1:  lw   t0, 8(s0)                      // Core 1 reached its loop in this round
    beq  t0, s3, 2f
    addi a4, a4, -1
    bnez a4, 1b
    j    fail
2:  lw   a0, 0(s0)
    li   TESTNUM, 2
    bne  a0, s3, fail
    lw   a0, 4(s0)
    CHECK(3, a0, 0)
    // Delay of (round mod 32) cycles: jump into a row of nops
    andi t0, s3, 31
    slli t0, t0, 2
    la   t1, 3f
    add  t1, t1, t0
    jr   t1
3:  .rept 32
    nop
    .endr
    sw   zero, R_CORE1(s1)              // Stop, then start again at once
    sw   s2, R_CORE1(s1)
    li   t0, N_RUN
    blt  s3, t0, round

    // The last start, then stop for good
    addi s3, s3, 1
    li   TESTNUM, 1
    li   a4, 5000
4:  lw   t0, 8(s0)
    beq  t0, s3, 5f
    addi a4, a4, -1
    bnez a4, 4b
    j    fail
5:  sw   zero, R_CORE1(s1)
    lw   a0, 20(s0)
    li   TESTNUM, 4
    bne  a0, s5, fail
    lw   a0, 4(s4)
    bne  a0, s5, fail
    lw   a1, 12(s0)
    li   a3, 200
6:  addi a3, a3, -1
    bnez a3, 6b
    lw   a2, 12(s0)
    li   TESTNUM, 5
    bne  a1, a2, fail
    lw   a0, 4(s0)
    CHECK(6, a0, 0)
    lw   a0, 0(s0)
    CHECK(7, a0, N_RUN + 1)
    TEST_PASS
    TEST_FAIL

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    lui  s0, 0x10002                    // FLAG
    lw   a0, 32(s0)                     // The first answers of this run
    lw   a1, 36(s0)
    lw   a2, 40(s0)
    lw   a3, 44(s0)
    li   t0, 0x11110001
    bne  a0, t0, c1_err
    li   t0, 0x22220002
    bne  a1, t0, c1_err
    li   t0, 0x33330003
    bne  a2, t0, c1_err
    li   t0, 0x44440004
    bne  a3, t0, c1_err
    lw   t0, 0(s0)
    addi t0, t0, 1
    sw   t0, 0(s0)                      // START + 1
    li   s1, TIMER
    li   s4, IMEM1_SB
    sw   t0, 8(s0)                      // In the loop
1:  sb   t0, 16(s0)                     // Read-modify-write in DMEM
    sb   t0, 0(s4)                      // and in IMEM1, which also stalls the fetch
    lw   t1, 0(s1)                      // APB
    lw   t2, 12(s0)
    addi t2, t2, 1
    sw   t2, 12(s0)
    sh   t2, 2(s4)
    j    1b
c1_err:
    lw   t0, 4(s0)
    addi t0, t0, 1
    sw   t0, 4(s0)
    j    c1_err

TEST_DATA_BEGIN
