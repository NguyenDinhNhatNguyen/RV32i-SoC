// dual_core.S - mid-check program of tier S3 (V2-26) on tb/soc/tb_soc.v, built only with CORE1=1
// (soc_top ENABLE_CORE1 = 1). Core 0 runs this file from IMEM0. Core 1 starts at 0x0000_8000.
//   1. IMEM1 is reachable over the data bus: a word write and read back.
//   2. A byte write to IMEM1 (read-modify-write in imem_port).
//   3. Core 0 copies the code between c1_start and c1_end into IMEM1. The code only uses
//      absolute addresses and relative jumps, so it runs at any address.
//   4. Core 1 stays in reset while CORE1_CTRL.RUN = 0: the flag in DMEM does not change.
//   5. RUN = 1 releases core 1, which writes MAGIC into the upper half of DMEM.
//   6. Core 0 writes a value, core 1 answers with value + 1 (both cores keep running).
//   7. BOOT_LOCK = 1 drops a write to IMEM1, like a write to IMEM0 (runs last).
//   8. MSIP1 of the timer gives core 1 a software interrupt, its handler clears MSIP1.
//   9. mtimecmp1 gives core 1 a timer interrupt, its handler raises mtimecmp1 again.
//      Core 0 never enables its own interrupts, so it takes none.
//  11. Spinlock LOCK0 of smp_apb: both cores add 1 to a shared counter 50 times each, the
//      result must be 100.
//  12. Mailbox 0 gives core 1 an external interrupt, its handler answers PING + 1 in mailbox 1,
//      which shows up as IRQC PENDING bit 6 for core 0 (core 0 polls, it takes no interrupt).
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_LOCK      0x08
#define S_CORE1     0x20
#define IMEM1       0x00008000
#define IMEM1_LAST  0x00008FFC          // Last word of IMEM1 (4 KB)
#define FLAG        0x10002000          // Upper half of DMEM (SOC_DMEM_HALF)
#define MAGIC       0xC0DE0001
#define PING        0x5555AAAA
#define TIMER       0x20000000
#define T_MTIME_LO  0x00
#define T_MTIME_HI  0x04
#define T_MSIP      0x10
#define T_CMP1_LO   0x14
#define T_CMP1_HI   0x18
#define T_MSIP1     0x1C
#define CAUSE_MSI   0x80000003
#define CAUSE_MTI   0x80000007
#define CAUSE_MEI   0x8000000B
#define SMP         0x20009000
#define M_MBOX0     0x20
#define M_MBOX1     0x24
#define M_STATUS    0x28
#define M_IRQ_EN    0x2C
#define IRQC        0x20006000
#define IRQ_MBOX    0x40                // IRQC bit 6
#define N_ADD       50
// FLAG + n: 0 MAGIC, 4 ping, 8 pong, 12 MSI count, 16 MTI count, 20 last mcause of core 1,
// 28 shared counter, 32 go, 36 core 1 done

TEST_CODE_BEGIN
    li   s0, IMEM1
    li   s1, FLAG
    li   s2, SYSCTRL
    li   s3, IMEM1_LAST
    li   s4, TIMER
    li   s5, SMP
    li   s6, IRQC

    // 1. Word write and read back through the IMEM1 data port
    li   TESTNUM, 1
    li   x7, 0x12345678
    sw   x7, 0(s3)
    lw   x14, 0(s3)
    bne  x14, x7, fail

    // 2. Byte write, read-modify-write in imem_port
    li   TESTNUM, 2
    li   t2, 0xA5
    sb   t2, 0(s3)
    lw   x14, 0(s3)
    li   x7, 0x123456A5
    bne  x14, x7, fail

    // 3. Copy the program of core 1 into IMEM1 (IMEM0 is readable over the bus)
    li   TESTNUM, 3
    la   a0, c1_start
    la   a1, c1_end
    mv   a2, s0
1:  lw   t0, 0(a0)
    sw   t0, 0(a2)
    addi a0, a0, 4
    addi a2, a2, 4
    bltu a0, a1, 1b
    lw   x14, 0(s0)                     // First instruction arrived
    la   a0, c1_start
    lw   x7, 0(a0)
    bne  x14, x7, fail
    sw   zero, 0(s1)
    sw   zero, 4(s1)
    sw   zero, 8(s1)
    sw   zero, 12(s1)
    sw   zero, 16(s1)
    sw   zero, 20(s1)
    sw   zero, 28(s1)
    sw   zero, 32(s1)
    sw   zero, 36(s1)

    // 4. Core 1 is still in reset
    li   TESTNUM, 4
    li   a3, 200
2:  addi a3, a3, -1
    bnez a3, 2b
    lw   x14, 0(s1)
    bnez x14, fail

    // 5. Release core 1 and wait for its flag
    li   TESTNUM, 5
    li   t0, 1
    sw   t0, S_CORE1(s2)
    lw   x14, S_CORE1(s2)
    li   x7, 1
    bne  x14, x7, fail
    li   x7, MAGIC
    li   a3, 5000
3:  lw   x14, 0(s1)
    beq  x14, x7, 4f
    addi a3, a3, -1
    bnez a3, 3b
    j    fail
4:

    // 6. Ping from core 0, core 1 answers with PING + 1
    li   TESTNUM, 6
    li   t0, PING
    sw   t0, 4(s1)
    li   x7, PING + 1
    li   a3, 5000
5:  lw   x14, 8(s1)
    beq  x14, x7, 6f
    addi a3, a3, -1
    bnez a3, 5b
    j    fail
6:

    // 8. Software interrupt of core 1 through MSIP1
    li   TESTNUM, 8
    li   t0, 1
    sw   t0, T_MSIP1(s4)
    li   a3, 5000
7:  lw   x14, 12(s1)                    // Count of software interrupts of core 1
    bnez x14, 8f
    addi a3, a3, -1
    bnez a3, 7b
    j    fail
8:  li   x7, 1
    bne  x14, x7, fail
    lw   x14, 20(s1)                    // Last mcause seen by core 1
    li   x7, CAUSE_MSI
    bne  x14, x7, fail
    lw   x14, T_MSIP1(s4)
    bnez x14, fail                      // The handler of core 1 cleared MSIP1
    lw   x14, T_MSIP(s4)
    bnez x14, fail                      // MSIP of core 0 untouched

    // 9. Timer interrupt of core 1 through mtimecmp1, about 200 cycles from now
    li   TESTNUM, 9
    li   t0, -1
    sw   t0, T_CMP1_HI(s4)
    lw   t1, T_MTIME_LO(s4)
    lw   t2, T_MTIME_HI(s4)
    addi t1, t1, 200
    sw   t1, T_CMP1_LO(s4)
    sw   t2, T_CMP1_HI(s4)
    li   a3, 5000
9:  lw   x14, 16(s1)                    // Count of timer interrupts of core 1
    bnez x14, 10f
    addi a3, a3, -1
    bnez a3, 9b
    j    fail
10: li   x7, 1
    bne  x14, x7, fail
    lw   x14, 20(s1)
    li   x7, CAUSE_MTI
    bne  x14, x7, fail
    csrr x14, mip
    andi x14, x14, 0x88
    bnez x14, fail                      // Core 0 sees no MSI or MTI of its own

    // 11. Shared counter under LOCK0, both cores at the same time
    li   TESTNUM, 11
    li   t0, 1
    sw   t0, 32(s1)                     // Go for core 1
    li   a4, N_ADD
16: lw   a5, 0(s5)                      // Test-and-set LOCK0
    bnez a5, 16b
    lw   a5, 28(s1)
    addi a5, a5, 1
    sw   a5, 28(s1)
    sw   zero, 0(s5)                    // Release
    addi a4, a4, -1
    bnez a4, 16b
    li   a3, 20000
17: lw   x14, 36(s1)
    bnez x14, 18f
    addi a3, a3, -1
    bnez a3, 17b
    j    fail
18: lw   x14, 28(s1)
    li   x7, 2 * N_ADD
    bne  x14, x7, fail
    lw   x14, 0(s5)                     // Free at the end (this read takes it)
    bnez x14, fail
    sw   zero, 0(s5)

    // 12. Mailbox 0 -> external interrupt of core 1 -> answer in mailbox 1 -> IRQC bit 6
    li   TESTNUM, 12
    li   t0, 3
    sw   t0, M_IRQ_EN(s5)
    li   t0, PING
    sw   t0, M_MBOX0(s5)
    li   a3, 5000
19: lw   x14, M_STATUS(s5)
    andi x14, x14, 2                    // FULL1
    bnez x14, 20f
    addi a3, a3, -1
    bnez a3, 19b
    j    fail
20: lw   x14, 0(s6)                     // IRQC PENDING
    andi x14, x14, IRQ_MBOX
    li   x7, IRQ_MBOX
    bne  x14, x7, fail
    lw   x14, M_MBOX1(s5)
    li   x7, PING + 1
    bne  x14, x7, fail
    lw   x14, M_STATUS(s5)
    bnez x14, fail                      // Core 1 read mailbox 0, core 0 read mailbox 1
    lw   x14, 0(s6)
    andi x14, x14, IRQ_MBOX
    bnez x14, fail
    lw   x14, 20(s1)
    li   x7, CAUSE_MEI
    bne  x14, x7, fail
    sw   zero, M_IRQ_EN(s5)

    // 7. BOOT_LOCK also covers IMEM1: the write is dropped without a bus error
    li   TESTNUM, 7
    li   t0, 1
    sw   t0, S_LOCK(s2)
    li   t0, 0xDEADBEEF
    sw   t0, 0(s3)
    lw   x14, 0(s3)
    li   x7, 0x123456A5
    bne  x14, x7, fail

    TEST_PASS
    TEST_FAIL

// Program of core 1, copied to IMEM1 by core 0. Absolute addresses and relative jumps only.
    .align 2
c1_start:
    la   a0, c1_trap                    // auipc based, so it follows the copy
    csrw mtvec, a0
    li   a0, 0x888
    csrw mie, a0                        // MSIE, MTIE, MEIE
    csrsi mstatus, 8                    // MIE
    li   t0, FLAG
    li   t1, MAGIC
    sw   t1, 0(t0)
21: lw   t2, 4(t0)
    beqz t2, 21b
    addi t2, t2, 1
    sw   t2, 8(t0)
22: lw   t3, 32(t0)                     // Wait for go
    beqz t3, 22b
    li   t4, N_ADD
    li   t5, SMP
23: lw   t6, 0(t5)                      // Test-and-set LOCK0
    bnez t6, 23b
    lw   t6, 28(t0)
    addi t6, t6, 1
    sw   t6, 28(t0)
    sw   zero, 0(t5)                    // Release
    addi t4, t4, -1
    bnez t4, 23b
    li   t6, 1
    sw   t6, 36(t0)
24: j    24b

// Handler of core 1: keeps mcause in FLAG + 20. Software: counts in FLAG + 12 and clears MSIP1.
// Timer: counts in FLAG + 16 and raises mtimecmp1. External (mailbox 0): reads it and answers
// the word + 1 in mailbox 1. Uses a0..a3 only, the main loop uses t0..t6.
    .align 2
c1_trap:
    csrr a0, mcause
    li   a1, FLAG
    sw   a0, 20(a1)
    li   a2, TIMER
    li   a3, CAUSE_MSI
    bne  a0, a3, 25f
    sw   zero, T_MSIP1(a2)
    lw   a3, 12(a1)
    addi a3, a3, 1
    sw   a3, 12(a1)
    mret
25: li   a3, CAUSE_MEI
    bne  a0, a3, 26f
    li   a2, SMP
    lw   a3, M_MBOX0(a2)                // Clears FULL0, so the interrupt drops
    addi a3, a3, 1
    sw   a3, M_MBOX1(a2)
    mret
26: li   a3, -1
    sw   a3, T_CMP1_HI(a2)
    sw   a3, T_CMP1_LO(a2)
    lw   a3, 16(a1)
    addi a3, a3, 1
    sw   a3, 16(a1)
    mret
c1_end:

TEST_DATA_BEGIN
