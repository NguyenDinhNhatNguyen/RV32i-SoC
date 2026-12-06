// ipc_fifo.S - SoC test for ipc_fifo_apb (slot 12, 0x2000_A000, IRQC bit 7).
// When SOC_HAS_IPC_FIFO is not defined (default EXTRA=0), verifies the slot returns an access fault.
#include "test_macros.h"

#define FIFO        0x2000A000
#define F_DATA      0x00
#define F_STATUS    0x04
#define F_CTRL      0x08
#define F_PEEK      0x0C

#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define IRQ_FIFO    0x80                // IRQC bit 7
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
    li   s0, FIFO
    li   s8, IRQC

#ifndef SOC_HAS_IPC_FIFO
    EXPECT_FAULT(1, 5, lw a0, F_STATUS(s0))
    EXPECT_FAULT(2, 7, sw zero, F_CTRL(s0))
    TEST_PASS
    TEST_FAIL
#else
    // 1. Reset state: EMPTY=1 (0x08)
    lw   a0, F_STATUS(s0)
    CHECK(1, a0, 0x08)

    // 2. Enable with watermark = 2 (WM=1 -> threshold 2), IE_WM=1 (CTRL = 0x0D)
    li   a0, 0x0D
    sw   a0, F_CTRL(s0)
    li   a0, 0xCAFE0001
    sw   a0, F_DATA(s0)
    lw   a0, F_STATUS(s0)
    CHECK(2, a0, 0x01)                  // level = 1, below threshold 2
    lw   a0, I_PENDING(s8)
    andi a0, a0, IRQ_FIFO
    CHECK(3, a0, 0)

    // 3. Push second word -> reaches threshold 2, wakes WFI via IRQC bit 7
    li   a0, IRQ_FIFO
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0                        // MEIE
    li   s5, 0
    li   TESTNUM, 4
    li   a0, 0xCAFE0002
    sw   a0, F_DATA(s0)
    csrsi mstatus, 8                    // MIE
3:  wfi
    beqz s5, 3b
    csrci mstatus, 8
    CHECK(5, s5, 1)
    CHECK(6, s2, CAUSE_MEI)
    CHECK(7, s4, IRQ_FIFO)
    CHECK(8, s9, 0xCAFE0001)            // First word popped in ISR

    // 4. PEEK then pop second word
    lw   a0, F_PEEK(s0)
    CHECK(9, a0, 0xCAFE0002)
    lw   a0, F_DATA(s0)
    CHECK(10, a0, 0xCAFE0002)
    lw   a0, F_STATUS(s0)
    CHECK(11, a0, 0x08)                 // Back to EMPTY

    // 5. Fill 4 words, trigger OVF on 5th, flush via CTRL bit 8
    li   a0, 1
    sw   a0, F_CTRL(s0)                 // EN=1, IRQs off
    sw   zero, I_ENABLE(s8)
    li   a0, 10
    sw   a0, F_DATA(s0)
    li   a0, 20
    sw   a0, F_DATA(s0)
    li   a0, 30
    sw   a0, F_DATA(s0)
    li   a0, 40
    sw   a0, F_DATA(s0)
    li   a0, 50
    sw   a0, F_DATA(s0)                 // Overflow
    lw   a0, F_STATUS(s0)
    CHECK(12, a0, 0x34)                 // OVF | FULL | level 4
    li   a0, 0x101                      // Flush + EN
    sw   a0, F_CTRL(s0)
    lw   a0, F_STATUS(s0)
    CHECK(13, a0, 0x08)

    // 6. PSLVERR on write to PEEK and unmapped offset -> access faults
    EXPECT_FAULT(14, 7, sw a0, F_PEEK(s0))
    EXPECT_FAULT(15, 5, lw a0, 0x10(s0))

    sw   zero, F_CTRL(s0)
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
    andi s4, s4, IRQ_FIFO
    lw   s9, F_DATA(s0)                 // Pop 1 word -> drops below threshold 2
    lw   t0, F_STATUS(s0)               // Barrier read so registered irq drops before mret
    mret

TEST_DATA_BEGIN
