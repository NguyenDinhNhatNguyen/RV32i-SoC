// c5_fwd.S - forwarding and hazards of the 5-stage core (R04 H2, H3).
// Also valid on the 3-stage core, so the same ELF compares both cores.
// Cases: an EX instruction that waits while an older producer leaves WB, two producers of
// the same rd, load -> store data / store address / branch / JALR / load address,
// CSR -> use, back-to-back load/store, byte/half loads, x0 never forwarded, FENCE and CSRRSI
// whose rs1 field matches a pending load rd (no hazard, R04 H2.6).
// With ENABLE_M = 1 (tb CFG register): load -> MUL, MUL chains, an operand produced right
// before a DIV that runs while its producer leaves WB, MUL -> store data.
#include "test_macros.h"

    .option arch, +m

TEST_CODE_BEGIN
    la   x1, fdat

    // ---- EX waits on a load while the other operand's producer leaves WB ------------
    li   x10, 7
    lw   x11, 0(x1)             // 0x100
    add  x12, x10, x11
    CHECK(2, x12, 0x107)

    // ---- Two producers of the same rd ------------------------------------------
    li   x10, 1                 // Older ALU, newer load: the load wins
    lw   x10, 0(x1)
    add  x12, x10, x0
    CHECK(3, x12, 0x100)
    lw   x10, 0(x1)             // Older load, newer ALU: the ALU wins
    addi x10, x0, 5
    add  x12, x10, x0
    CHECK(4, x12, 5)

    // ---- Load -> store data, load -> store address ---------------------------------
    lw   x10, 4(x1)             // 0x22222222
    sw   x10, 8(x1)
    lw   x12, 8(x1)
    CHECK(5, x12, 0x22222222)
    la   x2, fptr
    li   x4, 0x5a5a
    lw   x3, 0(x2)              // fdat + 12
    sw   x4, 0(x3)
    lw   x12, 12(x1)
    CHECK(6, x12, 0x5a5a)

    // ---- Load -> branch -----------------------------------------------------------
    li   x7, 0x100
    lw   x10, 0(x1)
    beq  x10, x7, 1f
    li   TESTNUM, 7
    j    fail
1:

    // ---- Load -> JALR -------------------------------------------------------------
    la   x2, fjmp
    lw   x10, 0(x2)             // Address of ftgt
    jalr x0, 0(x10)
    li   TESTNUM, 8
    j    fail
ftgt:

    // ---- CSR -> use (the CSR value is only known in WB) --------------------------
    li   x10, 0x1234
    csrw mscratch, x10
    csrr x11, mscratch
    addi x12, x11, 1
    CHECK(9, x12, 0x1235)

    // ---- Back-to-back load/store to the same address ------------------------------
    li   x10, 0x77
    sw   x10, 16(x1)
    lw   x11, 16(x1)
    sw   x11, 20(x1)
    lw   x12, 20(x1)
    CHECK(10, x12, 0x77)

    // ---- Load -> load address ------------------------------------------------------
    la   x2, fptr2
    lw   x3, 0(x2)              // fdat
    lw   x12, 0(x3)
    CHECK(11, x12, 0x100)

    // ---- Byte and half loads used right away -------------------------------------
    lb   x10, 24(x1)            // 0x80 sign-extended
    addi x12, x10, 0
    CHECK(12, x12, 0xffffff80)
    lhu  x10, 26(x1)            // 0xbeef zero-extended
    srli x12, x10, 8
    CHECK(13, x12, 0xbe)

    // ---- A write to x0 is never forwarded ----------------------------------------
    lw   x0, 0(x1)
    add  x12, x0, x0
    CHECK(14, x12, 0)
    addi x0, x0, 9
    add  x12, x0, x0
    CHECK(15, x12, 0)

    // ---- Fields that are not register sources must not create a hazard (R04 H2.6) ---
    lw   x5, 32(x1)             // 0x13579bdf
c5_fence_rs1:
    .word 0x0002800f            // FENCE with the rs1 field = x5, reads no register
    CHECK(16, x5, 0x13579bdf)

    li   x10, 0x40
    csrw mscratch, x10
    lw   x5, 32(x1)
c5_csri_rs1:
    csrrsi x6, mscratch, 5      // uimm = 5 is the same number as x5
    csrr x11, mscratch
    CHECK(17, x6, 0x40)
    CHECK(18, x11, 0x45)
    CHECK(19, x5, 0x13579bdf)

    // ---- RV32M part, only with ENABLE_M = 1 -------------------------------------------
    li   t0, TB_CTRL
    lw   s0, TB_CFG(t0)
    andi s0, s0, 1
    beqz s0, done

    li   x11, 3                 // Load -> MUL
    lw   x10, 0(x1)
    mul  x12, x10, x11
    CHECK(20, x12, 0x300)

    li   x10, 6                 // MUL -> MUL -> ALU
    li   x11, 7
    mul  x12, x10, x11
    mul  x13, x12, x11
    addi x14, x13, 1
    CHECK(21, x14, 295)

    li   x11, 16                // Load -> DIV
    lw   x10, 0(x1)
    divu x12, x10, x11
    addi x12, x12, 0
    CHECK(22, x12, 16)

    li   x13, 100               // Producer right before a DIV: it leaves WB while the
    li   x14, 7                 // DIV runs, the operand must stay correct (R04 H2.3)
    divu x12, x13, x14
    CHECK(23, x12, 14)

    li   x10, 9                 // MUL -> store data
    li   x11, 9
    mul  x12, x10, x11
    sw   x12, 28(x1)
    lw   x13, 28(x1)
    CHECK(24, x13, 81)

done:
    TEST_PASS
    TEST_FAIL

TEST_DATA_BEGIN
fdat:
    .word 0x00000100            // +0
    .word 0x22222222            // +4
    .word 0                     // +8
    .word 0                     // +12
    .word 0                     // +16
    .word 0                     // +20
    .byte 0x80, 0x00, 0xef, 0xbe   // +24: byte 0x80, half 0xbeef at +26
    .word 0                     // +28
    .word 0x13579bdf            // +32
fptr:
    .word fdat + 12
fptr2:
    .word fdat
fjmp:
    .word ftgt
