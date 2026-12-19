// dual_wfi.S - interrupts wake the right core from WFI and none is lost, on tb/soc/tb_soc.v,
// built only with CORE1=1. The code of core 1 is in the section .core1 (link_dual.ld), preloaded
// into IMEM1 by tb_soc (+imem1).
// Each of the N_RND rounds has 5 steps. A step sends one event and waits for the counter of that
// event at the core that must take it. Every other counter must stay where it is.
//   a. MSIP1      -> core 1, software interrupt
//   b. mtimecmp1  -> core 1, timer interrupt
//   c. mailbox 0  -> core 1, external interrupt, the word is the round number
//   d. mailbox 1  -> core 0, sent by core 1 in step c as word + 0x100, external interrupt (IRQC)
//   e. MSIP0 set by core 1 after step d -> core 0, software interrupt while core 0 sleeps in WFI
// Both cores sleep in WFI between the events. Core 1 never polls, so a lost wake-up ends in a
// timeout. An interrupt with another cause adds to the error count of that core.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_CORE1     0x20
#define TIMER       0x20000000
#define T_MTIME_LO  0x00
#define T_MTIME_HI  0x04
#define T_MSIP      0x10
#define T_CMP1_LO   0x14
#define T_CMP1_HI   0x18
#define T_MSIP1     0x1C
#define SMP         0x20009000
#define M_MBOX0     0x20
#define M_MBOX1     0x24
#define M_STATUS    0x28
#define M_IRQ_EN    0x2C
#define IRQC        0x20006000
#define I_ENABLE    0x04
#define IRQ_MBOX    0x40
#define FLAG        0x10002000          // Upper half of DMEM
#define N_RND       20
// FLAG + n, written by core 1: 0 ready, 4 MSI, 8 MTI, 12 MEI, 16 errors, 20 last mailbox word

// Wait until the counter at off(s0) is s3 (the round)
#define WAIT_C1(n, off)          \
    li   TESTNUM, n;             \
    li   a5, 2000;               \
1:  lw   x14, off(s0);           \
    beq  x14, s3, 2f;            \
    addi a5, a5, -1;             \
    bnez a5, 1b;                 \
    j    fail;                   \
2:

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s2, TIMER
    li   s4, SMP
    li   s5, 0                          // MEI of core 0
    li   s6, 0                          // MSI of core 0
    li   s7, 0                          // Errors of core 0
    li   t0, IRQC
    li   t1, IRQ_MBOX
    sw   t1, I_ENABLE(t0)
    li   t1, 3
    sw   t1, M_IRQ_EN(s4)
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 8(s0)
    sw   zero, 12(s0)
    sw   zero, 16(s0)
    li   t0, 0x808
    csrw mie, t0                        // MEIE and MSIE, no MTIE
    li   t0, 1
    sw   t0, R_CORE1(s1)
    li   s3, 1
    WAIT_C1(1, 0)

    li   s3, 0
round:
    addi s3, s3, 1
    li   t0, 100
1:  addi t0, t0, -1                     // Core 1 goes to sleep
    bnez t0, 1b
    // a. MSIP1
    li   t0, 1
    sw   t0, T_MSIP1(s2)
    WAIT_C1(2, 4)
    // b. mtimecmp1 = mtime + 40
    lw   t0, T_MTIME_LO(s2)
    addi t0, t0, 40
    sw   t0, T_CMP1_LO(s2)
    sw   zero, T_CMP1_HI(s2)
    WAIT_C1(3, 8)
    addi t0, s3, -1
    li   TESTNUM, 4
    bne  s5, t0, fail                   // Core 0 took none of the events of core 1
    bne  s6, t0, fail
    // c, d, e. Mailbox 0, then sleep until mailbox 1 and MSIP0 came back
    csrci mstatus, 8
    sw   s3, M_MBOX0(s4)
    li   a5, 50
2:  wfi                                 // Wakes with MIE = 0, the event stays pending
    csrsi mstatus, 8                    // Taken here
    nop
    csrci mstatus, 8
    li   TESTNUM, 5
    addi a5, a5, -1
    beqz a5, fail
    blt  s6, s3, 2b
    bne  s5, s3, fail
    addi t0, s3, 0x100
    li   TESTNUM, 6
    bne  s8, t0, fail                   // Word of mailbox 1
    li   TESTNUM, 7
    lw   x14, 4(s0)
    bne  x14, s3, fail                  // Each event was counted exactly once
    lw   x14, 8(s0)
    bne  x14, s3, fail
    lw   x14, 12(s0)
    bne  x14, s3, fail
    li   t0, N_RND
    blt  s3, t0, round

    lw   a0, 16(s0)
    CHECK(8, a0, 0)
    CHECK(9, s7, 0)
    lw   a0, M_STATUS(s4)
    CHECK(10, a0, 0)
    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s9, mcause
    li   s10, 0x8000000B
    beq  s9, s10, 1f
    li   s10, 0x80000003
    beq  s9, s10, 2f
    addi s7, s7, 1
    mret
1:  lw   s8, M_MBOX1(s4)                // The read clears FULL1
    lw   s10, M_STATUS(s4)              // IRQC follows before mret
    addi s5, s5, 1
    mret
2:  sw   zero, T_MSIP(s2)
    lw   s10, T_MSIP(s2)
    addi s6, s6, 1
    mret

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    li   s2, TIMER
    li   s4, SMP
    lla  t0, c1_handler
    csrw mtvec, t0
    li   t0, -1
    sw   t0, T_CMP1_HI(s2)
    li   t0, 0x888
    csrw mie, t0
    csrsi mstatus, 8
    li   t0, 1
    sw   t0, 0(s0)
1:  wfi
    j    1b

    .align 2
c1_handler:
    csrr t0, mcause
    li   t1, 0x80000003
    beq  t0, t1, 1f
    li   t1, 0x80000007
    beq  t0, t1, 2f
    li   t1, 0x8000000B
    beq  t0, t1, 3f
    li   t2, 16
    j    4f
1:  sw   zero, T_MSIP1(s2)
    lw   t1, T_MSIP1(s2)
    li   t2, 4
    j    4f
2:  li   t1, -1
    sw   t1, T_CMP1_HI(s2)
    lw   t1, T_CMP1_HI(s2)
    li   t2, 8
    j    4f
3:  lw   t1, M_MBOX0(s4)                // The read clears FULL0
    sw   t1, 20(s0)
    lw   t2, 12(s0)
    addi t2, t2, 1
    sw   t2, 12(s0)
    addi t1, t1, 0x100
    sw   t1, M_MBOX1(s4)
5:  lw   t1, M_STATUS(s4)               // Core 0 took the word, only then send MSIP0
    andi t1, t1, 2
    bnez t1, 5b
    li   t1, 1
    sw   t1, T_MSIP(s2)
    mret
4:  add  t2, t2, s0                     // Counter + 1
    lw   t1, 0(t2)
    addi t1, t1, 1
    sw   t1, 0(t2)
    mret

TEST_DATA_BEGIN
