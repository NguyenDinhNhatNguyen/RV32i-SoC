// dual_bus.S - both cores share sys_bus at the same time (V2-29, tier S3) on tb/soc/tb_soc.v,
// built only with CORE1=1. The code of core 1 is in the section .core1 (link_dual.ld), which
// tb_soc preloads into IMEM1 with +imem1, so core 0 does not copy it.
//   1. Core 1 runs from the preloaded IMEM1 once CORE1_CTRL.RUN = 1 and writes MAGIC.
//   2. Bus contention: both cores write their own 128-word buffer with sw, sh and sb in turn,
//      read it back and read mtime of the Timer (APB) after every word, 3 passes. With the DMA
//      (M1W1 build) a 128-word DMA copy runs at the same time. Checks: no wrong word in either
//      buffer, mtime never goes back, core 1 made progress while core 0 was in its loop, the
//      DMA copy is exact and without ERR.
//   3. Mutual exclusion: both cores take LOCK1 40 times each, write their id in OWNER, wait,
//      check OWNER is still their id, add 1 to a shared counter. Counter must be 80, no core
//      may see the id of the other one inside the lock.
//   4. Locks are independent: core 0 holds LOCK2. Core 1 reads LOCK2 (busy, 1) and LOCK3
//      (free, 0), releases LOCK3 and takes it again.
// The DMA is probed with a read of its STATUS: an access fault means a build without DMA.
// Trap handler of core 0: mcause -> s7, increments s5, continues at s6.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_CORE1     0x20
#define TIMER       0x20000000
#define SMP         0x20009000
#define DMA         0x40000000
#define D_SRC       0x00
#define D_DST       0x04
#define D_LEN       0x08
#define D_CTRL      0x0C
#define D_STATUS    0x10
#define FLAG        0x10002000          // Upper half of DMEM, shared words
#define BUF0        0x10001000          // Core 0 buffer, lower half
#define BUF1        0x10002400          // Core 1 buffer, upper half
#define DMA_SRC     0x10000800
#define DMA_DST     0x10003000
#define MAGIC       0xC0DE0B05
#define IMEM1_FIRST 0x10002437          // lui s0, 0x10002: first instruction of c1_start
#define N_WORD      128
#define N_PASS      3
#define N_DMA       128
#define N_CRIT      40
// FLAG + n: 0 MAGIC, 4 go (step), 8 core 1 errors, 12 core 1 step done, 16 core 1 progress,
// 20 OWNER, 24 shared counter, 28 lock result of core 1, 32 core 0 progress

// Writes base[i] = (i << 24) | (i << 16) | (pass << 8) | id for N_WORD words, with sw, two sh or
// four sb in turn, then reads every word back and mtime after it. Wrong words and mtime going
// back add to t3. Adds 1 to the word at prog for every word written. Uses a0..a7, t3..t6.
.macro STRESS base, id, prog
    li   a0, \base
    li   t3, 0                          // Errors
    li   a2, 0                          // Pass
    li   t5, TIMER
    lw   t4, 0(t5)                      // Last mtime
1:  li   a3, 0                          // Word index
    li   t6, 0                          // Store kind: 0 sw, 1 sh, 2 sb
    mv   a4, a0
2:  slli a5, a3, 24
    slli a6, a3, 16
    or   a5, a5, a6
    slli a6, a2, 8
    or   a5, a5, a6
    ori  a5, a5, \id
    bnez t6, 3f
    sw   a5, 0(a4)
    j    5f
3:  li   a6, 1
    bne  t6, a6, 4f
    sh   a5, 0(a4)
    srli a6, a5, 16
    sh   a6, 2(a4)
    j    5f
4:  sb   a5, 0(a4)
    srli a6, a5, 8
    sb   a6, 1(a4)
    srli a6, a5, 16
    sb   a6, 2(a4)
    srli a6, a5, 24
    sb   a6, 3(a4)
5:  li   a7, \prog
    lw   a6, 0(a7)
    addi a6, a6, 1
    sw   a6, 0(a7)
    addi t6, t6, 1
    li   a6, 3
    bne  t6, a6, 6f
    li   t6, 0
6:  addi a4, a4, 4
    addi a3, a3, 1
    li   a6, N_WORD
    blt  a3, a6, 2b
    li   a3, 0                          // Read back
    mv   a4, a0
7:  slli a5, a3, 24
    slli a6, a3, 16
    or   a5, a5, a6
    slli a6, a2, 8
    or   a5, a5, a6
    ori  a5, a5, \id
    lw   a6, 0(a4)
    beq  a6, a5, 8f
    addi t3, t3, 1
8:  lw   a7, 0(t5)
    bgeu a7, t4, 9f
    addi t3, t3, 1
9:  mv   t4, a7
    addi a4, a4, 4
    addi a3, a3, 1
    li   a6, N_WORD
    blt  a3, a6, 7b
    addi a2, a2, 1
    li   a6, N_PASS
    blt  a2, a6, 1b
.endm

// Takes LOCK1 N_CRIT times: writes id to OWNER, waits, checks OWNER, adds 1 to the shared
// counter, clears OWNER and releases. A wrong OWNER adds to t3. Uses a0..a4, t3.
.macro CRIT id
    li   t3, 0
    li   a0, SMP
    li   a1, FLAG
    li   a2, N_CRIT
1:  lw   a3, 4(a0)                      // Test-and-set LOCK1
    bnez a3, 1b
    lw   a3, 20(a1)
    beqz a3, 2f                         // OWNER must be free when the lock is taken
    addi t3, t3, 1
2:  li   a3, \id
    sw   a3, 20(a1)
    li   a4, 8
3:  addi a4, a4, -1
    bnez a4, 3b
    lw   a3, 20(a1)
    li   a4, \id
    beq  a3, a4, 4f
    addi t3, t3, 1
4:  lw   a3, 24(a1)
    addi a3, a3, 1
    sw   a3, 24(a1)
    sw   zero, 20(a1)
    sw   zero, 4(a0)                    // Release LOCK1
    addi a2, a2, -1
    bnez a2, 1b
.endm

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s2, SMP
    li   s4, DMA
    li   s5, 0
    li   t0, 64
1:  addi t0, t0, -4                     // Clear the shared words
    add  t1, s0, t0
    sw   zero, 0(t1)
    bnez t0, 1b

    // 1. Core 1 runs from the preloaded IMEM1
    li   TESTNUM, 1
    li   x7, IMEM1_FIRST
    li   t0, 0x8000
    lw   x14, 0(t0)                     // The image is there before RUN
    bne  x14, x7, fail
    li   t0, 1
    sw   t0, S_CORE1(s1)
    li   x7, MAGIC
    li   a3, 5000
2:  lw   x14, 0(s0)
    beq  x14, x7, 3f
    addi a3, a3, -1
    bnez a3, 2b
    j    fail
3:

    // 2. Bus contention, with the DMA when the build has it
    li   TESTNUM, 2
    la   s6, 4f
    lw   t0, D_STATUS(s4)               // Access fault without the DMA
4:  li   s8, 0                          // s8 = 1: the DMA runs
    bnez s5, 6f
    li   s8, 1
    li   t0, DMA_SRC
    li   t1, N_DMA
    li   t2, 0x13579BDF
5:  sw   t2, 0(t0)
    xor  t2, t2, t1
    slli t3, t2, 1
    srli t4, t2, 31
    or   t2, t3, t4                     // Rotate left by 1
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, 5b
    li   t0, DMA_SRC
    sw   t0, D_SRC(s4)
    li   t0, DMA_DST
    sw   t0, D_DST(s4)
    li   t0, N_DMA
    sw   t0, D_LEN(s4)
6:  la   s6, fail                       // No more traps from here
    li   t0, 1
    sw   t0, 4(s0)                      // Go for step 2
7:  lw   t0, 16(s0)
    beqz t0, 7b                         // Core 1 has started
    beqz s8, 8f
    li   t0, 1
    sw   t0, D_CTRL(s4)                 // Start the DMA
8:  lw   s9, 16(s0)                     // Progress of core 1 before the loop of core 0
    STRESS BUF0, 1, FLAG + 32
    lw   s10, 16(s0)                    // and after it
    li   TESTNUM, 3
    bnez t3, fail                       // Errors of core 0
    li   TESTNUM, 4
    beq  s9, s10, fail                  // Core 1 did not run during the loop of core 0
    li   TESTNUM, 5
    li   x7, 1
    li   a3, 50000
9:  lw   x14, 12(s0)
    beq  x14, x7, 10f
    addi a3, a3, -1
    bnez a3, 9b
    j    fail
10: lw   x14, 8(s0)
    bnez x14, fail                      // Errors of core 1
    lw   x14, 16(s0)
    li   x7, N_WORD * N_PASS
    bne  x14, x7, fail
    lw   x14, 32(s0)
    bne  x14, x7, fail
    beqz s8, 13f
    li   TESTNUM, 6
    li   a3, 5000
11: lw   x14, D_STATUS(s4)
    andi t0, x14, 2                     // DONE
    bnez t0, 12f
    addi a3, a3, -1
    bnez a3, 11b
    j    fail
12: andi t0, x14, 4                     // ERR
    bnez t0, fail
    li   t0, 2
    sw   t0, D_STATUS(s4)
    li   TESTNUM, 7
    li   t0, DMA_SRC
    li   t1, DMA_DST
    li   a5, N_DMA                      // Not t2, which is x7
14: lw   x7, 0(t0)
    lw   x14, 0(t1)
    bne  x14, x7, fail
    addi t0, t0, 4
    addi t1, t1, 4
    addi a5, a5, -1
    bnez a5, 14b
13:

    // 3. Mutual exclusion under LOCK1
    li   TESTNUM, 8
    li   t0, 2
    sw   t0, 4(s0)                      // Go for step 3
    CRIT 1
    li   TESTNUM, 9
    bnez t3, fail
    li   TESTNUM, 10
    li   x7, 2
    li   a3, 50000
15: lw   x14, 12(s0)
    beq  x14, x7, 16f
    addi a3, a3, -1
    bnez a3, 15b
    j    fail
16: lw   x14, 8(s0)
    bnez x14, fail
    lw   x14, 24(s0)
    li   x7, 2 * N_CRIT
    bne  x14, x7, fail
    lw   x14, 4(s2)                     // LOCK1 is free at the end (this read takes it)
    bnez x14, fail
    sw   zero, 4(s2)

    // 4. Independent locks
    li   TESTNUM, 11
    lw   x14, 8(s2)                     // Take LOCK2
    bnez x14, fail
    li   t0, 3
    sw   t0, 4(s0)                      // Go for step 4
    li   x7, 3
    li   a3, 5000
17: lw   x14, 12(s0)
    beq  x14, x7, 18f
    addi a3, a3, -1
    bnez a3, 17b
    j    fail
18: lw   x14, 28(s0)
    li   x7, 0x001                      // LOCK2 busy (1), LOCK3 free both times (0, 0)
    bne  x14, x7, fail
    lw   x14, 12(s2)                    // Core 1 left LOCK3 free
    bnez x14, fail
    sw   zero, 12(s2)
    sw   zero, 8(s2)

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s7, mcause
    addi s5, s5, 1
    csrw mepc, s6
    mret

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    li   t0, MAGIC
    sw   t0, 0(s0)
    li   t1, 1
19: lw   t0, 4(s0)                      // Wait for step 2
    bne  t0, t1, 19b
    STRESS BUF1, 2, FLAG + 16
    sw   t3, 8(s0)
    li   t0, 1
    sw   t0, 12(s0)
    li   t1, 2
20: lw   t0, 4(s0)                      // Wait for step 3
    bne  t0, t1, 20b
    CRIT 2
    sw   t3, 8(s0)
    li   t0, 2
    sw   t0, 12(s0)
    li   t1, 3
21: lw   t0, 4(s0)                      // Wait for step 4
    bne  t0, t1, 21b
    li   a0, SMP
    lw   t0, 8(a0)                      // LOCK2, held by core 0: 1
    lw   t1, 12(a0)                     // LOCK3, free: 0, now taken
    sw   zero, 12(a0)
    lw   t2, 12(a0)                     // Taken again: 0
    sw   zero, 12(a0)
    slli t1, t1, 4
    slli t2, t2, 8
    or   t0, t0, t1
    or   t0, t0, t2
    sw   t0, 28(s0)                     // Expected 0x001
    li   t0, 3
    sw   t0, 12(s0)
22: j    22b

TEST_DATA_BEGIN
