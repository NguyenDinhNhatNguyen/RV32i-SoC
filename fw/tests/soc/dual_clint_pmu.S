// dual_clint_pmu.S - Bidirectional 2-hart CLINT software interrupt (MSIP0/MSIP1 in timer_apb)
// wakeup from WFI + PMU SLEEP_CNT verification (CORE1=1).
#include "test_macros.h"

#define TIMER       0x20000000
#define T_MSIP0     0x10
#define T_MSIP1     0x1C
#define SYSCTRL     0x20007000
#define S_CORE1     0x20
#define PMU         0x2000C000
#define P_SLEEP     0x08
#define SHARED_FLAG 0x10002100
#define CAUSE_MSI   0x80000003

TEST_CODE_BEGIN
    la   t0, c0_handler
    csrw mtvec, t0
    li   s0, TIMER
    li   s3, SYSCTRL
    li   s4, SHARED_FLAG
    sw   zero, 0(s4)

#ifdef SOC_HAS_PMU
    li   t0, PMU
    li   a0, 1
    sw   a0, P_SLEEP(t0)                // Clear SLEEP_CNT
#endif

    // Enable MSIE (bit 3) on Hart 0, release Hart 1
    li   a0, 0x08
    csrw mie, a0
    li   s5, 0
    li   a0, 1
    sw   a0, S_CORE1(s3)

    // Wait until Hart 1 enters WFI (ready marker = 1), then trigger MSIP1 to wake Hart 1
1:  lw   a0, 0(s4)
    beqz a0, 1b
    li   a0, 1
    sw   a0, T_MSIP1(s0)

    // Hart 0 sleeps in WFI until Hart 1 wakes and sends MSIP0 back!
    csrsi mstatus, 8
2:  wfi
    beqz s5, 2b
    csrci mstatus, 8
    csrw mie, zero

    CHECK(1, s5, 1)
    CHECK(2, s2, CAUSE_MSI)
    lw   a0, 0(s4)
    CHECK(3, a0, 0xCAFE02)

#ifdef SOC_HAS_PMU
    li   t0, PMU
    li   a0, 1
    sw   a0, P_SLEEP(t0)
    lw   a0, P_SLEEP(t0)
    CHECK(4, a0, 0)
#endif

    sw   zero, S_CORE1(s3)
    TEST_PASS
    TEST_FAIL

    .align 2
c0_handler:
    csrr s2, mcause
    addi s5, s5, 1
    sw   zero, T_MSIP0(s0)              // Clear Hart 0 MSIP0
    mret

    .section .core1, "ax"
    .align 2
    .globl c1_entry
c1_entry:
    la   t0, c1_handler
    csrw mtvec, t0
    li   s0, TIMER
    li   s4, SHARED_FLAG
    li   s5, 0
    li   t0, 0x08                       // MSIE
    csrw mie, t0
    csrsi mstatus, 8
    li   t0, 1
    sw   t0, 0(s4)                      // Signal Hart 0 that Hart 1 is armed
1:  wfi
    beqz s5, 1b
    csrci mstatus, 8
    li   t0, 0xCAFE02
    sw   t0, 0(s4)
    li   t0, 1
    sw   t0, T_MSIP0(s0)                // Wake Hart 0 via MSIP0!
2:  wfi
    j    2b

    .align 2
c1_handler:
    sw   zero, T_MSIP1(s0)              // Clear Hart 1 MSIP1
    addi s5, s5, 1
    mret

TEST_DATA_BEGIN
