// ptimer.S - SoC test for ptimer_apb (0x2000_B000, IRQC bit 8 when IPC_FIFO is on, else bit 7).
// When SOC_NO_PTIMER is defined (SOC_HAS_PTIMER=0), verifies the slot returns an access fault.
#include "test_macros.h"

#define PTIMER      0x2000B000
#define P_CTRL      0x00
#define P_LOAD      0x04
#define P_PRESCALE  0x08
#define P_COUNT     0x0C
#define P_STATUS    0x10

#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#ifdef SOC_NO_IPC_FIFO
#define IRQ_PTIMER  0x80
#else
#define IRQ_PTIMER  0x100
#endif
#define CAUSE_MEI   0x8000000B

#define EXPECT_FAULT(n, cause, ...) \
    li   TESTNUM, n;             \
    li   s5, 0;                  \
    la   s6, 1f;                 \
    __VA_ARGS__;                 \
    j    fail;                   \
1:  li   x7, 1;                  \
    bne  s5, x7, fail;           \
    li   x7, cause;              \
    bne  s2, x7, fail

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, PTIMER
    li   s8, IRQC

#ifdef SOC_NO_PTIMER
    EXPECT_FAULT(1, 5, lw a0, P_CTRL(s0))
    EXPECT_FAULT(2, 7, sw zero, P_CTRL(s0))
    TEST_PASS
    TEST_FAIL
#else
    // 1. Reset state
    lw   a0, P_LOAD(s0)
    CHECK(1, a0, 0xFFFF)
    lw   a0, P_STATUS(s0)
    CHECK(2, a0, 0)

    // 2. Periodic auto-reload: 2 consecutive interrupts without rewriting LOAD/CTRL
    li   a0, 15
    sw   a0, P_LOAD(s0)
    li   a0, 1
    sw   a0, P_PRESCALE(s0)             // Divide by 2 -> 32 cycles per tick
    li   a0, IRQ_PTIMER
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0
    li   s5, 0
    li   s9, 2                          // Stop after 2 periodic ticks
    li   TESTNUM, 3
    li   a0, 0x05                       // EN=1, ONESHOT=0, IE=1
    sw   a0, P_CTRL(s0)
    csrsi mstatus, 8
3:  wfi
    bltu s5, s9, 3b
    csrci mstatus, 8

    CHECK(4, s5, 2)
    CHECK(5, s2, CAUSE_MEI)
    CHECK(6, s4, IRQ_PTIMER)

    // 3. One-shot mode: fires once and clears EN automatically
    li   a0, 10
    sw   a0, P_LOAD(s0)
    sw   zero, P_PRESCALE(s0)
    li   s5, 0
    li   s9, 1
    li   TESTNUM, 7
    li   a0, 0x07                       // EN=1, ONESHOT=1, IE=1
    sw   a0, P_CTRL(s0)
    csrsi mstatus, 8
4:  wfi
    beqz s5, 4b
    csrci mstatus, 8

    CHECK(8, s5, 1)
    lw   a0, P_CTRL(s0)
    CHECK(9, a0, 0x06)                  // EN cleared to 0, ONESHOT & IE preserved

    // 4. PSLVERR on write to RO COUNT and unmapped offset -> access faults
    EXPECT_FAULT(10, 7, sw a0, P_COUNT(s0))
    EXPECT_FAULT(11, 5, lw a0, 0x14(s0))

    sw   zero, I_ENABLE(s8)
    sw   zero, P_CTRL(s0)
    TEST_PASS
    TEST_FAIL
#endif

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    bltz s2, 2f
    csrw mepc, s6
    mret
2:  lw   s4, I_PENDING(s8)
    andi s4, s4, IRQ_PTIMER
    li   t0, 1
    sw   t0, P_STATUS(s0)               // W1C WRAP
    bltu s5, s9, 5f
    // If periodic (ONESHOT=0) and target count reached, stop timer; leave CTRL if ONESHOT=1
    lw   t1, P_CTRL(s0)
    andi t2, t1, 2
    bnez t2, 5f
    sw   zero, P_CTRL(s0)
5:  lw   t0, P_STATUS(s0)               // Barrier read so registered irq drops before mret
    mret

TEST_DATA_BEGIN
