// c5_hpm.S - performance counters (R04 H11, ENABLE_HPM of rv32_csr / rv32_hpm5).
// Runs on both cores. A read of mcountinhibit decides the path:
//   - Illegal (ENABLE_HPM = 0, the default, and the 3-stage core): every HPM CSR is illegal to
//     read and to write.
//   - Legal (rv32_core5 with ENABLE_HPM = 1): mhpmevent3-6 read 3..6 and ignore writes,
//     hpmcounter writes and HPM addresses past 6 are illegal, HPM4 counts exactly one per
//     unpredicted JALR, mcountinhibit stops HPM4 and also mcycle / minstret (CY, IR), the low
//     half carries into the high half, HPM5 counts a DIV (M1) and a load-use stall, HPM3 counts
//     back-to-back loads, HPM6 counts WFI sleep (W1) and stays 0 without sleep (W0).
// Handler (uses only t3, s11): mcause -> s11, returns to mepc + 4.
#include "test_macros.h"

    .option arch, +m

#define ILL_R(n, csr)  li s11, -1; csrr a0, csr; CHECK(n, s11, 2)
#define ILL_W(n, csr)  li s11, -1; csrw csr, zero; CHECK(n, s11, 2)
#define OK_R(n, csr)   li s11, -1; csrr a0, csr; CHECK(n, s11, -1)

// 8 JALR that are never predicted (rs1 is not a link register, so not a return)
#define JALR8                     \
    la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:  la   t1, 1f;                  \
    jalr x0, 0(t1);               \
1:

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s11, -1
    csrr a0, 0x320              // mcountinhibit
    li   t2, -1
    bne  s11, t2, hpm_off

    // ==== ENABLE_HPM = 1 ======================================================================
    // ---- mhpmevent3-6 read only, illegal addresses --------------------------------------------
    csrr a0, 0x323
    CHECK(2, a0, 3)
    csrr a0, 0x326
    CHECK(3, a0, 6)
    li   s11, -1
    li   a1, 9
    csrw 0x324, a1
    csrr a0, 0x324
    CHECK(4, a0, 4)
    CHECK(5, s11, -1)
    ILL_W(6, 0xC03)
    ILL_W(7, 0xC84)
    ILL_R(8, 0x327)
    ILL_R(9, 0xB07)
    OK_R(10, 0xC05)
    OK_R(11, 0xB86)
    OK_R(28, 0xC85)

    // ---- HPM4: one per unpredicted JALR ----------------------------------------------------
    csrw 0xB04, zero
    csrw 0xB84, zero
    JALR8
    csrr a0, 0xB04
    CHECK(12, a0, 8)
    // Inhibit stops HPM4
    csrsi 0x320, 0x10
    csrr a0, 0x320
    CHECK(13, a0, 0x10)
    JALR8
    csrr a0, 0xB04
    CHECK(14, a0, 8)
    csrsi 0x320, 0x8            // Set bit 3 then clear bit 4: bit 3 stays, HPM4 counts again
    csrci 0x320, 0x10
    csrr a0, 0x320
    CHECK(29, a0, 0x8)
    JALR8
    csrr a0, 0xB04
    CHECK(40, a0, 16)
    csrci 0x320, 0x8
    // Low half carries into the high half
    li   a1, -2
    csrw 0xB04, a1
    JALR8
    csrr a0, 0xB04
    CHECK(15, a0, 6)
    csrr a0, 0xB84
    CHECK(16, a0, 1)
    // Write of the high half, low half unchanged by it
    li   a1, 0x55
    csrw 0xB84, a1
    csrr a0, 0xB84
    CHECK(17, a0, 0x55)

    // ---- CY and IR inhibit mcycle and minstret ------------------------------------------------
    li   a1, 0x5
    csrw 0x320, a1
    csrr s2, mcycle
    csrr s3, minstret
    nop
    nop
    csrr s4, mcycle
    csrr s5, minstret
    csrw 0x320, zero
    li   TESTNUM, 18
    bne  s2, s4, fail
    li   TESTNUM, 19
    bne  s3, s5, fail
    csrr a0, 0x320
    CHECK(20, a0, 0)
    // Bit 1 reads 0, bits above 6 read 0
    li   a1, -1
    csrw 0x320, a1
    csrr a0, 0x320
    csrw 0x320, zero
    CHECK(21, a0, 0x7D)

    // ---- HPM3: back-to-back loads stall on memory -------------------------------------------
    la   s6, hdat
    // 16 pairs, so fetch stalls cannot space every pair apart
    csrw 0xB03, zero
    li   a4, 16
6:  lw   a0, 0(s6)
    lw   a1, 4(s6)
    addi a4, a4, -1
    bnez a4, 6b
    csrr a0, 0xB03
    li   TESTNUM, 22
    beqz a0, fail

    // ---- HPM5 (or HPM3 when memory stalls): load-use, and a DIV with ENABLE_M = 1 ------------
    csrw 0xB05, zero
    csrw 0xB03, zero
    lw   a0, 0(s6)
    add  a1, a0, a0
    csrr a2, 0xB05
    csrr a3, 0xB03
    add  a2, a2, a3
    li   TESTNUM, 23
    beqz a2, fail
    li   t3, TB_CTRL
    lw   s7, TB_CFG(t3)         // bit 0 ENABLE_M, bit 1 ENABLE_WFI_SLEEP
    andi a0, s7, 1
    beqz a0, 2f
    csrw 0xB05, zero
    li   a0, 1000
    li   a1, 7
    div  a2, a0, a1
    csrr a3, 0xB05
    CHECK(24, a2, 142)
    li   t2, 10
    li   TESTNUM, 25
    bltu a3, t2, fail
2:

    // ---- HPM6: WFI sleep, equal to the sleep cycles counted by tb_core --------------------------
    li   t4, TB_CTRL
    lw   s8, TB_SLEEP(t4)
    csrw 0xB06, zero
    li   t3, 8
    csrw mie, t3                // MSIE, mstatus.MIE stays 0: wake up without a trap
    li   t3, (40 << 16) | TB_IRQ_MSI
    li   t4, TB_CTRL
    sw   t3, TB_IRQ(t4)
    wfi
3:  lw   t3, TB_IRQ(t4)
    beqz t3, 3b
    sw   zero, TB_IRQ(t4)
    lw   t3, TB_IRQ(t4)
    lw   t3, TB_IRQ(t4)
    csrr a0, 0xB06
    lw   s9, TB_SLEEP(t4)
    sub  s9, s9, s8
    li   TESTNUM, 41
    bne  a0, s9, fail
    andi a1, s7, 2
    beqz a1, 4f
    li   t2, 10
    li   TESTNUM, 26
    bltu a0, t2, fail           // W1: slept at least 10 cycles
    j    5f
4:  CHECK(27, a0, 0)            // W0: WFI is a nop
5:
    TEST_PASS

    // ==== ENABLE_HPM = 0: every HPM CSR is illegal ============================================
hpm_off:
    CHECK(30, s11, 2)
    ILL_W(31, 0x320)
    ILL_R(32, 0x323)
    ILL_W(33, 0x326)
    ILL_R(34, 0xB03)
    ILL_W(35, 0xB04)
    ILL_R(36, 0xB85)
    ILL_W(37, 0xB86)
    ILL_R(38, 0xC03)
    ILL_R(39, 0xC86)
    TEST_PASS
    TEST_FAIL

handler:
    csrr s11, mcause
    csrr t3, mepc
    addi t3, t3, 4
    csrw mepc, t3
    mret

TEST_DATA_BEGIN
hdat:
    .word 1, 2, 3, 4
