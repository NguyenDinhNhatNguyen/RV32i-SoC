// dma_edge.S - DMA edge cases on soc_top (ENABLE_DMA = 1):
//   1. LEN = 0 with IRQ_EN = 1 sets DONE at once and raises MEI through IRQC bit 4.
//   2. With SYSCTRL.BOOT_LOCK = 1, a DMA copy targeting IMEM completes cleanly (DONE=1,
//      ERR=0) while the locked IMEM words remain unchanged.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define S_LOCK      0x08
#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define DMA         0x40000000
#define D_SRC       0x00
#define D_DST       0x04
#define D_LEN       0x08
#define D_CTRL      0x0C
#define D_STATUS    0x10
#define IMEM_SPARE  0x00003F00
#define IRQ_DMA     0x10
#define CAUSE_MEI   0x8000000B

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, DMA
    li   s1, SYSCTRL
    li   s3, IMEM_SPARE
    li   s8, IRQC

    // 1. LEN = 0 with IRQ_EN = 1 triggers external interrupt via IRQC bit 4
    la   a0, pat_b
    sw   a0, D_SRC(s0)
    la   a0, dst_tmp
    sw   a0, D_DST(s0)
    sw   zero, D_LEN(s0)
    li   a0, 0x06
    sw   a0, D_STATUS(s0)               // Clear DONE/ERR
    li   a0, IRQ_DMA
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0
    li   s5, 0
    li   TESTNUM, 1
    li   a0, 0x03                       // START | IRQ_EN
    sw   a0, D_CTRL(s0)
    csrsi mstatus, 8
1:  wfi
    beqz s5, 1b
    csrci mstatus, 8
    CHECK(2, s5, 1)
    CHECK(3, s2, CAUSE_MEI)
    CHECK(4, s4, IRQ_DMA)
    sw   zero, I_ENABLE(s8)
    sw   zero, D_CTRL(s0)

    // 2. Seed IMEM_SPARE before lock, set BOOT_LOCK = 1, verify DMA -> IMEM is dropped silently
    li   a0, 0x11223344
    sw   a0, 0(s3)
    li   a0, 0x55667788
    sw   a0, 4(s3)
    li   a0, 1
    sw   a0, S_LOCK(s1)
    li   a0, 2
    sw   a0, D_STATUS(s0)
    la   a0, pat_b
    sw   a0, D_SRC(s0)
    sw   s3, D_DST(s0)
    li   a0, 2
    sw   a0, D_LEN(s0)
    li   a0, 1
    sw   a0, D_CTRL(s0)
2:  lw   a0, D_STATUS(s0)
    andi a1, a0, 2
    beqz a1, 2b
    CHECK(5, a0, 2)                     // DONE=1, ERR=0 (writes dropped silently)
    lw   a0, 0(s3)
    CHECK(6, a0, 0x11223344)
    lw   a0, 4(s3)
    CHECK(7, a0, 0x55667788)

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    lw   s4, I_PENDING(s8)
    andi s4, s4, IRQ_DMA
    li   t0, 6
    sw   t0, D_STATUS(s0)
    lw   t0, D_STATUS(s0)
    mret

TEST_DATA_BEGIN
    .align 2
pat_b:
    .word 0xAABBCCDD, 0xEEFF0011
dst_tmp:
    .word 0, 0
