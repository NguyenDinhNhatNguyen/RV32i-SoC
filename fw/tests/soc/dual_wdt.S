// dual_wdt.S - reset and restart of the second core (V2-29, tier S3) on tb/soc/tb_soc.v, built
// only with CORE1=1. The code of core 1 is in the section .core1 (link_dual.ld), preloaded into
// IMEM1 by tb_soc (+imem1). Core 1 adds 1 to START when it starts at 0x0000_8000, writes MAGIC,
// then adds 1 to BEAT in a loop of loads and stores. The test runs twice, like sysctrl.S.
//
// Run 1 (RESET_CAUSE = PIN):
//   1. Reset from the pin.
//   2. RUN = 1: core 1 starts (MAGIC), START = 1, BEAT moves.
//   3. Watchdog reset with RST_EN while core 1 is in its store loop. Fails if no reset comes.
// Run 2 (RESET_CAUSE = WDT, MARKER found in DMEM):
//   4. CORE1_CTRL is back to 0 and core 1 is held in reset: BEAT stays still, START = 1.
//   5. IMEM1 keeps its content across the reset.
//   6. RUN = 1 again: core 1 starts over from 0x0000_8000 (START = 2), not where it stopped.
//   7. RUN = 0 stops core 1 in the middle of its loop, core 0 still uses the bus, BEAT stays
//      still. RUN = 1 starts it over once more (START = 3).
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define R_CAUSE     0x04
#define R_CTRL      0x0C
#define R_LOAD      0x10
#define R_CORE1     0x20
#define IMEM1       0x00008000
#define FLAG        0x10002000          // Upper half of DMEM
#define MAGIC       0xC0DE1D0C
#define MARKER      0x5EC0DE02
// FLAG + n: 0 MAGIC, 4 START, 8 BEAT

// Fails with test n if the word at FLAG + 0 is not MAGIC within 5000 loops. Uses a3, x7, x14.
#define WAIT_MAGIC(n)            \
    li   TESTNUM, n;             \
    li   x7, MAGIC;              \
    li   a3, 5000;               \
1:  lw   x14, 0(s0);             \
    beq  x14, x7, 2f;            \
    addi a3, a3, -1;             \
    bnez a3, 1b;                 \
    j    fail;                   \
2:

// a1 = BEAT, wait 300 loops, a2 = BEAT. Uses a3.
#define READ_BEAT_TWICE          \
    lw   a1, 8(s0);              \
    li   a3, 300;                \
1:  addi a3, a3, -1;             \
    bnez a3, 1b;                 \
    lw   a2, 8(s0)

// Wait n loops. Uses a3.
#define DELAY(n)                 \
    li   a3, n;                  \
1:  addi a3, a3, -1;             \
    bnez a3, 1b

TEST_CODE_BEGIN
    li   s0, FLAG
    li   s1, SYSCTRL
    la   s7, marker

    lw   a0, R_CAUSE(s1)
    li   t0, 2
    beq  a0, t0, run2
    CHECK(1, a0, 1)                     // First run: reset from the pin

    // ---- Run 1 --------------------------------------------------------------------------
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    sw   zero, 8(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    WAIT_MAGIC(2)
    lw   a0, 4(s0)
    CHECK(3, a0, 1)
    READ_BEAT_TWICE
    li   TESTNUM, 4
    beq  a1, a2, fail                   // Core 1 is running
    li   t0, IMEM1
    lw   a0, 0(t0)
    sw   a0, 4(s7)                      // First word of IMEM1, checked in run 2
    li   a0, MARKER
    sw   a0, 0(s7)                      // DMEM keeps it across the reset
    li   a0, 50
    sw   a0, R_LOAD(s1)
    li   a0, 5
    sw   a0, R_CTRL(s1)                 // EN, RST_EN: reset after two expiries
    li   TESTNUM, 5
    DELAY(2000)
    j    fail                           // No reset came

    // ---- Run 2: after the watchdog reset ------------------------------------------------
run2:
    lw   a0, 0(s7)
    CHECK(6, a0, MARKER)                // Run 1 reached the watchdog reset
    lw   a0, R_CORE1(s1)
    CHECK(7, a0, 0)                     // RUN back to 0
    READ_BEAT_TWICE
    li   TESTNUM, 8
    beqz a1, fail                       // Core 1 ran in run 1
    bne  a1, a2, fail                   // and is held in reset now
    lw   a0, 4(s0)
    CHECK(9, a0, 1)
    li   t0, IMEM1
    lw   a0, 0(t0)
    lw   a1, 4(s7)
    li   TESTNUM, 10
    bne  a0, a1, fail                   // IMEM1 keeps its content

    // Start core 1 again: it begins at 0x0000_8000 with START = 2
    sw   zero, 0(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    WAIT_MAGIC(11)
    lw   a0, 4(s0)
    CHECK(12, a0, 2)
    READ_BEAT_TWICE
    li   TESTNUM, 13
    beq  a1, a2, fail

    // RUN = 0 in the middle of the loop of core 1, then start it once more
    sw   zero, R_CORE1(s1)
    DELAY(20)                           // A store of core 1 already on the bus finishes
    READ_BEAT_TWICE
    li   TESTNUM, 14
    bne  a1, a2, fail
    li   a0, 0x600DF00D
    sw   a0, 12(s0)
    lw   a1, 12(s0)
    li   TESTNUM, 15
    bne  a0, a1, fail                   // The bus still serves core 0
    sw   zero, 0(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
    WAIT_MAGIC(16)
    lw   a0, 4(s0)
    CHECK(17, a0, 3)
    READ_BEAT_TWICE
    li   TESTNUM, 18
    beq  a1, a2, fail
    sw   zero, R_CORE1(s1)

    li   a0, 2
    sw   a0, R_CAUSE(s1)
    lw   a0, R_CAUSE(s1)
    CHECK(19, a0, 0)

    TEST_PASS
    TEST_FAIL

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    lw   t0, 4(s0)
    addi t0, t0, 1
    sw   t0, 4(s0)                      // START + 1
    li   t0, MAGIC
    sw   t0, 0(s0)
3:  lw   t0, 8(s0)
    addi t0, t0, 1
    sw   t0, 8(s0)                      // BEAT + 1
    j    3b

TEST_DATA_BEGIN
    .align 2
marker: .word 0, 0
