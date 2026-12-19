// dual_mem.S - memory map seen by both cores on tb/soc/tb_soc.v, built only with CORE1=1. The
// code of core 1 is in the section .core1 (link_dual.ld), preloaded into IMEM1 (+imem1).
//   1-4.   First and last word of IMEM0 and IMEM1 over the data bus, with sw, sh and sb. The
//          word at the same offset of the other memory does not change (no alias).
//   5.     The words around the memories give an access fault: 0x4000, 0x7FFC, 0x9000,
//          0x1000_4000 (load, cause 5) and stores to them (cause 7).
//   6.     Core 1 sees the same faults (5 accesses) and reads IMEM0 over the bus.
//   7.     A fetch of core 1 outside IMEM1 (0x9000 and 0x0000, IMEM0 is not on its fetch port)
//          is an instruction access fault, cause 1.
//   8.     Words of core 0 below 0x1000_2000 are not changed by core 1 and its stack.
//   9.     mhartid reads 0 on both cores. This is the known gap V2-27, software tells the
//          cores apart by the reset address.
//   10-11. BOOT_LOCK = 1 drops writes (sw and sb) of both cores to both IMEMs. Runs last.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_LOCK      0x08
#define R_CORE1     0x20
#define FLAG        0x10002000          // Upper half of DMEM
#define C1_STACK    0x10004000          // Stack of core 1 grows down from the end of DMEM
#define GUARD       0x10001F00          // Core 0, just below the half of core 1
#define I0_LAST     0x00003FFC
#define I1_LAST     0x00008FFC
// FLAG + n: 0 go, 4 done, 8 load faults, 12 store faults, 16 fetch faults, 20 wrong values,
// 24 mhartid of core 1, 28 word of IMEM0 read by core 1

// A load or store that must trap. Handler: s7 = mcause, resumes at s6
#define FAULT_LD(n, a)           \
    li   TESTNUM, n;             \
    li   s7, 0;                  \
    la   s6, 1f;                 \
    li   t0, a;                  \
    lw   t1, 0(t0);              \
1:  li   x7, 5;                  \
    bne  s7, x7, fail
#define FAULT_ST(n, a)           \
    li   TESTNUM, n;             \
    li   s7, 0;                  \
    la   s6, 1f;                 \
    li   t0, a;                  \
    sw   t0, 0(t0);              \
1:  li   x7, 7;                  \
    bne  s7, x7, fail

// sw, sh, sb at address a, the word at b keeps its value
#define EDGE(n, a, b)            \
    li   TESTNUM, n;             \
    li   t0, a;                  \
    li   t3, b;                  \
    li   t1, 0x0BADBEEF;         \
    sw   t1, 0(t3);              \
    li   t1, 0x11223344;         \
    sw   t1, 0(t0);              \
    li   t1, 0xAABB;             \
    sh   t1, 2(t0);              \
    li   t1, 0xCC;               \
    sb   t1, 1(t0);              \
    lw   x14, 0(t0);             \
    li   x7, 0xAABBCC44;         \
    bne  x14, x7, fail;          \
    lw   x14, 0(t3);             \
    li   x7, 0x0BADBEEF;         \
    bne  x14, x7, fail

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, FLAG
    li   s1, SYSCTRL

    // The last words are free in both images. The first words hold code, so they are read only
    EDGE(1, I0_LAST, I1_LAST)
    EDGE(2, I1_LAST, I0_LAST)
    li   TESTNUM, 3
    lw   x14, 0(zero)                   // First word of IMEM0 = first instruction of this test
    la   t0, _start
    lw   x7, 0(t0)
    bne  x14, x7, fail
    li   TESTNUM, 4
    li   t0, 0x8000
    lw   x14, 0(t0)
    li   x7, 0x10002437                 // lui s0, 0x10002: first instruction of c1_start
    bne  x14, x7, fail

    FAULT_LD(5, 0x00004000)
    FAULT_LD(5, 0x00007FFC)
    FAULT_LD(5, 0x00009000)
    FAULT_LD(5, 0x10004000)
    FAULT_ST(5, 0x00004000)
    FAULT_ST(5, 0x00009000)
    lw   x14, 0(zero)                   // The store to 0x4000 did not land at 0x0000
    la   t0, _start
    li   TESTNUM, 12
    li   x7, 0x00004000
    beq  x14, x7, fail

    // Core 1: faults, fetch faults, stack
    li   t0, GUARD
    li   t1, 64
1:  sw   t0, 0(t0)                      // Each guard word holds its own address
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, 1b
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 8(s0)
    sw   zero, 12(s0)
    sw   zero, 16(s0)
    sw   zero, 20(s0)
    li   t0, -1
    sw   t0, 24(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    li   TESTNUM, 6
    li   a5, 20000
2:  lw   t0, 4(s0)
    bnez t0, 3f
    addi a5, a5, -1
    bnez a5, 2b
    j    fail
3:  lw   a0, 8(s0)
    CHECK(6, a0, 3)
    lw   a0, 12(s0)
    CHECK(6, a0, 2)
    lw   a0, 28(s0)
    lw   x7, 0(zero)
    bne  a0, x7, fail
    lw   a0, 16(s0)
    CHECK(7, a0, 2)
    lw   a0, 20(s0)
    CHECK(8, a0, 0)
    li   t0, GUARD
    li   t1, 64
4:  lw   t2, 0(t0)
    bne  t2, t0, fail
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, 4b
    csrr a0, mhartid
    CHECK(9, a0, 0)
    lw   a0, 24(s0)
    CHECK(9, a0, 0)

    // BOOT_LOCK: no write reaches IMEM0 or IMEM1 any more, from neither core
    li   t0, 1
    sw   t0, R_LOCK(s1)
    li   t2, I0_LAST
    li   t3, I1_LAST
    lw   a1, 0(t2)
    lw   a2, 0(t3)
    li   t1, 0x55555555
    sw   t1, 0(t2)
    sb   t1, 0(t2)
    sw   t1, 0(t3)
    sb   t1, 0(t3)
    lw   x14, 0(t2)
    li   TESTNUM, 10
    bne  x14, a1, fail
    lw   x14, 0(t3)
    bne  x14, a2, fail
    sw   zero, 4(s0)
    li   t0, 1
    sw   t0, 0(s0)                      // Core 1 tries the same writes
    li   TESTNUM, 11
    li   a5, 5000
5:  lw   t0, 4(s0)
    bnez t0, 6f
    addi a5, a5, -1
    bnez a5, 5b
    j    fail
6:  li   t2, I0_LAST
    li   t3, I1_LAST
    lw   x14, 0(t2)
    bne  x14, a1, fail
    lw   x14, 0(t3)
    bne  x14, a2, fail
    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s7, mcause
    csrw mepc, s6
    mret

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    lui  s0, 0x10002                    // FLAG, test 4 reads this instruction
    li   sp, C1_STACK
    lla  t0, c1_handler
    csrw mtvec, t0
    csrr t0, mhartid
    sw   t0, 24(s0)
    // Load and store faults. The handler counts them and skips the instruction
    li   t0, 0x00004000
    lw   t1, 0(t0)
    sw   t1, 0(t0)
    li   t0, 0x00009000
    lw   t1, 0(t0)
    sw   t1, 0(t0)
    li   t0, 0x10004000
    lw   t1, 0(t0)
    lw   t1, 0(zero)                    // IMEM0 over the bus works
    sw   t1, 28(s0)
    // Fetch faults. The handler returns to ra
    li   t0, 0x00009000
    jalr ra, t0, 0
    jalr ra, zero, 0
    // Stack: push and pop 256 words, the last one is at 0x1000_3C00
    li   t0, 256
1:  addi sp, sp, -4
    sw   t0, 0(sp)
    addi t0, t0, -1
    bnez t0, 1b
    li   t0, 1
2:  lw   t1, 0(sp)
    addi sp, sp, 4
    beq  t1, t0, 3f
    lw   t2, 20(s0)
    addi t2, t2, 1
    sw   t2, 20(s0)
3:  addi t0, t0, 1
    li   t2, 257
    bne  t0, t2, 2b
    li   t0, 1
    sw   t0, 4(s0)
4:  lw   t0, 0(s0)                      // Wait for BOOT_LOCK
    beqz t0, 4b
    li   t0, I0_LAST
    li   t1, 0x66666666
    sw   t1, 0(t0)
    sb   t1, 0(t0)
    li   t0, I1_LAST
    sw   t1, 0(t0)
    sb   t1, 0(t0)
    li   t0, 1
    sw   t0, 4(s0)
5:  j    5b

    .align 2
c1_handler:
    addi sp, sp, -8
    sw   t0, 0(sp)
    sw   t1, 4(sp)
    csrr t0, mcause
    li   t1, 1
    beq  t0, t1, 2f
    li   t1, 5
    beq  t0, t1, 1f
    li   t1, 7
    bne  t0, t1, 4f
    lw   t1, 12(s0)
    addi t1, t1, 1
    sw   t1, 12(s0)
    j    3f
1:  lw   t1, 8(s0)
    addi t1, t1, 1
    sw   t1, 8(s0)
    j    3f
2:  lw   t1, 16(s0)                     // Fetch fault: go back to the caller
    addi t1, t1, 1
    sw   t1, 16(s0)
    csrw mepc, ra
    j    5f
3:  csrr t1, mepc
    addi t1, t1, 4
    csrw mepc, t1
    j    5f
4:  lw   t1, 20(s0)                     // Another cause: counted as an error
    addi t1, t1, 1
    sw   t1, 20(s0)
    j    3b
5:  lw   t0, 0(sp)
    lw   t1, 4(sp)
    addi sp, sp, 8
    mret

TEST_DATA_BEGIN
