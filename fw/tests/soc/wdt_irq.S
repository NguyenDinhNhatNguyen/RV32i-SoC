// wdt_irq.S - watchdog interrupt of SYSCTRL through IRQC bit 5 (V2-06) on tb/soc/tb_soc.v.
// RST_EN stays 0, the watchdog reset itself is tested by sysctrl.S. Register map:
// docs/spec/periph.md sections 4 and 12.
//   1. WDT_LOAD = 0, EN and IRQ_EN: TIMEOUT is set right away and IRQC PENDING bit 5 follows
//      it, with no interrupt while IRQC ENABLE bit 5 = 0.
//   2. IRQC ENABLE bit 5 and MIE: one external interrupt, mcause = MEI, PENDING bit 5 set in
//      the handler. The handler stops the watchdog and clears TIMEOUT (W1C), the level drops.
//   3. IRQ_EN = 0: TIMEOUT is set, PENDING bit 5 stays 0 (irq = TIMEOUT & IRQ_EN).
//   4. A new WDT_LOAD only applies at the next reload: COUNT keeps counting from the old
//      value, a kick then loads the new one.
//
// Handler: mcause -> s2, IRQC PENDING -> s4, increments s5.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_CTRL      0x0C
#define S_LOAD      0x10
#define S_KICK      0x14
#define S_COUNT     0x18
#define S_STATUS    0x1C
#define WDT_KEY     0x5A5AA5A5
#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#define IRQ_WDT     0x20                // IRQC bit 5
#define CAUSE_MEI   0x8000000B

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s0, SYSCTRL
    li   s8, IRQC
    li   s5, 0

    // 1. LOAD = 0: TIMEOUT at once, PENDING bit 5, no interrupt
    li   TESTNUM, 1
    sw   zero, S_LOAD(s0)
    li   t0, 3
    sw   t0, S_CTRL(s0)                 // EN, IRQ_EN
    lw   x14, S_STATUS(s0)
    li   x7, 1
    bne  x14, x7, fail
    lw   x14, I_PENDING(s8)
    andi x14, x14, IRQ_WDT
    li   x7, IRQ_WDT
    bne  x14, x7, fail
    bnez s5, fail

    // 2. Enable the source in IRQC: one external interrupt from the watchdog
    li   TESTNUM, 2
    li   t0, 0x800
    csrw mie, t0                        // MEIE
    li   t0, IRQ_WDT
    sw   t0, I_ENABLE(s8)
    csrsi mstatus, 8                    // MIE
    li   a3, 200
1:  bnez s5, 2f
    addi a3, a3, -1
    bnez a3, 1b
    j    fail
2:  csrci mstatus, 8
    li   x7, CAUSE_MEI
    bne  s2, x7, fail
    andi x14, s4, IRQ_WDT
    li   x7, IRQ_WDT
    bne  x14, x7, fail
    li   x7, 1
    bne  s5, x7, fail                   // Exactly once
    lw   x14, S_STATUS(s0)
    bnez x14, fail                      // The handler cleared TIMEOUT
    lw   x14, I_PENDING(s8)
    andi x14, x14, IRQ_WDT
    bnez x14, fail
    sw   zero, I_ENABLE(s8)

    // 3. IRQ_EN = 0: TIMEOUT without PENDING
    li   TESTNUM, 3
    li   t0, 1
    sw   t0, S_CTRL(s0)                 // EN only, LOAD is still 0
    lw   x14, S_STATUS(s0)
    li   x7, 1
    bne  x14, x7, fail
    lw   x14, I_PENDING(s8)
    andi x14, x14, IRQ_WDT
    bnez x14, fail
    sw   zero, S_CTRL(s0)
    li   t0, 1
    sw   t0, S_STATUS(s0)

    // 4. A new LOAD applies at the next reload only
    li   TESTNUM, 4
    li   t0, 1000
    sw   t0, S_LOAD(s0)
    li   t0, 1
    sw   t0, S_CTRL(s0)                 // EN 0 -> 1 loads 1000
    li   t0, 20
    sw   t0, S_LOAD(s0)
    lw   x14, S_COUNT(s0)
    li   x7, 900
    bltu x14, x7, fail                  // Still counting from 1000
    li   t0, WDT_KEY
    sw   t0, S_KICK(s0)
    lw   x14, S_COUNT(s0)
    li   x7, 21
    bgeu x14, x7, fail                  // The kick loaded 20
    sw   zero, S_CTRL(s0)

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    lw   s4, I_PENDING(s8)
    addi s5, s5, 1
    sw   zero, S_CTRL(s0)               // Stop the watchdog
    li   t0, 1
    sw   t0, S_STATUS(s0)               // Clear TIMEOUT, the level drops
    nop                                 // Give the IRQC output flop time to drop
    nop
    nop
    nop
    mret
TEST_DATA_BEGIN
