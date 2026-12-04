/* dual_hello.S - two-core program that tb_boot loads through the bootloader (V2-29, tier S3),
 * only with CORE1=1. The bootloader takes it into IMEM0 and jumps to it. The program then boots
 * the second core as docs/spec/v2_map.md section 6 says: it copies the code of core 1 into IMEM1
 * over the data bus, sets CORE1_CTRL.RUN, waits until core 1 answers in the upper half of DMEM,
 * prints "boot ok\n" and writes 1 to TOHOST. Nothing printed and no tohost write if core 1 does
 * not answer (tb_boot then fails on its timeout).
 * Position independent (lla is auipc based), like hello.S.
 */
#define UART_BASE   0x20001000
#define SYSCTRL     0x20007000
#define S_CORE1     0x20
#define IMEM1       0x00008000
#define FLAG        0x10002000
#define MAGIC       0xC0DE0B01
#define TOHOST      0x10000000

    .section .text.init, "ax"
    .globl  _start
_start:
    li      s0, UART_BASE
    li      s1, FLAG
    sw      zero, 0(s1)
    lla     a0, c1_start
    lla     a1, c1_end
    li      a2, IMEM1
1:  lw      t0, 0(a0)
    sw      t0, 0(a2)
    addi    a0, a0, 4
    addi    a2, a2, 4
    bltu    a0, a1, 1b
    li      t0, SYSCTRL
    li      t1, 1
    sw      t1, S_CORE1(t0)
    li      t1, MAGIC
2:  lw      t0, 0(s1)                   // Wait for core 1
    bne     t0, t1, 2b
    li      a1, 0x746F6F62              // "boot", first character in the low byte
    jal     putw
    li      a1, 0x0A6B6F20              // " ok\n"
    jal     putw
3:  lw      t0, 4(s0)                   // Wait until the line is idle (TXE = 1, TXB = 0)
    andi    t0, t0, 0x6
    li      t1, 0x2
    bne     t0, t1, 3b
    li      t0, TOHOST
    li      t1, 1
    sw      t1, 0(t0)
4:  j       4b

/* putw: send the 4 bytes of a1, low byte first */
putw:
    li      t2, 4
1:  lw      t0, 4(s0)
    andi    t0, t0, 1                   // TXF
    bnez    t0, 1b
    sw      a1, 0(s0)                   // DATA takes bits [7:0]
    srli    a1, a1, 8
    addi    t2, t2, -1
    bnez    t2, 1b
    ret

/* Code of core 1, copied to IMEM1: absolute addresses only */
    .align  2
c1_start:
    li      t0, FLAG
    li      t1, MAGIC
    sw      t1, 0(t0)
5:  j       5b
c1_end:
