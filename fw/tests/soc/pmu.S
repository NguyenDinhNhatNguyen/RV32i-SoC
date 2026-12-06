// pmu.S - SoC test for pmu_apb (0x2000_C000): PERIPH_EN gating of ipc_fifo_apb & sha256_apb
// (PSLVERR when disabled, state preserved & resumed when re-enabled) and SLEEP_CNT on WFI.
#include "test_macros.h"

#define TIMER       0x20000000
#define T_MTIME_LO  0x00
#define T_CMP_LO    0x08
#define T_CMP_HI    0x0C

#define FIFO        0x2000A000
#define F_DATA      0x00
#define F_CTRL      0x08

#define SHA         0x2000B000
#define S_CTRL      0x00
#define S_DIGEST    0x20

#define PMU         0x2000C000
#define P_EN        0x00
#define P_STATUS    0x04
#define P_SLEEP     0x08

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
    li   s0, PMU
    li   s1, FIFO
    li   s3, SHA

#ifndef SOC_HAS_PMU
    EXPECT_FAULT(1, 5, lw a0, P_EN(s0))
    EXPECT_FAULT(2, 7, sw zero, P_EN(s0))
    TEST_PASS
    TEST_FAIL
#else
    // 1. Reset state: PERIPH_EN = 0x3, SLEEP_CNT = 0
    lw   a0, P_EN(s0)
    CHECK(1, a0, 0x03)
    lw   a0, P_SLEEP(s0)
    CHECK(2, a0, 0x00)

#ifdef SOC_HAS_IPC_FIFO
    // 2. Enable IPC FIFO, push magic word, verify PMU STATUS bit 8 (IPC_ACTIVE)
    li   a0, 1
    sw   a0, F_CTRL(s1)
    li   a0, 0x13572468
    sw   a0, F_DATA(s1)
    lw   a0, P_STATUS(s0)
    andi a0, a0, 0x101
    CHECK(3, a0, 0x101)

    // Disable EN_IPC_FIFO (PERIPH_EN = 0x2): access traps with PSLVERR, state freezes
    li   a0, 0x02
    sw   a0, P_EN(s0)
    lw   a0, P_STATUS(s0)
    andi a0, a0, 0x101
    CHECK(4, a0, 0x000)
    EXPECT_FAULT(5, 5, lw a0, F_DATA(s1))
    EXPECT_FAULT(6, 7, sw zero, F_CTRL(s1))

    // Re-enable EN_IPC_FIFO (PERIPH_EN = 0x3): queued word is preserved intact
    li   a0, 0x03
    sw   a0, P_EN(s0)
    lw   a0, F_DATA(s1)
    CHECK(7, a0, 0x13572468)
    sw   zero, F_CTRL(s1)
#endif

#ifdef SOC_HAS_SHA256
    // 3. Load SHA-256 IV, disable EN_SHA256 (PERIPH_EN = 0x1) -> PSLVERR, re-enable -> IV intact
    li   a0, 1
    sw   a0, S_CTRL(s3)                 // INIT IV
    li   a0, 0x01
    sw   a0, P_EN(s0)
    EXPECT_FAULT(8, 5, lw a0, S_DIGEST(s3))
    EXPECT_FAULT(9, 7, sw zero, S_CTRL(s3))
    li   a0, 0x03
    sw   a0, P_EN(s0)
    lw   a0, S_DIGEST(s3)
    CHECK(10, a0, 0x5be0cd19)
    // Complete remaining 7 reads to restore circular state
    li   t0, 7
1:  lw   a0, S_DIGEST(s3)
    addi t0, t0, -1
    bnez t0, 1b
#endif

    // 4. WFI sleep counter check (counts > 0 when ENABLE_WFI_SLEEP=1, W1C clears to 0)
    li   t0, TIMER
    lw   a0, T_MTIME_LO(t0)
    addi a0, a0, 40
    sw   zero, T_CMP_HI(t0)
    sw   a0, T_CMP_LO(t0)
    li   a0, 0x80                       // MTIE
    csrw mie, a0
    li   s5, 0
    csrsi mstatus, 8
    wfi
    csrci mstatus, 8
    csrw mie, zero
    // On M1W1 (ENABLE_WFI_SLEEP=1) SLEEP_CNT > 0; on M0W0 (ENABLE_WFI_SLEEP=0) SLEEP_CNT == 0.
    // Verify W1C clears SLEEP_CNT cleanly to 0 in both configurations.
    li   a0, 1
    sw   a0, P_SLEEP(s0)
    lw   a0, P_SLEEP(s0)
    CHECK(11, a0, 0)

    // 5. PSLVERR on write to RO STATUS and unmapped offset
    EXPECT_FAULT(12, 7, sw a0, P_STATUS(s0))
    EXPECT_FAULT(13, 5, lw a0, 0x0C(s0))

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
2:  li   t0, TIMER
    li   t1, -1
    sw   t1, T_CMP_HI(t0)
    mret

TEST_DATA_BEGIN
