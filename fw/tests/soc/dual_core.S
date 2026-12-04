// dual_core.S - mid-check program of tier S3 (V2-26) on tb/soc/tb_soc.v, built only with CORE1=1
// (soc_top ENABLE_CORE1 = 1). Core 0 runs this file from IMEM0. Core 1 starts at 0x0000_8000.
//   1. IMEM1 is reachable over the data bus: a word write and read back.
//   2. A byte write to IMEM1 (read-modify-write in imem_port).
//   3. Core 0 copies the code between c1_start and c1_end into IMEM1. The code only uses
//      absolute addresses and relative jumps, so it runs at any address.
//   4. Core 1 stays in reset while CORE1_CTRL.RUN = 0: the flag in DMEM does not change.
//   5. RUN = 1 releases core 1, which writes MAGIC into the upper half of DMEM.
//   6. Core 0 writes a value, core 1 answers with value + 1 (both cores keep running).
//   7. BOOT_LOCK = 1 drops a write to IMEM1, like a write to IMEM0.
#include "test_macros.h"

#define SYSCTRL     0x20007000
#define S_LOCK      0x08
#define S_CORE1     0x20
#define IMEM1       0x00008000
#define IMEM1_LAST  0x00008FFC          // Last word of IMEM1 (4 KB)
#define FLAG        0x10002000          // Upper half of DMEM (SOC_DMEM_HALF)
#define MAGIC       0xC0DE0001
#define PING        0x5555AAAA

TEST_CODE_BEGIN
    li   s0, IMEM1
    li   s1, FLAG
    li   s2, SYSCTRL
    li   s3, IMEM1_LAST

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
    li   t0, FLAG
    li   t1, MAGIC
    sw   t1, 0(t0)
7:  lw   t2, 4(t0)
    beqz t2, 7b
    addi t2, t2, 1
    sw   t2, 8(t0)
8:  j    8b
c1_end:

TEST_DATA_BEGIN
