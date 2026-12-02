// crc_irq.S - tests CRC32 (slot 10) and the GPIO and SPI interrupts of soc_top (V2-22) on
// tb/soc/tb_soc.v. Register map: docs/spec/periph.md.
//   - CRC32: check value 0xCBF43926 of "123456789", then restart.
//   - GPIO: pin 4 is an output, tb_soc loops it back, so a write makes a rising edge.
//   - SPI: the done interrupt after one transfer through the tb loopback.
//   - An address with no APB slot (0x2000_F000) gives an access fault (slot 9 is SYSCTRL now).
//
// Trap handler: mcause -> s2, mepc -> s3, IRQC PENDING -> s4, increments s5. For an interrupt
// it clears the source at the peripheral and returns, for an exception it returns to s6.
#include "test_macros.h"

#define GPIO        0x20002000
#define SPI         0x20003000
#define IRQC        0x20006000
#define NOSLOT      0x2000F000
#define CRC         0x20008000

#define G_OUT       0x00
#define G_DIR       0x08
#define G_IRQ_EN    0x0C
#define G_IRQ_ST    0x10
#define S_DATA      0x00
#define S_STATUS    0x04
#define S_CTRL      0x08
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define C_CTRL      0x00
#define C_DATA_W    0x04
#define C_DATA_B    0x08
#define C_RESULT    0x0C

#define PIN4        0x10
#define IRQ_GPIO    0x04                // IRQC bit 2
#define IRQ_SPI     0x08                // IRQC bit 3
#define CAUSE_MEI   0x8000000B

// Wait until the handler ran once (or fail after a timeout)
#define WAIT_IRQ                 \
    li   a1, 2000;               \
3:  bnez s5, 4f;                 \
    addi a1, a1, -1;             \
    bnez a1, 3b;                 \
    j    fail;                   \
4:

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, CRC
    li   s1, GPIO
    li   s7, SPI
    li   s8, IRQC

    // ---- CRC32 ----------------------------------------------------------------------
    li   a0, 1
    sw   a0, C_CTRL(s0)
    li   a0, 0x34333231                 // "1234"
    sw   a0, C_DATA_W(s0)
    li   a0, 0x38373635                 // "5678"
    sw   a0, C_DATA_W(s0)
    li   a0, 0x39                       // "9"
    sw   a0, C_DATA_B(s0)
    lw   a0, C_RESULT(s0)
    CHECK(2, a0, 0xCBF43926)
    li   a0, 1
    sw   a0, C_CTRL(s0)
    lw   a0, C_RESULT(s0)
    CHECK(3, a0, 0)

    // ---- GPIO rising edge interrupt ---------------------------------------------------
    sw   zero, G_OUT(s1)
    li   a0, PIN4
    sw   a0, G_DIR(s1)
    li   a1, 8
1:  addi a1, a1, -1                     // Input synchronizer
    bnez a1, 1b
    li   a0, -1
    sw   a0, G_IRQ_ST(s1)               // Clear edges seen since reset
    li   a0, PIN4
    sw   a0, G_IRQ_EN(s1)
    li   a0, IRQ_GPIO
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0                        // MEIE
    csrsi mstatus, 8                    // MIE
    li   s5, 0
    li   TESTNUM, 4
    li   a0, PIN4
    sw   a0, G_OUT(s1)                  // Rising edge on pin 4
    WAIT_IRQ
    CHECK(5, s2, CAUSE_MEI)
    CHECK(6, s4, IRQ_GPIO)
    CHECK(7, s5, 1)
    lw   a0, G_IRQ_ST(s1)
    CHECK(8, a0, 0)                     // Cleared by the handler

    // ---- SPI done interrupt -----------------------------------------------------------
    li   a0, IRQ_SPI
    sw   a0, I_ENABLE(s8)
    li   a0, 0x108                      // Divider 1, IE, mode 0, cs_n = 0
    sw   a0, S_CTRL(s7)
    li   s5, 0
    li   TESTNUM, 9
    li   a0, 0xA7
    sw   a0, S_DATA(s7)
    WAIT_IRQ
    CHECK(10, s2, CAUSE_MEI)
    CHECK(11, s4, IRQ_SPI)
    CHECK(12, s5, 1)
    lw   a0, S_STATUS(s7)
    CHECK(13, a0, 0)                    // DONE cleared by the handler
    lw   a0, S_DATA(s7)
    CHECK(14, a0, 0xA7)
    csrci mstatus, 8
    li   a0, 1
    sw   a0, S_CTRL(s7)

    // ---- No APB slot ------------------------------------------------------------------
    li   a2, NOSLOT
    li   TESTNUM, 15
    li   s5, 0
    la   s6, 5f
    lw   a0, 0(a2)
    j    fail
5:  CHECK(16, s2, 5)                    // Load access fault

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    csrr s3, mepc
    addi s5, s5, 1
    bltz s2, 6f
    csrw mepc, s6                       // Exception: continue at s6
    mret
6:  lw   s4, I_PENDING(s8)
    li   t0, -1
    sw   t0, G_IRQ_ST(s1)
    li   t0, 2
    sw   t0, S_STATUS(s7)
    mret
TEST_DATA_BEGIN
