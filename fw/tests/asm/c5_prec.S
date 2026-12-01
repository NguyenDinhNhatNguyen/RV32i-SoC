// c5_prec.S - precise exceptions, interrupts and operand timing of the 5-stage core (R04 H1 to H4).
// Also valid on the 3-stage core.
// Cases:
//   - R04 H2.8: an address that depends on a load is checked with the new value only. Old value
//     aligned and loaded value misaligned traps (store, load, JALR) with mtval = loaded value.
//     Old value misaligned and loaded value aligned does not trap and the access happens.
//   - WB -> ID bypass: ALU and load producers 0 to 4 instructions before the consumer, rs1 and rs2.
//   - A fetch granted while ID waits on a load-use stall, then a taken branch / jump redirects:
//     no wrong-path instruction commits (three rounds, trained BTB in rounds 2 and 3).
//   - minstret counts committed instructions only: a misaligned load and a load with a bus
//     error that trap are not counted.
//   - R04 H4: an interrupt swept over 32 addi: mepc is the first addi that did not commit.
//
// Handler (uses only t3, t4, s7 to s11): exception: mcause -> s11, mtval -> s9, returns to
// mepc + 4. Interrupt: mepc -> s7, s1 -> s8, counts in s10, clears the level, returns to mepc.
#include "test_macros.h"

#define HANDLER_EXC_LEN 7       // Instructions the handler commits for an exception, with mret

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    la   x1, pdat
    li   s10, 0

    // ---- H2.8, old value aligned, loaded value misaligned: store, load and JALR trap --------
    li   x4, 0x77
    lw   x12, 0(x1)             // Aligned pointer, committed
    nop
    nop
    nop
    li   s11, -1
    lw   x12, 4(x1)             // Misaligned pointer
    sw   x4, 0(x12)
    CHECK(2, s11, 6)
    lw   x13, 4(x1)
    li   TESTNUM, 3
    bne  s9, x13, fail
    lw   x12, 0(x1)
    nop
    nop
    nop
    li   s11, -1
    lw   x12, 4(x1)
    lw   x5, 0(x12)
    CHECK(4, s11, 4)
    lw   x12, 8(x1)             // Aligned target
    nop
    nop
    nop
    li   s11, -1
    lw   x12, 12(x1)            // Target + 2
    jalr x0, 0(x12)
    CHECK(5, s11, 0)
    lw   x13, 12(x1)
    li   TESTNUM, 6
    bne  s9, x13, fail

    // ---- H2.8, old value misaligned, loaded value aligned: no trap ---------------------------
    lw   x12, 4(x1)             // Misaligned pointer, committed
    nop
    nop
    nop
    li   s11, -1
    lw   x12, 0(x1)             // Aligned pointer
    sw   x4, 0(x12)
    CHECK(7, s11, -1)
    lw   x13, 0(x1)
    lw   x13, 0(x13)
    CHECK(8, x13, 0x77)
    lw   x12, 4(x1)
    nop
    nop
    nop
    lw   x12, 0(x1)
    lw   x5, 0(x12)
    CHECK(9, s11, -1)
    CHECK(10, x5, 0x77)
    lw   x12, 12(x1)            // Misaligned target, committed
    nop
    nop
    nop
    lw   x12, 8(x1)             // Aligned target
    jalr x0, 0(x12)
    j    fail
jtgt:
    CHECK(11, s11, -1)
    // ALU producer in MEM makes the address misaligned
    li   s11, -1
    lw   x12, 0(x1)
    nop
    nop
    addi x12, x12, 2
    sw   x4, 0(x12)
    CHECK(12, s11, 6)

    // ---- WB -> ID bypass, producer 0 to 4 instructions before the consumer -------------------
#define BYP_ALU(n, k)            \
    li   x10, 0x100 + k;         \
    .rept k; nop; .endr;         \
    add  x11, x10, x0;           \
    add  x14, x0, x10;           \
    li   TESTNUM, n;             \
    li   x7, 0x100 + k;          \
    bne  x11, x7, fail;          \
    bne  x14, x7, fail
#define BYP_LD(n, k)             \
    lw   x10, 16(x1);            \
    .rept k; nop; .endr;         \
    add  x11, x10, x0;           \
    add  x14, x0, x10;           \
    li   TESTNUM, n;             \
    li   x7, 0x5A5;              \
    bne  x11, x7, fail;          \
    bne  x14, x7, fail;          \
    li   x10, 0
    BYP_ALU(13, 0)
    BYP_ALU(14, 1)
    BYP_ALU(15, 2)
    BYP_ALU(16, 3)
    BYP_ALU(17, 4)
    BYP_LD(18, 0)
    BYP_LD(19, 1)
    BYP_LD(20, 2)
    BYP_LD(21, 3)
    BYP_LD(22, 4)

    // ---- Fetch granted during a load-use stall, then a redirect ------------------------------
    li   s4, 3
1:  li   s1, 0
    lw   x13, 20(x1)            // 1
    add  x14, x13, x13          // Waits in EX
    beq  x0, x0, 2f
    addi s1, s1, 1              // Wrong path
    addi s1, s1, 2
2:  lw   x13, 20(x1)
    add  x14, x14, x13          // Waits in EX
    nop
    jal  x0, 3f
    addi s1, s1, 4              // Wrong path
    addi s1, s1, 8
3:  lw   x13, 20(x1)
    add  x14, x14, x13
    bne  x13, x0, 4f            // Taken, depends on the load
    addi s1, s1, 16             // Wrong path
4:  CHECK(23, s1, 0)
    CHECK(24, x14, 4)
    addi s4, s4, -1
    bnez s4, 1b

    // ---- minstret counts committed instructions only -----------------------------------------
    csrr s4, minstret
    .rept 10
    nop
    .endr
    csrr s5, minstret
    sub  s6, s5, s4             // Plain: 10 nops
    li   s11, -1
    csrr s4, minstret
    .rept 5
    nop
    .endr
    lw   x5, 1(x1)              // Misaligned, traps, not counted
    .rept 4
    nop
    .endr
    csrr s5, minstret
    sub  s5, s5, s4
    sub  s5, s5, s6
    CHECK(25, s11, 4)
    CHECK(26, s5, HANDLER_EXC_LEN - 1)
    li   s11, -1
    li   x15, 0x40000000        // Unmapped: bus error
    csrr s4, minstret
    .rept 5
    nop
    .endr
    lw   x5, 0(x15)
    .rept 4
    nop
    .endr
    csrr s5, minstret
    sub  s5, s5, s4
    sub  s5, s5, s6
    CHECK(27, s11, 5)
    CHECK(28, s5, HANDLER_EXC_LEN - 1)

    // ---- Interrupt swept over 32 addi: mepc = first addi not committed -----------------------
    li   t3, 8
    csrw mie, t3
    li   s5, 0
5:  li   s1, 0
    mv   s6, s10
    li   s7, 0
    slli t3, s5, 16
    ori  t3, t3, TB_IRQ_MSI
    li   t4, TB_CTRL
    sw   t3, TB_IRQ(t4)
    csrsi mstatus, 8
irq_seq:
    .rept 32
    addi s1, s1, 1
    .endr
irq_end:
    li   s4, 300
6:  bne  s10, s6, 7f
    addi s4, s4, -1
    bnez s4, 6b
    li   TESTNUM, 29
    j    fail
7:  csrci mstatus, 8
    CHECK(30, s1, 32)
    la   t3, irq_seq
    la   t4, irq_end
    bltu s7, t3, 8f             // Taken outside the sequence: nothing to check
    bgeu s7, t4, 8f
    sub  t3, s7, t3
    srli t3, t3, 2
    li   TESTNUM, 31
    bne  t3, s8, fail           // s1 at entry = number of addi before mepc
8:  addi s5, s5, 1
    li   t3, 40
    blt  s5, t3, 5b

    TEST_PASS
    TEST_FAIL

handler:                        // HANDLER_EXC_LEN instructions on the exception path
    csrr s11, mcause
    bltz s11, 1f
    csrr s9, mtval
    csrr t3, mepc
    addi t3, t3, 4
    csrw mepc, t3
    mret
1:  csrr s7, mepc
    mv   s8, s1
    addi s10, s10, 1
    li   t3, TB_CTRL
    sw   zero, TB_IRQ(t3)
    lw   t4, TB_IRQ(t3)
    lw   t4, TB_IRQ(t3)
    mret

TEST_DATA_BEGIN
pdat:
    .word buf                   // 0: aligned pointer
    .word buf + 1               // 4: misaligned pointer
    .word jtgt                  // 8: aligned jump target
    .word jtgt + 2              // 12: misaligned jump target
    .word 0x5A5                 // 16
    .word 1                     // 20
buf:
    .word 0
