// csr_edge.S - edge cases of the 64-bit counters and of mcause on tb/soc/tb_soc.v.
//   1-4. Write mcycleh = 5, then mcycle = 0xFFFF_FF00, and let the low half wrap. mcycleh must
//        read 6 (high half written first, so no carry is lost between the two writes).
//   5-6. Same with minstreth = 9 and minstret = 0xFFFF_FFF0, then 40 instructions.
//   7-10. mcause keeps bit 31 and bits 4:0 as written, also an unsupported code such as 31, and
//        bits 30:5 read 0 (WLRL, docs/report/core.md section X.10). No trap.
//   11. A real trap still writes a legal code: ECALL gives mcause = 11.
// Handler: an expected trap (s6 != 0) puts mcause into s2 and returns to s6. Any other trap
// ends the test with FAIL.
#include "test_macros.h"

    .option norelax

TEST_CODE_BEGIN
    la   t0, handler
    csrw mtvec, t0
    li   s6, 0

    // ---- mcycleh: carry from the low half ----
    li   t0, 5
    csrw mcycleh, t0
    li   t0, 0xFFFFFF00
    csrw mcycle, t0
    li   TESTNUM, 1
    li   a4, 1000
1:  csrr a0, mcycle
    bgez a0, 2f                         // Wrapped: small positive value
    addi a4, a4, -1
    bnez a4, 1b
    j    fail
2:  csrr a1, mcycleh
    csrr a2, mcycle
    csrr a3, mcycleh
    CHECK(2, a1, 6)
    CHECK(3, a3, 6)
    li   TESTNUM, 4
    li   x7, 0x1000
    bgeu a2, x7, fail

    // ---- minstreth: carry from the low half ----
    li   t0, 9
    csrw minstreth, t0
    li   t0, 0xFFFFFFF0
    csrw minstret, t0
    .rept 40
    nop
    .endr
    csrr a1, minstreth
    csrr a2, minstret
    CHECK(5, a1, 10)
    li   TESTNUM, 6
    li   x7, 0x100
    bgeu a2, x7, fail

    // ---- mcause: WLRL keeps the written bits ----
    li   t0, 31
    csrw mcause, t0
    csrr a0, mcause
    CHECK(7, a0, 31)
    li   t0, 0x8000001F
    csrw mcause, t0
    csrr a0, mcause
    CHECK(8, a0, 0x8000001F)
    li   t0, -1
    csrw mcause, t0
    csrr a0, mcause
    CHECK(9, a0, 0x8000001F)            // Bits 30:5 read 0
    li   t0, 0x7FFFFFE0
    csrw mcause, t0
    csrr a0, mcause
    CHECK(10, a0, 0)

    // ---- A trap after that still writes a legal code ----
    li   TESTNUM, 11
    li   s2, 0
    la   s6, 3f
    ecall
    j    fail
3:  li   s6, 0
    CHECK(11, s2, 11)

    TEST_PASS
    TEST_FAIL

handler:
    beqz s6, fail
    csrr s2, mcause
    csrw mepc, s6
    mret

TEST_DATA_BEGIN
