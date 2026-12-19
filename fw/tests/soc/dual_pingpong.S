// dual_pingpong.S - N_RND words go from core 0 to core 1 and back through the two mailboxes, in
// order, on tb/soc/tb_soc.v, built only with CORE1=1. The code of core 1 is in the section .core1
// (link_dual.ld), preloaded into IMEM1 by tb_soc (+imem1).
// Word i is the next value of a 32-bit LFSR (seed SEED). Core 1 has its own copy of the LFSR,
// checks the word and the order, and answers with the inverted word. Both sides poll
// MBOX_STATUS, a full mailbox is never overwritten.
//   1. Core 1 takes the word in time.   2. The answer comes in time.
//   3. The answer is the inverted word.  4. Core 1 saw no wrong word and counted N_RND.
//   5. Both mailboxes are empty at the end.
#include "test_macros.h"

    .option norelax

#define SYSCTRL     0x20007000
#define R_CORE1     0x20
#define SMP         0x20009000
#define M_MBOX0     0x20
#define M_MBOX1     0x24
#define M_STATUS    0x28
#define FLAG        0x10002000          // Upper half of DMEM
#define N_RND       100
#define SEED        0x36CE0434
#define POLY        0xA3000000
// FLAG + n: 0 words taken by core 1, 4 wrong words

// r = next LFSR value, uses t
#define NEXT(r, t)               \
    andi t, r, 1;                \
    neg  t, t;                   \
    srli r, r, 1;                \
    and  t, t, s11;              \
    xor  r, r, t

TEST_CODE_BEGIN
    li   s0, FLAG
    li   s1, SYSCTRL
    li   s2, SMP
    li   s11, POLY
    li   s4, SEED
    li   s3, 0
    sw   zero, 0(s0)
    sw   zero, 4(s0)
    li   t0, 1
    sw   t0, R_CORE1(s1)
round:
    NEXT(s4, t0)
    li   TESTNUM, 1
    li   a4, 2000
1:  lw   t0, M_STATUS(s2)
    andi t0, t0, 1
    beqz t0, 2f
    addi a4, a4, -1
    bnez a4, 1b
    j    fail
2:  sw   s4, M_MBOX0(s2)
    li   TESTNUM, 2
    li   a4, 2000
3:  lw   t0, M_STATUS(s2)
    andi t0, t0, 2
    bnez t0, 4f
    addi a4, a4, -1
    bnez a4, 3b
    j    fail
4:  lw   x14, M_MBOX1(s2)
    not  x7, s4
    li   TESTNUM, 3
    bne  x14, x7, fail
    addi s3, s3, 1
    li   t0, N_RND
    blt  s3, t0, round
    lw   a0, 0(s0)
    CHECK(4, a0, N_RND)
    lw   a0, 4(s0)
    CHECK(4, a0, 0)
    lw   a0, M_STATUS(s2)
    CHECK(5, a0, 0)
    TEST_PASS
    TEST_FAIL

// Program of core 1 in IMEM1, preloaded by tb_soc (+imem1)
    .section .core1, "ax"
    .align 2
c1_start:
    li   s0, FLAG
    li   s2, SMP
    li   s11, POLY
    li   s4, SEED
1:  lw   t0, M_STATUS(s2)
    andi t0, t0, 1
    beqz t0, 1b
    lw   s5, M_MBOX0(s2)
    NEXT(s4, t0)
    beq  s5, s4, 2f
    lw   t0, 4(s0)
    addi t0, t0, 1
    sw   t0, 4(s0)
2:  lw   t0, 0(s0)
    addi t0, t0, 1
    sw   t0, 0(s0)                      // Before the answer, so core 0 reads the final count
    not  s5, s5
3:  lw   t0, M_STATUS(s2)
    andi t0, t0, 2
    bnez t0, 3b
    sw   s5, M_MBOX1(s2)
    j    1b

TEST_DATA_BEGIN
