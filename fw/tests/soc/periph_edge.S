// periph_edge.S - edge cases of the accelerator and SPI register maps on tb/soc/tb_soc.v.
// Accelerator (rtl/accel/accel_apb.v:31-33, rtl/accel/accel_wrapper.v):
//   1-2. Holes inside A_BUF, B_BUF and C_BUF (0x110-0x1FC, 0x210-0x2FC, 0x340-0x3FC) read 0
//        without a trap.
//   3-5. Writes to the A_BUF and B_BUF holes are dropped without a trap, A_BUF and B_BUF keep
//        their content and the holes still read 0.
//   6-7. A write to INFO is dropped without a trap, INFO still reads 0x0408_140A.
//   8. Offset 0x00C still gives PSLVERR (load access fault), as docs/spec/accel.md section 2.
// SPI (rtl/periph/spi_apb.v:81-90, tb_soc loops spi_mosi back to spi_miso):
//   9-12. A write to DATA while BUSY = 1 is dropped: the frame sends the first byte, no second
//        frame starts, and a write after BUSY = 0 sends normally.
// Handler: mcause -> s2, increments s5, returns to s6.
#include "test_macros.h"

    .option norelax

#define ACCEL       0x30000000
#define A_INFO      0x008
#define INFO_VAL    0x0408140A
#define SPI         0x20003000
#define P_DATA      0x00
#define P_STATUS    0x04
#define P_CTRL      0x08

// Load from ACCEL + off must read 0 without a trap. Uses a0, x7.
#define HOLE0(n, off)            \
    li   TESTNUM, n;             \
    li   s5, 0;                  \
    la   s6, fail;               \
    lw   a0, off(s0);            \
    bnez a0, fail;               \
    bnez s5, fail

// Store to ACCEL + off must not trap. Uses a0.
#define HOLE_WR(n, off)          \
    li   TESTNUM, n;             \
    li   s5, 0;                  \
    la   s6, fail;               \
    li   a0, -1;                 \
    sw   a0, off(s0);            \
    bnez s5, fail

// Wait until SPI BUSY = 0, at most 3000 loops. Uses a1, a4.
#define SPI_WAIT(n)              \
    li   TESTNUM, n;             \
    li   a4, 3000;               \
1:  lw   a1, P_STATUS(s1);       \
    andi a1, a1, 1;              \
    beqz a1, 2f;                 \
    addi a4, a4, -1;             \
    bnez a4, 1b;                 \
    j    fail;                   \
2:

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, ACCEL
    li   s1, SPI
    la   s6, fail

    // ---- Accelerator: fill A_BUF and B_BUF ----
    la   t2, pat
    li   t3, 0
1:  add  t4, t2, t3
    lw   t5, 0(t4)
    add  t4, s0, t3
    sw   t5, 0x100(t4)
    lw   t5, 16(t2)
    sw   t5, 0x200(t4)
    addi t3, t3, 4
    li   t4, 16
    blt  t3, t4, 1b

    HOLE0(1, 0x110)
    HOLE0(1, 0x1FC)
    HOLE0(1, 0x210)
    HOLE0(2, 0x2FC)
    HOLE0(2, 0x340)
    HOLE0(2, 0x3FC)

    HOLE_WR(3, 0x110)
    HOLE_WR(3, 0x1FC)
    HOLE_WR(3, 0x210)
    HOLE_WR(3, 0x2FC)
    // A_BUF and B_BUF unchanged
    li   TESTNUM, 4
    la   t6, pat                        // Not t2: x7 is t2
    li   t3, 0
2:  add  t4, s0, t3
    lw   a0, 0x100(t4)
    add  t5, t6, t3
    lw   x7, 0(t5)
    bne  a0, x7, fail
    lw   a0, 0x200(t4)
    lw   x7, 16(t6)
    bne  a0, x7, fail
    addi t3, t3, 4
    li   t4, 16
    blt  t3, t4, 2b
    HOLE0(5, 0x110)
    HOLE0(5, 0x2FC)

    // INFO is read only, a write is dropped without a trap
    li   TESTNUM, 6
    li   s5, 0
    la   s6, fail
    li   a0, 0x12345678
    sw   a0, A_INFO(s0)
    bnez s5, fail
    lw   a0, A_INFO(s0)
    CHECK(7, a0, INFO_VAL)

    // Offset 0x00C is outside the register map: PSLVERR
    li   TESTNUM, 8
    li   s5, 0
    la   s6, 3f
    lw   a0, 0x00C(s0)
    j    fail
3:  li   x7, 1
    bne  s5, x7, fail
    li   x7, 5
    bne  s2, x7, fail

    // ---- SPI: a write to DATA while BUSY is dropped ----
    li   s5, 0
    la   s6, fail
    li   t0, (0x20 << 8)                // DIV = 0x20, CPOL = 0, CPHA = 0, cs_n = 0
    sw   t0, P_CTRL(s1)
    li   t0, 0xA5
    sw   t0, P_DATA(s1)
    lw   a1, P_STATUS(s1)
    andi a1, a1, 1
    CHECK(9, a1, 1)                     // BUSY
    li   t0, 0x3C
    sw   t0, P_DATA(s1)                 // Dropped
    SPI_WAIT(10)
    lw   a0, P_DATA(s1)
    andi a0, a0, 0xFF
    CHECK(10, a0, 0xA5)                 // Loopback of the first byte only
    li   a3, 100
4:  addi a3, a3, -1
    bnez a3, 4b
    lw   a1, P_STATUS(s1)
    andi a1, a1, 1
    CHECK(11, a1, 0)                    // No second frame
    li   t0, 0x3C
    sw   t0, P_DATA(s1)
    SPI_WAIT(12)
    lw   a0, P_DATA(s1)
    andi a0, a0, 0xFF
    CHECK(12, a0, 0x3C)
    li   t0, 1
    sw   t0, P_CTRL(s1)                 // cs_n high
    li   TESTNUM, 13
    bnez s5, fail

    TEST_PASS
    TEST_FAIL

handler:
    csrr s2, mcause
    addi s5, s5, 1
    csrw mepc, s6
    mret

TEST_DATA_BEGIN
    .align 2
pat:
    .word 0x04030201, 0x08070605, 0x0C0B0A09, 0x100F0E0D    // A_BUF
    .word 0x1D1C1B1A                                        // B_BUF, same word 4 times
