// cov_gaps.S - situations that make cov-soc showed no other SoC test creates (ENABLE_DMA = 1):
//   1. The DMA copies 128 words while the core writes DMEM with sb and sh. A partial write has
//      one wait state, so the DMA often asks for the bus while the core waits and the arbiter
//      must hold its grant. Both buffers must be correct.
//   2. The DMA reads an unmapped address: DONE and ERR are set, nothing is written.
//   3. Jump to an unmapped address: instruction access fault, mepc and mtval = that address.
//   4. A SYSTEM instruction that is not ECALL, EBREAK, MRET or WFI (URET): illegal instruction.
//   5. UART with TXEN = RXEN = 0: a byte stays in the TX FIFO, and goes out after enabling.
#include "test_macros.h"

#define DMA         0x40000000
#define D_SRC       0x00
#define D_DST       0x04
#define D_LEN       0x08
#define D_CTRL      0x0C
#define D_STATUS    0x10
#define UART        0x20001000
#define U_DATA      0x00
#define U_STATUS    0x04
#define U_CTRL      0x08
#define U_BAUD      0x0C
#define U_RXNE      0x10
#define UNMAPPED    0x50000000
#define WORDS       128

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, DMA
    li   s1, UART

    // ---- 1. DMA and partial writes of the core at the same time ----
    la   a0, src_buf
    li   a1, WORDS
    li   a2, 0x1234ABCD
1:  sw   a2, 0(a0)
    addi a2, a2, 0x377
    addi a0, a0, 4
    addi a1, a1, -1
    bnez a1, 1b
    la   a0, src_buf
    sw   a0, D_SRC(s0)
    la   a0, dst_buf
    sw   a0, D_DST(s0)
    li   a0, WORDS
    sw   a0, D_LEN(s0)
    li   a0, 1
    sw   a0, D_CTRL(s0)
    la   a0, cpu_buf
    li   a1, 48
    li   a2, 0x41
2:  sb   a2, 0(a0)
    sb   a2, 1(a0)
    addi a3, a2, 1
    sb   a3, 2(a0)
    sb   a3, 3(a0)
    sh   a2, 4(a0)
    nop
    sh   a3, 6(a0)
    addi a2, a2, 1
    addi a0, a0, 8
    addi a1, a1, -1
    bnez a1, 2b
3:  lw   a0, D_STATUS(s0)
    andi a1, a0, 1
    bnez a1, 3b
    CHECK(1, a0, 2)                     // DONE, no ERR
    li   TESTNUM, 2
    la   a0, dst_buf
    li   a1, WORDS
    li   a2, 0x1234ABCD
4:  lw   a3, 0(a0)
    bne  a3, a2, fail
    addi a2, a2, 0x377
    addi a0, a0, 4
    addi a1, a1, -1
    bnez a1, 4b
    li   TESTNUM, 3
    la   a0, cpu_buf
    li   a1, 48
    li   a2, 0x41
5:  addi a3, a2, 1
    slli a4, a2, 8
    or   a4, a4, a2                     // Low half: two bytes a2
    slli a5, a3, 8
    or   a5, a5, a3
    slli a5, a5, 16
    or   a4, a4, a5                     // High half: two bytes a3
    lw   a5, 0(a0)
    bne  a5, a4, fail
    slli a4, a3, 16
    or   a4, a4, a2                     // sh a2, sh a3
    lw   a5, 4(a0)
    bne  a5, a4, fail
    addi a2, a2, 1
    addi a0, a0, 8
    addi a1, a1, -1
    bnez a1, 5b

    // ---- 2. DMA read error ----
    li   a0, 6
    sw   a0, D_STATUS(s0)
    li   a0, UNMAPPED
    sw   a0, D_SRC(s0)
    la   a0, guard
    sw   a0, D_DST(s0)
    li   a0, 2
    sw   a0, D_LEN(s0)
    li   a0, 1
    sw   a0, D_CTRL(s0)
6:  lw   a0, D_STATUS(s0)
    andi a1, a0, 1
    bnez a1, 6b
    CHECK(4, a0, 6)                     // DONE and ERR
    la   a1, guard
    lw   a0, 0(a1)
    CHECK(5, a0, 0x600DF00D)
    li   a0, 6
    sw   a0, D_STATUS(s0)

    // ---- 3. Instruction access fault ----
    la   s6, 7f                         // Where the handler returns
    li   s5, 0
    li   TESTNUM, 6
    li   a0, UNMAPPED
    jr   a0
7:  CHECK(7, s5, 1)
    CHECK(8, s2, 1)
    CHECK(9, s3, UNMAPPED)
    CHECK(10, s4, UNMAPPED)

    // ---- 4. Illegal SYSTEM instruction ----
    la   s6, 8f
    li   s5, 0
    li   TESTNUM, 11
illegal:
    .word 0x00200073                    // URET, there is no user mode trap support
    j    fail
8:  CHECK(12, s5, 1)
    CHECK(13, s2, 2)
    la   a0, illegal
    li   TESTNUM, 14
    bne  s3, a0, fail

    // ---- 5. UART with both directions off ----
    li   a0, 1
    sw   a0, U_BAUD(s1)
    sw   zero, U_CTRL(s1)
    li   a0, 0x55
    sw   a0, U_DATA(s1)
    li   a1, 400                        // Longer than one frame (160 cycles)
9:  addi a1, a1, -1
    bnez a1, 9b
    lw   a0, U_STATUS(s1)
    andi a0, a0, U_RXNE
    CHECK(15, a0, 0)                    // Nothing was sent
    li   a0, 3
    sw   a0, U_CTRL(s1)
    li   TESTNUM, 16
    li   a1, 1000
10: addi a1, a1, -1
    beqz a1, fail
    lw   a0, U_STATUS(s1)
    andi a0, a0, U_RXNE
    beqz a0, 10b
    lw   a0, U_DATA(s1)
    andi a0, a0, 0xFF
    CHECK(17, a0, 0x55)                 // The loopback brings the byte back

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    csrr s3, mepc
    csrr s4, mtval
    addi s5, s5, 1
    csrw mepc, s6
    mret

TEST_DATA_BEGIN
    .align 2
guard:
    .word 0x600DF00D, 0
src_buf:
    .space WORDS * 4
dst_buf:
    .space WORDS * 4
cpu_buf:
    .space 48 * 8
