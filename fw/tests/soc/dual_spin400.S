// dual_spin400.S - spinlock under load on tb/soc/tb_soc.v, built only with CORE1=1. The code of
// core 1 is in the section .core1 (link_dual.ld), preloaded into IMEM1 by tb_soc (+imem1).
// Both cores wait for GO, then each one adds 1 to a shared counter N_ADD times. Every add is a
// load, add and store inside LOCK0 of smp_apb (docs/spec/periph.md section 13).
//   1. Core 1 starts and writes MAGIC.
//   2. Core 1 sets DONE within the time limit.
//   3. The counter is 2 * N_ADD = 400, so no add was lost.
//   4. LOCK0 is free at the end (a read takes it and gives 0), then it is released.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_CORE1     0x20
#define SMP         0x20009000
#define LOCK0       0x00
#define FLAG        0x10002000          // Upper half of DMEM
#define MAGIC       0xC0DE5400
#define N_ADD       200
// FLAG + n: 0 MAGIC, 4 GO, 8 counter, 12 DONE of core 1

TEST_CODE_BEGIN
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s2, SMP
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 8(s0)
    sw   zero, 12(s0)
    sw   zero, LOCK0(s2)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    li   TESTNUM, 1
    li   x7, MAGIC
    li   a4, 5000
1:  lw   x14, 0(s0)
    beq  x14, x7, 2f
    addi a4, a4, -1
    bnez a4, 1b
    j    fail
2:  li   t0, 1
    sw   t0, 4(s0)                      // GO

    li   s3, N_ADD
3:  lw   t0, LOCK0(s2)
    bnez t0, 3b                         // Spin until the lock is ours
    lw   t1, 8(s0)
    addi t1, t1, 1
    sw   t1, 8(s0)
    sw   zero, LOCK0(s2)                // Release
    addi s3, s3, -1
    bnez s3, 3b

    li   TESTNUM, 2
    li   a4, 20000
4:  lw   t0, 12(s0)
    bnez t0, 5f
    addi a4, a4, -1
    bnez a4, 4b
    j    fail
5:  lw   a0, 8(s0)
    CHECK(3, a0, 2 * N_ADD)
    lw   a0, LOCK0(s2)
    CHECK(4, a0, 0)
    sw   zero, LOCK0(s2)
    sw   zero, R_CORE1(s1)

    TEST_PASS
    TEST_FAIL

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    li   s2, SMP
    li   t0, MAGIC
    sw   t0, 0(s0)
1:  lw   t0, 4(s0)
    beqz t0, 1b                         // Wait for GO
    li   s3, N_ADD
2:  lw   t0, LOCK0(s2)
    bnez t0, 2b
    lw   t1, 8(s0)
    addi t1, t1, 1
    sw   t1, 8(s0)
    sw   zero, LOCK0(s2)
    addi s3, s3, -1
    bnez s3, 2b
    li   t0, 1
    sw   t0, 12(s0)                     // DONE
3:  j    3b

TEST_DATA_BEGIN
