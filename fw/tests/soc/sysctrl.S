// sysctrl.S - tests SYSCTRL (slot 9, V2-06) on tb/soc/tb_soc.v. Register map: docs/spec/periph.md
// section 12. The test runs twice: once after the pin reset and once after a watchdog reset.
//
// Run 1 (RESET_CAUSE = PIN):
//   - SOC_ID, RESET_CAUSE write-1-to-clear, PSLVERR on a write to SOC_ID and on an unmapped
//     offset (access faults), CORE1_CTRL.
//   - BOOT_LOCK: an IMEM word is written through the data bus, then BOOT_LOCK is set. sw and sb
//     to that word no longer change it and do not fault. BOOT_LOCK cannot be cleared.
//   - Watchdog first stage: TIMEOUT is set, cleared by write-1-to-clear.
//   - Watchdog second stage with RST_EN = 1: writes MARKER in DMEM and waits. The SoC resets
//     and the boot ROM jumps to _start again. Fails if no reset comes.
// Run 2 (RESET_CAUSE = WDT, MARKER found in DMEM, which keeps its content across the reset):
//   - BOOT_LOCK, WDT_CTRL, WDT_LOAD, CORE1_CTRL are back to their reset values, the IMEM word is
//     writable again.
//
// Trap handler: mcause -> s2, mepc -> s3, increments s5, continues at s6.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define R_ID        0x00
#define R_CAUSE     0x04
#define R_LOCK      0x08
#define R_CTRL      0x0C
#define R_LOAD      0x10
#define R_KICK      0x14
#define R_COUNT     0x18
#define R_STATUS    0x1C
#define R_CORE1     0x20

#define SOC_ID      0x00360200
#define WDT_KEY     0x5A5AA5A5
#define MAGIC       0x5EC0DE01
#define IMEM_WORD   0x00003FF0          // Last 16 bytes of the 16 KB IMEM, not used by code

// Run code; it must trap once with mcause = cause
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
    li   s0, SYSCTRL
    li   s1, IMEM_WORD
    la   s7, marker

    lw   a0, R_CAUSE(s0)
    li   t0, 2
    beq  a0, t0, run2
    CHECK(1, a0, 1)                     // First run: reset from the pin

    // ---- Run 1: registers ---------------------------------------------------------------
    lw   a0, R_ID(s0)
    CHECK(2, a0, SOC_ID)
    li   a0, 1
    sw   a0, R_CAUSE(s0)                // Write 1 to clear PIN
    lw   a0, R_CAUSE(s0)
    CHECK(3, a0, 0)
    EXPECT_FAULT(4, 7, sw a0, R_ID(s0))         // SOC_ID is read only
    EXPECT_FAULT(5, 7, sw a0, R_COUNT(s0))      // WDT_COUNT is read only
    EXPECT_FAULT(6, 5, lw a0, 0x24(s0))         // Unmapped offset
    li   a0, 1
    sw   a0, R_CORE1(s0)
    lw   a0, R_CORE1(s0)
    CHECK(7, a0, 1)
    sw   zero, R_CORE1(s0)
    lw   a0, R_KICK(s0)
    CHECK(8, a0, 0)

    // ---- Run 1: BOOT_LOCK ---------------------------------------------------------------
    li   a0, 0x11111111
    sw   a0, 0(s1)
    lw   a0, 0(s1)
    CHECK(9, a0, 0x11111111)            // IMEM writable before the lock
    lw   a0, R_LOCK(s0)
    CHECK(10, a0, 0)
    li   a0, 1
    sw   a0, R_LOCK(s0)
    lw   a0, R_LOCK(s0)
    CHECK(11, a0, 1)
    li   s5, 0
    li   a0, 0x22222222
    sw   a0, 0(s1)                      // Dropped, no fault
    li   a0, 0x5A
    sb   a0, 1(s1)                      // Byte write (read-modify-write) also dropped
    lw   a0, 0(s1)
    CHECK(12, a0, 0x11111111)
    CHECK(13, s5, 0)                    // No trap
    sw   zero, R_LOCK(s0)               // A 0 does not clear the lock
    lw   a0, R_LOCK(s0)
    CHECK(14, a0, 1)

    // ---- Run 1: watchdog first stage ----------------------------------------------------
    li   a0, 100
    sw   a0, R_LOAD(s0)
    li   a0, 1
    sw   a0, R_CTRL(s0)                 // EN, loads WDT_COUNT from WDT_LOAD
    lw   a0, R_COUNT(s0)
    li   TESTNUM, 15
    li   t0, 100
    bgtu a0, t0, fail                   // Counting down from 100
    beqz a0, fail
    li   a0, 0x12345678
    sw   a0, R_KICK(s0)                 // Wrong key: ignored, no fault
    li   a0, WDT_KEY
    sw   a0, R_KICK(s0)
    lw   a0, R_COUNT(s0)
    li   TESTNUM, 16
    li   t0, 90
    bltu a0, t0, fail                   // Reloaded to 100 a few cycles ago
    li   TESTNUM, 17
    li   a1, 1000
2:  lw   a0, R_STATUS(s0)
    bnez a0, 3f
    addi a1, a1, -1
    bnez a1, 2b
    j    fail                           // TIMEOUT never set
3:  CHECK(18, a0, 1)
    sw   zero, R_CTRL(s0)               // Stop
    li   a0, 1
    sw   a0, R_STATUS(s0)               // Write 1 to clear
    lw   a0, R_STATUS(s0)
    CHECK(19, a0, 0)

    // ---- Run 1: watchdog reset ----------------------------------------------------------
    li   a0, MAGIC
    sw   a0, 0(s7)                      // DMEM keeps it across the reset
    li   a0, 50
    sw   a0, R_LOAD(s0)
    li   a0, 5
    sw   a0, R_CTRL(s0)                 // EN, RST_EN: reset after two expiries
    li   TESTNUM, 20
    li   a1, 2000
4:  addi a1, a1, -1
    bnez a1, 4b
    j    fail                           // No reset came

    // ---- Run 2: after the watchdog reset ------------------------------------------------
run2:
    lw   a0, 0(s7)
    CHECK(21, a0, MAGIC)                // Run 1 reached the watchdog reset
    lw   a0, R_CAUSE(s0)
    CHECK(22, a0, 2)                    // WDT only, PIN stays 0
    lw   a0, R_LOCK(s0)
    CHECK(23, a0, 0)                    // The watchdog reset opens the lock
    lw   a0, R_CTRL(s0)
    CHECK(24, a0, 0)                    // Watchdog off
    lw   a0, R_LOAD(s0)
    CHECK(25, a0, 0xFFFFFFFF)
    lw   a0, R_STATUS(s0)
    CHECK(26, a0, 0)
    lw   a0, R_CORE1(s0)
    CHECK(27, a0, 0)
    lw   a0, 0(s1)
    CHECK(28, a0, 0x11111111)           // IMEM keeps its content
    li   a0, 0x33333333
    sw   a0, 0(s1)
    lw   a0, 0(s1)
    CHECK(29, a0, 0x33333333)           // Writable again
    li   a0, 2
    sw   a0, R_CAUSE(s0)
    lw   a0, R_CAUSE(s0)
    CHECK(30, a0, 0)

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    csrr s3, mepc
    addi s5, s5, 1
    csrw mepc, s6
    mret

TEST_DATA_BEGIN
    .align 2
marker: .word 0
