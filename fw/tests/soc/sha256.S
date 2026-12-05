// sha256.S - SoC test for sha256_apb (0x2000_B000): NIST "", "abc" (with IRQC WFI wakeup),
// 2-block 56-byte vector, and PSLVERR access-fault checks (or disabled-slot fault when off).
#include "test_macros.h"

#define SHA         0x2000B000
#define S_CTRL      0x00
#define S_STATUS    0x04
#define S_DIN       0x10
#define S_DIN_LE    0x14
#define S_STATE     0x18
#define S_DIGEST    0x20

#define IRQC        0x20006000
#define I_PENDING   0x00
#define I_ENABLE    0x04
#ifdef SOC_NO_IPC_FIFO
#define IRQ_SHA     (1 << 7)
#else
#define IRQ_SHA     (1 << 8)
#endif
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
    li   s0, SHA
    li   s8, IRQC

#ifdef SOC_NO_SHA256
    EXPECT_FAULT(1, 5, lw a0, S_STATUS(s0))
    EXPECT_FAULT(2, 7, sw zero, S_CTRL(s0))
    TEST_PASS
    TEST_FAIL
#else
    // 1. NIST empty string "" (polling mode)
    jal  load_iv
    lui  a0, 0x80000
    sw   a0, S_DIN(s0)
    li   t0, 15
1:  sw   zero, S_DIN(s0)
    addi t0, t0, -1
    bnez t0, 1b
    li   a0, 2                          // START
    sw   a0, S_CTRL(s0)
2:  lw   a0, S_STATUS(s0)
    andi a0, a0, 2
    beqz a0, 2b
    li   a0, 2
    sw   a0, S_STATUS(s0)               // W1C DONE
    jal  accum_state

    lw   a0, S_DIGEST(s0)
    CHECK(1, a0, 0x7852b855)
    lw   a0, S_DIGEST(s0)
    CHECK(2, a0, 0xa495991b)
    lw   a0, S_DIGEST(s0)
    CHECK(3, a0, 0x649b934c)
    lw   a0, S_DIGEST(s0)
    CHECK(4, a0, 0x27ae41e4)
    lw   a0, S_DIGEST(s0)
    CHECK(5, a0, 0x996fb924)
    lw   a0, S_DIGEST(s0)
    CHECK(6, a0, 0x9afbf4c8)
    lw   a0, S_DIGEST(s0)
    CHECK(7, a0, 0x98fc1c14)
    lw   a0, S_DIGEST(s0)
    CHECK(8, a0, 0xe3b0c442)

    // 2. NIST "abc" with IRQ_EN=1 waking WFI through IRQC
    jal  load_iv
    li   a0, 0x80636261
    sw   a0, S_DIN_LE(s0)
    li   t0, 14
3:  sw   zero, S_DIN(s0)
    addi t0, t0, -1
    bnez t0, 3b
    li   a0, 0x18
    sw   a0, S_DIN(s0)

    li   a0, IRQ_SHA
    sw   a0, I_ENABLE(s8)
    li   a0, 0x800
    csrw mie, a0                        // MEIE
    li   s5, 0
    li   TESTNUM, 9
    li   a0, 6                          // IRQ_EN | START
    sw   a0, S_CTRL(s0)
    csrsi mstatus, 8
4:  wfi
    beqz s5, 4b
    csrci mstatus, 8
    sw   zero, I_ENABLE(s8)
    sw   zero, S_CTRL(s0)
    CHECK(10, s5, 1)
    CHECK(11, s2, CAUSE_MEI)
    CHECK(12, s4, IRQ_SHA)
    jal  accum_state

    lw   a0, S_DIGEST(s0)
    CHECK(13, a0, 0xf20015ad)
    lw   a0, S_DIGEST(s0)
    CHECK(14, a0, 0xb410ff61)
    lw   a0, S_DIGEST(s0)
    CHECK(15, a0, 0x96177a9c)
    lw   a0, S_DIGEST(s0)
    CHECK(16, a0, 0xb00361a3)
    lw   a0, S_DIGEST(s0)
    CHECK(17, a0, 0x5dae2223)
    lw   a0, S_DIGEST(s0)
    CHECK(18, a0, 0x414140de)
    lw   a0, S_DIGEST(s0)
    CHECK(19, a0, 0x8f01cfea)
    lw   a0, S_DIGEST(s0)
    CHECK(20, a0, 0xba7816bf)

    // 3. NIST 2-block 56-byte "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
    jal  load_iv
    la   t1, blk1_words
    addi t2, t1, 64
5:  lw   a0, 0(t1)
    sw   a0, S_DIN(s0)
    addi t1, t1, 4
    bne  t1, t2, 5b
    li   a0, 2
    sw   a0, S_CTRL(s0)
6:  lw   a0, S_STATUS(s0)
    andi a0, a0, 2
    beqz a0, 6b
    jal  accum_state

    li   t0, 15
7:  sw   zero, S_DIN(s0)
    addi t0, t0, -1
    bnez t0, 7b
    li   a0, 0x1c0                      // 56 * 8 = 448 bits
    sw   a0, S_DIN(s0)
    li   a0, 2
    sw   a0, S_CTRL(s0)
8:  lw   a0, S_STATUS(s0)
    andi a0, a0, 2
    beqz a0, 8b
    jal  accum_state

    lw   a0, S_DIGEST(s0)
    CHECK(21, a0, 0x19db06c1)
    lw   a0, S_DIGEST(s0)
    CHECK(22, a0, 0xf6ecedd4)
    lw   a0, S_DIGEST(s0)
    CHECK(23, a0, 0x64ff2167)
    lw   a0, S_DIGEST(s0)
    CHECK(24, a0, 0xa33ce459)
    lw   a0, S_DIGEST(s0)
    CHECK(25, a0, 0x0c3e6039)
    lw   a0, S_DIGEST(s0)
    CHECK(26, a0, 0xe5c02693)
    lw   a0, S_DIGEST(s0)
    CHECK(27, a0, 0xd20638b8)
    lw   a0, S_DIGEST(s0)
    CHECK(28, a0, 0x248d6a61)

    // 4. PSLVERR -> access faults on RO DIGEST write and unmapped offset read
    EXPECT_FAULT(29, 7, sw a0, S_DIGEST(s0))
    EXPECT_FAULT(30, 5, lw a0, 0x24(s0))

    TEST_PASS
    TEST_FAIL

load_iv:
    li   t0, 1
    sw   t0, S_CTRL(s0)                 // INIT [a..h] = FIPS IV
    la   t2, cur_h
    addi t3, t2, 32
1:  lw   t0, S_DIGEST(s0)
    sw   t0, 0(t2)
    addi t2, t2, 4
    bne  t2, t3, 1b
    ret

accum_state:
    la   t1, cur_h
    addi t2, t1, 32
1:  lw   t0, S_DIGEST(s0)
    lw   t3, 0(t1)
    add  t3, t3, t0
    sw   t3, 0(t1)
    addi t1, t1, 4
    bne  t1, t2, 1b
    la   t1, cur_h
2:  lw   t3, 0(t1)
    sw   t3, S_STATE(s0)
    addi t1, t1, 4
    bne  t1, t2, 2b
    ret
#endif

    .align 2
handler:
    csrr s2, mcause
    addi s5, s5, 1
    bltz s2, 2f
    csrw mepc, s6
    mret
2:  lw   s4, I_PENDING(s8)
    andi s4, s4, IRQ_SHA
    li   t0, 2
    sw   t0, S_STATUS(s0)               // Clear DONE (W1C)
    lw   t0, S_STATUS(s0)               // Barrier read so registered irq drops
    mret

TEST_DATA_BEGIN
sha_iv:
    .word 0x5be0cd19, 0x1f83d9ab, 0x9b05688c, 0x510e527f
    .word 0xa54ff53a, 0x3c6ef372, 0xbb67ae85, 0x6a09e667
blk1_words:
    .word 0x61626364, 0x62636465, 0x63646566, 0x64656667
    .word 0x65666768, 0x66676869, 0x6768696a, 0x68696a6b
    .word 0x696a6b6c, 0x6a6b6c6d, 0x6b6c6d6e, 0x6c6d6e6f
    .word 0x6d6e6f70, 0x6e6f7071, 0x80000000, 0x00000000
cur_h:
    .space 32
