// irq_clear.S - the handler clears the interrupt source and reads its STATUS back before MRET
// turns MIE on again (docs/report/core_qa.md question 61). The external interrupt goes through
// 2 flops for the DMA (dma_apb irq, IRQC irq) and 1 flop for the accelerator (IRQC irq). The
// read back takes long enough for them, so every job must give exactly one interrupt.
//   1-4. Accelerator, 8 jobs with START | IRQ_EN through IRQC bit 1.
//   5-8. DMA, 8 copies of 4 words with START | IRQ_EN through IRQC bit 4. Skipped when the
//        build has no DMA (reading STATUS gives a load access fault).
// Handler (uses t0..t2): mcause -> s2, increments s5. An exception returns to s6. An external
// interrupt reads IRQC PENDING, clears DONE at the source, reads its STATUS back, then MRET.
#include "test_macros.h"

    .option norelax

#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define ACCEL       0x30000000
#define A_CTRL      0x00
#define A_STATUS    0x04
#define DMA         0x40000000
#define D_SRC       0x00
#define D_DST       0x04
#define D_LEN       0x08
#define D_CTRL      0x0C
#define D_STATUS    0x10
#define CAUSE_MEI   0x8000000B
#define N_JOB       8

// Wait n loops. Uses a3.
#define DELAY(n)                 \
    li   a3, n;                  \
1:  addi a3, a3, -1;             \
    bnez a3, 1b

// Wait until s5 != 0 (at most 3000 loops), then 60 more loops. s5 must be 1 and s2 the MEI code.
#define WAIT_ONE(n)              \
    li   TESTNUM, n;             \
    li   a4, 3000;               \
1:  bnez s5, 2f;                 \
    addi a4, a4, -1;             \
    bnez a4, 1b;                 \
    j    fail;                   \
2:  DELAY(60);                   \
    li   x7, 1;                  \
    bne  s5, x7, fail;           \
    li   x7, CAUSE_MEI;          \
    bne  s2, x7, fail

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s10, IRQC
    li   s0, ACCEL
    li   s1, DMA
    li   t0, 0x800
    csrw mie, t0                        // MEIE

    // ---- Accelerator ----
    li   t0, 0x2
    sw   t0, I_ENABLE(s10)
    csrsi mstatus, 8
    li   s3, N_JOB
3:  li   s5, 0
    li   t0, 3
    sw   t0, A_CTRL(s0)                 // START | IRQ_EN
    WAIT_ONE(1)
    lw   a0, A_STATUS(s0)
    CHECK(2, a0, 0)                     // DONE cleared, not busy
    lw   a0, I_PENDING(s10)
    andi a0, a0, 0x2
    CHECK(3, a0, 0)
    addi s3, s3, -1
    bnez s3, 3b
    csrci mstatus, 8
    sw   zero, A_CTRL(s0)               // IRQ_EN off
    sw   zero, I_ENABLE(s10)

    // ---- DMA, only when the build has one ----
    li   TESTNUM, 4
    li   s5, 0
    la   s6, 4f
    lw   a0, D_STATUS(s1)
4:  bnez s5, skip_dma
    li   t0, 0x10
    sw   t0, I_ENABLE(s10)
    csrsi mstatus, 8
    li   s3, N_JOB
5:  li   s5, 0
    la   t0, src_buf
    sw   t0, D_SRC(s1)
    la   t0, dst_buf
    sw   t0, D_DST(s1)
    li   t0, 4
    sw   t0, D_LEN(s1)
    li   t0, 3
    sw   t0, D_CTRL(s1)                 // START | IRQ_EN
    WAIT_ONE(5)
    lw   a0, D_STATUS(s1)
    CHECK(6, a0, 0)                     // Not busy, DONE cleared, no ERR
    lw   a0, I_PENDING(s10)
    andi a0, a0, 0x10
    CHECK(7, a0, 0)
    la   t0, dst_buf
    lw   a0, 12(t0)
    CHECK(8, a0, 0x44444444)
    sw   zero, 12(t0)
    addi s3, s3, -1
    bnez s3, 5b
    csrci mstatus, 8
    sw   zero, D_CTRL(s1)
    sw   zero, I_ENABLE(s10)
skip_dma:
    csrw mie, zero

    TEST_PASS
    TEST_FAIL

handler:
    csrr s2, mcause
    addi s5, s5, 1
    bltz s2, 1f
    csrw mepc, s6                       // Exception: return to the label in s6
    mret
1:  li   t0, IRQC
    lw   t1, I_PENDING(t0)
    andi t2, t1, 0x10
    beqz t2, 2f
    li   t0, DMA
    li   t2, 2
    sw   t2, D_STATUS(t0)               // Clear DONE
    lw   t2, D_STATUS(t0)               // Read back before MRET
2:  andi t2, t1, 0x2
    beqz t2, 3f
    li   t0, ACCEL
    li   t2, 2
    sw   t2, A_STATUS(t0)               // Clear DONE
    lw   t2, A_STATUS(t0)               // Read back before MRET
3:  mret

TEST_DATA_BEGIN
    .align 2
src_buf: .word 0x11111111, 0x22222222, 0x33333333, 0x44444444
dst_buf: .word 0, 0, 0, 0
