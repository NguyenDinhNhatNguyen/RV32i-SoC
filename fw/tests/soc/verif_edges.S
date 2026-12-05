// verif_edges.S - SoC edge-case verification for SYSCTRL/WDT and CRC32.
//   1. WDT wrong kick key does not reload WDT_COUNT on the SoC bus; with EN=1, IRQ_EN=1,
//      RST_EN=1, the stage-1 MEI handler clears TIMEOUT (W1C) and kicks with WDT_KEY across
//      2 consecutive periods so the SoC never enters stage-2 reset (RESET_CAUSE stays PIN).
//   2. CRC32 on the SoC bus: 1B ("a" with upper garbage bits in DATA_B), CTRL=0 state
//      retention, mid-stream CTRL=1 restart discarding partial data into 5B ("hello"), and
//      store access fault on read-only RESULT.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_CAUSE     0x04
#define S_CTRL      0x0C
#define S_LOAD      0x10
#define S_KICK      0x14
#define S_COUNT     0x18
#define S_STATUS    0x1C
#define WDT_KEY     0x5A5AA5A5

#define CRC         0x20008000
#define C_CTRL      0x00
#define C_DATA_W    0x04
#define C_DATA_B    0x08
#define C_RESULT    0x0C

#define IRQC        0x20006000
#define I_ENABLE    0x04
#define IRQ_WDT     0x20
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
    li   s0, SYSCTRL
    li   s1, CRC
    li   s8, IRQC

    // ---- 1. Wrong WDT_KICK key does not reload WDT_COUNT ----
    li   TESTNUM, 1
    li   a0, 500
    sw   a0, S_LOAD(s0)
    li   a0, 1
    sw   a0, S_CTRL(s0)                 // EN=1
    li   a1, 20
1:  addi a1, a1, -1
    bnez a1, 1b
    li   a0, 0xDEADBEEF
    sw   a0, S_KICK(s0)                 // Wrong key: must not reload to ~500
    lw   a0, S_COUNT(s0)
    li   x7, 470
    bgeu a0, x7, fail
    sw   zero, S_CTRL(s0)

    // ---- 2. WDT stage-1 ISR W1C + kick survives 2 periods with RST_EN = 1 ----
    lw   a0, S_CAUSE(s0)
    CHECK(2, a0, 1)                     // RESET_CAUSE = PIN
    li   a0, 60
    sw   a0, S_LOAD(s0)
    li   a0, 1
    sw   a0, S_STATUS(s0)
    li   a0, IRQ_WDT
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0
    li   s5, 0
    li   s9, 2
    li   TESTNUM, 3
    li   a0, 0x07                       // EN=1, IRQ_EN=1, RST_EN=1
    sw   a0, S_CTRL(s0)
    csrsi mstatus, 8
2:  wfi
    bltu s5, s9, 2b
    csrci mstatus, 8

    CHECK(4, s5, 2)
    CHECK(5, s2, CAUSE_MEI)
    lw   a0, S_CAUSE(s0)
    CHECK(6, a0, 1)                     // Still PIN: zero watchdog reset occurred
    sw   zero, I_ENABLE(s8)

    // ---- 3. CRC32 1B/5B odd lengths, CTRL=0 keep, mid-stream restart, RO fault ----
    li   a0, 1
    sw   a0, C_CTRL(s1)
    li   a0, 0xABCD0061                 // "a", upper 24 bits ignored by DATA_B
    sw   a0, C_DATA_B(s1)
    lw   a0, C_RESULT(s1)
    CHECK(7, a0, 0xE8B7BE43)
    sw   zero, C_CTRL(s1)               // CTRL=0 preserves CRC state
    lw   a0, C_RESULT(s1)
    CHECK(8, a0, 0xE8B7BE43)

    // Feed partial garbage then mid-stream CTRL=1 restart into 5-byte "hello"
    li   a0, 0xBAD0BEEF
    sw   a0, C_DATA_W(s1)
    li   a0, 1
    sw   a0, C_CTRL(s1)                 // Restart discards prior state and garbage
    li   a0, 0x6C6C6568                 // "hell"
    sw   a0, C_DATA_W(s1)
    li   a0, 0x6F                       // "o"
    sw   a0, C_DATA_B(s1)
    lw   a0, C_RESULT(s1)
    CHECK(9, a0, 0x3610A686)

    // Write to read-only RESULT -> store access fault (mcause = 7)
    EXPECT_FAULT(10, 7, sw a0, C_RESULT(s1))

    TEST_PASS
    TEST_FAIL

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    bltz s2, 3f
    csrw mepc, s6
    mret
3:  li   t0, 1
    sw   t0, S_STATUS(s0)               // W1C TIMEOUT first
    li   t0, WDT_KEY
    sw   t0, S_KICK(s0)                 // Then kick to reload stage 1
    bltu s5, s9, 4f
    sw   zero, S_CTRL(s0)               // Stop WDT after 2nd survival
4:  lw   t0, S_STATUS(s0)               // Barrier read for registered IRQC output
    mret

TEST_DATA_BEGIN
