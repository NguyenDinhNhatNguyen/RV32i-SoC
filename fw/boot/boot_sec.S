/* boot.S - UART bootloader + hardware SHA-256 Secure Boot in 1 KB boot ROM at 0x0001_0000.
 * Spec: docs/design/boot_rom_and_loader.md, docs/spec/periph.md section 15.
 */

#ifndef CLK_HZ
#define CLK_HZ          50000000
#endif
#ifndef BAUD
#define BAUD            115200
#endif
#ifndef TIMEOUT_CYCLES
#define TIMEOUT_CYCLES  50000000
#endif
#ifndef IMEM_SIZE
#define IMEM_SIZE       16384
#endif
#ifndef DMEM_BASE
#define DMEM_BASE       0x10000000
#endif
#ifndef DMEM_SIZE
#define DMEM_SIZE       16384
#endif

#define BAUD_DIV        ((CLK_HZ + 8 * BAUD) / (16 * BAUD))

#define GPIO_BASE       0x20002000
#define GPIO_DATA_IN    0x04
#define STRAP_UART      0x01

#define UART_BASE       0x20001000
#define UART_DATA       0x00
#define UART_STATUS     0x04
#define UART_CTRL       0x08
#define UART_BAUDDIV    0x0C
#define ST_TXF          0x01
#define ST_TXE          0x02
#define ST_TXB          0x04
#define ST_RXNE         0x10
#define ST_STICKY       0xE0
#define CTRL_RESET      0x03

#define SYSCTRL_BASE    0x20007000
#define SYS_BOOT_LOCK   0x08

#define SHA_BASE        0x2000B000
#define SHA_CTRL        0x00
#define SHA_STATUS      0x04
#define SHA_DIN_BE      0x10
#define SHA_DIN_LE      0x14
#define SHA_STATE       0x18
#define SHA_DIGEST      0x20
#define SECB_MAGIC      0x53454342

#define MAGIC           0xA5
#define READY           0x3E
#define SYNC            0x5A
#define ACK             0x06
#define NAK             0x15
#define NO_JUMP         0xFFFFFFFF
#define CRC_POLY        0xEDB88320

#if TIMEOUT_CYCLES > 0x7FFFFFFF
#error "TIMEOUT_CYCLES must fit in 31 bits"
#endif
#if BAUD_DIV < 1 || BAUD_DIV > 0xFFFF
#error "BAUDDIV out of range, check CLK_HZ and BAUD"
#endif

    .globl  BOOT_TIMEOUT, BOOT_BAUDDIV, BOOT_CLK_HZ, BOOT_BAUD, BOOT_IMEM_SIZE
    .globl  BOOT_DMEM_BASE, BOOT_DMEM_SIZE
    .set    BOOT_TIMEOUT,   TIMEOUT_CYCLES
    .set    BOOT_BAUDDIV,   BAUD_DIV
    .set    BOOT_CLK_HZ,    CLK_HZ
    .set    BOOT_BAUD,      BAUD
    .set    BOOT_IMEM_SIZE, IMEM_SIZE
    .set    BOOT_DMEM_BASE, DMEM_BASE
    .set    BOOT_DMEM_SIZE, DMEM_SIZE

    .section .text.init, "ax"
    .globl  _start
_start:
    la      t0, run_imem
    csrw    mtvec, t0
    li      t1, GPIO_BASE
    li      s0, UART_BASE
    li      s1, IMEM_SIZE
    li      a3, CRC_POLY
    lw      t0, GPIO_DATA_IN(t1)
    andi    t0, t0, STRAP_UART
    beqz    t0, boot_imem
    li      t0, BAUD_DIV
    sw      t0, UART_BAUDDIV(s0)
    li      t0, CTRL_RESET
    sw      t0, UART_CTRL(s0)
drain:
    lw      t0, UART_STATUS(s0)
    andi    t0, t0, ST_RXNE
    beqz    t0, 1f
    lw      t0, UART_DATA(s0)
    j       drain
1:  li      t0, ST_STICKY
    sw      t0, UART_STATUS(s0)

    csrr    s3, mcycle
    li      s4, TIMEOUT_CYCLES
wait_magic:
    csrr    t0, mcycle
    sub     t0, t0, s3
    bgeu    t0, s4, boot_imem
    lw      t0, UART_STATUS(s0)
    andi    t0, t0, ST_RXNE
    beqz    t0, wait_magic
    lw      t0, UART_DATA(s0)
    andi    t0, t0, 0xFF
    li      t1, MAGIC
    bne     t0, t1, wait_magic
    li      a0, READY
    jal     putc

wait_sync:
    jal     getc
    li      t1, SYNC
    bne     a0, t1, wait_sync

    li      a2, -1
    jal     s2, getw
    mv      s5, a1
    jal     s2, getw
    mv      s6, a1
    jal     s2, getw
    mv      s8, a1
    or      t0, s5, s6
    andi    t0, t0, 3
    bnez    t0, nak
    beqz    s6, nak
    mv      t1, s5
    mv      t0, s1
    bltu    s5, s1, 1f
    li      t1, DMEM_BASE
    sub     t1, s5, t1
    li      t0, DMEM_SIZE
    bgeu    t1, t0, nak
1:  sub     t0, t0, t1
    bltu    t0, s6, nak
    li      t0, NO_JUMP
    beq     s8, t0, 2f
    andi    t0, s8, 3
    bnez    t0, nak
    bgeu    s8, s1, nak
2:  li      a0, ACK
    jal     putc

    mv      t2, s5
    add     t3, s5, s6
data:
    jal     s2, getw
    sw      a1, 0(t2)
    addi    t2, t2, 4
    bne     t2, t3, data
    not     s7, a2
    jal     s2, getw
    bne     a1, s7, nak

    li      t0, NO_JUMP
    bne     s8, t0, check_secb
    li      a0, ACK
    jal     putc
    j       wait_sync

boot_imem:
    li      s8, 0
    li      s0, 0

check_secb:
    lw      t0, 0(s8)
    li      t1, SECB_MAGIC
    bne     t0, t1, boot_go

    lw      s6, 4(s8)                   // payload byte length
    beqz    s6, sec_fail
    andi    t0, s6, 3
    bnez    t0, sec_fail
    addi    t5, s8, 40                  // payload pointer
    bltu    s1, t5, sec_fail
    sub     t0, s1, t5
    bltu    t0, s6, sec_fail
    la      t0, sec_fail
    csrw    mtvec, t0
    li      t4, SHA_BASE
    slli    s7, s6, 3                   // bit length
    li      t6, 0                       // padding FSM state

    li      t0, 1                       // CTRL.INIT -> loads FIPS IV in 8 cycles (sha256_apb.v:238)
    sw      t0, SHA_CTRL(t4)

sec_blk:
    lw      a0, SHA_DIGEST(t4)
    lw      a1, SHA_DIGEST(t4)
    lw      a3, SHA_DIGEST(t4)
    lw      t3, SHA_DIGEST(t4)
    lw      s2, SHA_DIGEST(t4)
    lw      s3, SHA_DIGEST(t4)
    lw      s4, SHA_DIGEST(t4)
    lw      s5, SHA_DIGEST(t4)

    li      a2, 0
sec_word:
    beqz    s6, sec_pad
    lw      t0, 0(t5)
    sw      t0, SHA_DIN_LE(t4)
    addi    t5, t5, 4
    addi    s6, s6, -4
    j       sec_next
sec_pad:
    bnez    t6, 2f
    lui     t1, 0x80000
    sltiu   t6, a2, 14
    addi    t6, t6, 1
    j       sec_din_be
2:  li      t1, 0
    bnez    a2, 3f
    li      t6, 2
3:  li      t0, 15
    bne     a2, t0, sec_din_be
    li      t0, 2
    bne     t6, t0, sec_din_be
    mv      t1, s7
    li      t6, 3
sec_din_be:
    sw      t1, SHA_DIN_BE(t4)
sec_next:
    addi    a2, a2, 1
    li      t0, 16
    bne     a2, t0, sec_word

    li      t0, 2
    sw      t0, SHA_CTRL(t4)
sec_wait:
    lw      t0, SHA_STATUS(t4)
    andi    t0, t0, 2
    beqz    t0, sec_wait

    lw      t0, SHA_DIGEST(t4)
    add     a0, a0, t0
    lw      t0, SHA_DIGEST(t4)
    add     a1, a1, t0
    lw      t0, SHA_DIGEST(t4)
    add     a3, a3, t0
    lw      t0, SHA_DIGEST(t4)
    add     t3, t3, t0
    lw      t0, SHA_DIGEST(t4)
    add     s2, s2, t0
    lw      t0, SHA_DIGEST(t4)
    add     s3, s3, t0
    lw      t0, SHA_DIGEST(t4)
    add     s4, s4, t0
    lw      t0, SHA_DIGEST(t4)
    add     s5, s5, t0
    sw      a0, SHA_STATE(t4)
    sw      a1, SHA_STATE(t4)
    sw      a3, SHA_STATE(t4)
    sw      t3, SHA_STATE(t4)
    sw      s2, SHA_STATE(t4)
    sw      s3, SHA_STATE(t4)
    sw      s4, SHA_STATE(t4)
    sw      s5, SHA_STATE(t4)
    li      t0, 3
    bne     t6, t0, sec_blk

    addi    t2, s8, 8
    addi    t3, s8, 40
    li      t1, 0
sec_cmp:
    lw      t0, SHA_DIGEST(t4)
    lw      a0, 0(t2)
    xor     t0, t0, a0
    or      t1, t1, t0
    addi    t2, t2, 4
    bne     t2, t3, sec_cmp
    bnez    t1, sec_fail

    li      t0, SYSCTRL_BASE
    li      t1, 1
    sw      t1, SYS_BOOT_LOCK(t0)
    addi    s8, s8, 40

boot_go:
    beqz    s0, boot_jump
    li      a0, ACK
    jal     putc
tx_wait:
    lw      t0, UART_STATUS(s0)
    andi    t0, t0, ST_TXE | ST_TXB
    li      t1, ST_TXE
    bne     t0, t1, tx_wait
    fence.i
boot_jump:
    mv      t0, s8
    j       handoff

    .balign 4
sec_fail:
    la      t0, run_imem
    csrw    mtvec, t0
    beqz    s0, sec_halt
    li      a3, CRC_POLY
nak:
    li      a0, NAK
    jal     putc
    j       wait_sync
sec_halt:
    wfi
    j       sec_halt

    .balign 4
run_imem:
    li      t0, 0

handoff:
    csrw    mtvec, zero
    li      ra, 0
    li      t1, 0
    li      t2, 0
    li      t3, 0
    li      t4, 0
    li      t5, 0
    li      t6, 0
    li      s0, 0
    li      s1, 0
    li      s2, 0
    li      s3, 0
    li      s4, 0
    li      s5, 0
    li      s6, 0
    li      s7, 0
    li      s8, 0
    li      a0, 0
    li      a1, 0
    li      a2, 0
    li      a3, 0
    jr      t0

getw:
    li      a1, 0
    li      t4, 0
1:  jal     getc
    jal     crc8
    sll     t5, a0, t4
    or      a1, a1, t5
    addi    t4, t4, 8
    li      t5, 32
    bne     t4, t5, 1b
    jr      s2

getc:
    lw      t0, UART_STATUS(s0)
    andi    t0, t0, ST_RXNE
    beqz    t0, getc
    lw      a0, UART_DATA(s0)
    andi    a0, a0, 0xFF
    ret

putc:
    lw      t0, UART_STATUS(s0)
    andi    t0, t0, ST_TXF
    bnez    t0, putc
    sw      a0, UART_DATA(s0)
    ret

crc8:
    xor     a2, a2, a0
    li      t5, 8
1:  andi    t6, a2, 1
    srli    a2, a2, 1
    beqz    t6, 2f
    xor     a2, a2, a3
2:  addi    t5, t5, -1
    bnez    t5, 1b
    ret


