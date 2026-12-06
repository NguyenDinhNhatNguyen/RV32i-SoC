// dual_ipc_fifo.S - 2-core 4-word burst IPC over ipc_fifo_apb (CORE1=1).
// Core 1 pushes 4 words back-to-back into ipc_fifo_apb; Core 0 wakes from WFI on watermark=4
// (IRQC bit 7) and drains all 4 words in its interrupt handler without losing any message.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_CORE1     0x20
#define FIFO        0x2000A000
#define F_DATA      0x00
#define F_STATUS    0x04
#define F_CTRL      0x08
#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define IRQ_FIFO    0x80
#define CAUSE_MEI   0x8000000B

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, FIFO
    li   s3, SYSCTRL
    li   s8, IRQC

#ifndef SOC_HAS_IPC_FIFO
    TEST_PASS
    TEST_FAIL
#else
    // Enable FIFO with watermark = 4 (WM=3 -> bits[4:3]=3, IE_WM=1, EN=1 => 0x1D)
    li   a0, 0x1D
    sw   a0, F_CTRL(s0)
    li   a0, IRQ_FIFO
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0
    li   s5, 0
    li   s9, 0

    // Release Core 1 and wait (WFI on M1W1, spin fallback on M0W0) until all 4 words arrive
    li   TESTNUM, 1
    csrsi mstatus, 8
    li   a0, 1
    sw   a0, S_CORE1(s3)
3:  wfi
    beqz s5, 3b
    csrci mstatus, 8

    CHECK(2, s5, 1)
    CHECK(3, s2, CAUSE_MEI)
    CHECK(4, s9, 0x400A)
    lw   a0, F_STATUS(s0)
    CHECK(5, a0, 0x08)                  // Drained to EMPTY, 0 OVF

    sw   zero, S_CORE1(s3)
    sw   zero, I_ENABLE(s8)
    sw   zero, F_CTRL(s0)
    TEST_PASS
    TEST_FAIL
#endif

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    bgez s2, fail
1:  lw   t0, F_STATUS(s0)
    andi t1, t0, 0x08                   // EMPTY?
    bnez t1, 2f
    lw   t2, F_DATA(s0)
    add  s9, s9, t2
    j    1b
2:  lw   t0, F_STATUS(s0)               // Barrier read for registered irq deassert
    mret

    .section .core1, "ax"
    .align 2
    .globl c1_entry
c1_entry:
    li   t0, FIFO
    li   t1, 0x1001
    sw   t1, F_DATA(t0)
    li   t1, 0x1002
    sw   t1, F_DATA(t0)
    li   t1, 0x1003
    sw   t1, F_DATA(t0)
    li   t1, 0x1004
    sw   t1, F_DATA(t0)
1:  j    1b

TEST_DATA_BEGIN
