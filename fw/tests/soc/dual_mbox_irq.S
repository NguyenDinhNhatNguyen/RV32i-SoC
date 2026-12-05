// dual_mbox_irq.S - 2-core test for Core 0 external interrupt from smp_apb MBOX1 (IRQC bit 6).
// Fills the gap noted in dual_core.S (where Core 0 only polled PENDING bit 6 without taking MEI):
// Core 1 takes spinlock LOCK2, writes shared DMEM_HALF data, releases LOCK2, and writes MBOX1;
// Core 0 wakes from WFI into its MEI handler, pops MBOX1 (clearing FULL1 & irq1), and verifies.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_CORE1     0x20
#define SMP         0x20009000
#define M_LOCK2     0x08
#define M_MBOX1     0x24
#define M_STATUS    0x28
#define M_IRQ_EN    0x2C
#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define IRQ_MBOX    0x40
#define CAUSE_MEI   0x8000000B
#define SHARED      0x10002000

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, SMP
    li   s1, SHARED
    li   s3, SYSCTRL
    li   s8, IRQC

    sw   zero, 0(s1)
    li   a0, 2                          // Enable MBOX1 irq (bit 1 -> IRQC bit 6)
    sw   a0, M_IRQ_EN(s0)
    li   a0, IRQ_MBOX
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0
    li   s5, 0
    li   s9, 0

    li   TESTNUM, 1
    csrsi mstatus, 8
    li   a0, 1
    sw   a0, S_CORE1(s3)
1:  wfi
    beqz s5, 1b
    csrci mstatus, 8

    CHECK(2, s5, 1)
    CHECK(3, s2, CAUSE_MEI)
    CHECK(4, s4, IRQ_MBOX)
    li   x7, 0xA5A50036
    li   TESTNUM, 5
    bne  s9, x7, fail
    // Acquire LOCK2 on Core 0 and verify shared payload written by Core 1
2:  lw   a0, M_LOCK2(s0)
    bnez a0, 2b
    lw   a0, 0(s1)
    sw   zero, M_LOCK2(s0)
    li   x7, 0x36022026
    li   TESTNUM, 6
    bne  a0, x7, fail
    lw   a0, M_STATUS(s0)
    CHECK(7, a0, 0)                     // FULL1 cleared by ISR pop

    sw   zero, S_CORE1(s3)
    sw   zero, I_ENABLE(s8)
    sw   zero, M_IRQ_EN(s0)
    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    bgez s2, fail
    lw   s4, I_PENDING(s8)
    andi s4, s4, IRQ_MBOX
    lw   s9, M_MBOX1(s0)                // Pop MBOX1 -> clears FULL1
    lw   t0, M_STATUS(s0)               // Barrier read for registered IRQC output
    mret

    .section .core1, "ax"
    .align 2
    .globl c1_entry
c1_entry:
    li   t0, SMP
    li   t1, SHARED
1:  lw   t2, M_LOCK2(t0)
    bnez t2, 1b
    li   t2, 0x36022026
    sw   t2, 0(t1)
    sw   zero, M_LOCK2(t0)
    li   t2, 0xA5A50036
    sw   t2, M_MBOX1(t0)
2:  j    2b

TEST_DATA_BEGIN
