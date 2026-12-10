// dual_run_toggle.S - RUN of the second core switched on and off many times while that core uses
// the bus, on tb/soc/tb_soc.v, built only with CORE1=1. The code of core 1 is in the section
// .core1 (link_dual.ld), preloaded into IMEM1 by tb_soc (+imem1). At every start core 1 adds 1
// to START, writes 1 + 2 + ... + 10 to SUM, writes MAGIC, then loops on a load and store of BEAT,
// an APB read of mtime and an SB (read-modify-write) in DMEM.
// Core 0 runs N_RUN rounds. Round i:
//   2-4. RUN = 1: core 1 starts from 0x0000_8000, START = i, SUM = 55.
//   5. After a delay that grows with i, RUN = 0 stops core 1 at a different point of its loop
//      each round, often with a request on the bus. BEAT then stays still.
//   6-7. The bus still serves core 0: a DMEM word written and read back, mtime moves.
// At the end START = N_RUN.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_CORE1     0x20
#define TIMER       0x20000000
#define FLAG        0x10002000          // Upper half of DMEM
#define MAGIC       0xC0DE7066
#define N_RUN       24
// FLAG + n: 0 MAGIC, 4 START, 8 BEAT, 12 SUM, 16 SB target, 20 core 0 scratch

// Wait n loops. Uses a3.
#define DELAY(n)                 \
    li   a3, n;                  \
1:  addi a3, a3, -1;             \
    bnez a3, 1b

TEST_CODE_BEGIN
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s2, TIMER
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 8(s0)
    sw   zero, 12(s0)
    li   s3, 0                          // Round

round:
    addi s3, s3, 1
    sw   zero, 0(s0)
    sw   zero, 12(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    // Wait for MAGIC
    li   TESTNUM, 2
    li   x7, MAGIC
    li   a4, 5000
1:  lw   x14, 0(s0)
    beq  x14, x7, 2f
    addi a4, a4, -1
    bnez a4, 1b
    j    fail
2:  lw   a0, 4(s0)
    li   TESTNUM, 3
    bne  a0, s3, fail                   // START = round
    lw   a0, 12(s0)
    CHECK(4, a0, 55)
    // Variable run time: 3 * round + 1 loops
    slli a3, s3, 1
    add  a3, a3, s3
    addi a3, a3, 1
3:  addi a3, a3, -1
    bnez a3, 3b
    sw   zero, R_CORE1(s1)              // Stop core 1
    DELAY(20)                           // A request of core 1 already on the bus finishes
    lw   a1, 8(s0)
    DELAY(300)
    lw   a2, 8(s0)
    li   TESTNUM, 5
    bne  a1, a2, fail                   // Core 1 is held in reset
    // The bus still serves core 0
    li   a0, 0x600DF00D
    xor  a0, a0, s3
    sw   a0, 20(s0)
    lw   a1, 20(s0)
    li   TESTNUM, 6
    bne  a0, a1, fail
    lw   a1, 0(s2)
    DELAY(10)
    lw   a2, 0(s2)
    li   TESTNUM, 7
    bgeu a1, a2, fail                   // mtime moves
    li   t0, N_RUN
    blt  s3, t0, round

    lw   a0, 4(s0)
    CHECK(8, a0, N_RUN)

    TEST_PASS
    TEST_FAIL

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    li   s1, TIMER
    lw   t0, 4(s0)
    addi t0, t0, 1
    sw   t0, 4(s0)                      // START + 1
    li   t1, 0
    li   t2, 10
1:  add  t1, t1, t2
    addi t2, t2, -1
    bnez t2, 1b
    sw   t1, 12(s0)                     // SUM = 55
    li   t0, MAGIC
    sw   t0, 0(s0)
2:  lw   t0, 8(s0)
    addi t0, t0, 1
    sw   t0, 8(s0)                      // BEAT + 1
    lw   t1, 0(s1)                      // APB read of mtime
    sb   t0, 16(s0)                     // SB: read-modify-write
    j    2b

TEST_DATA_BEGIN
