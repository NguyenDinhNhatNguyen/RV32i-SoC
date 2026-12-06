/* soc_hw.h - SoC peripheral registers, matching docs/spec/soc_spec.md, docs/spec/periph.md,
 * and docs/spec/v2_map.md. Register offsets and bit masks match rtl/periph/.
 * Every peripheral takes 32-bit word accesses only; other sizes return PSLVERR.
 */
#ifndef SOC_HW_H
#define SOC_HW_H
#include <stdint.h>

#define REG32(a)            (*(volatile uint32_t *)(a))

/* Timer (CLINT style, 2-hart), 0x2000_0000 */
#define TIMER_BASE          0x20000000u
#define TIMER_MTIME_LO      REG32(TIMER_BASE + 0x00)
#define TIMER_MTIME_HI      REG32(TIMER_BASE + 0x04)
#define TIMER_MTIMECMP_LO   REG32(TIMER_BASE + 0x08)    /* Reset value 0xFFFF_FFFF */
#define TIMER_MTIMECMP_HI   REG32(TIMER_BASE + 0x0C)    /* Reset value 0xFFFF_FFFF */
#define TIMER_MSIP          REG32(TIMER_BASE + 0x10)
#define TIMER_MTIMECMP1_LO  REG32(TIMER_BASE + 0x14)
#define TIMER_MTIMECMP1_HI  REG32(TIMER_BASE + 0x18)
#define TIMER_MSIP1         REG32(TIMER_BASE + 0x1C)

/* UART 8N1, 0x2000_1000 */
#define UART_BASE           0x20001000u
#define UART_DATA           REG32(UART_BASE + 0x00)     /* Write pushes TX, read pops RX */
#define UART_STATUS         REG32(UART_BASE + 0x04)
#define UART_CTRL           REG32(UART_BASE + 0x08)
#define UART_BAUDDIV        REG32(UART_BASE + 0x0C)
#define UART_ST_TXF         (1u << 0)                   /* TX FIFO full */
#define UART_ST_TXE         (1u << 1)                   /* TX FIFO empty */
#define UART_ST_TXB         (1u << 2)                   /* Shifter busy */
#define UART_ST_RXF         (1u << 3)
#define UART_ST_RXNE        (1u << 4)
#define UART_ST_ERR         (7u << 5)                   /* OVR, FE, TXOVF: write 1 to clear */
#define UART_CTRL_TXEN      (1u << 0)
#define UART_CTRL_RXEN      (1u << 1)
#define UART_CTRL_TXIE      (1u << 2)
#define UART_CTRL_RXIE      (1u << 3)
#define UART_CTRL_ERRIE     (1u << 4)

/* GPIO, 0x2000_2000 */
#define GPIO_BASE           0x20002000u
#define GPIO_DATA_OUT       REG32(GPIO_BASE + 0x00)
#define GPIO_DATA_IN        REG32(GPIO_BASE + 0x04)     /* Read only, 2-flop synchronizer */
#define GPIO_DIR            REG32(GPIO_BASE + 0x08)     /* 1 = output */
#define GPIO_IRQ_EN         REG32(GPIO_BASE + 0x0C)
#define GPIO_IRQ_STATUS     REG32(GPIO_BASE + 0x10)

/* SPI master, 0x2000_3000 */
#define SPI_BASE            0x20003000u
#define SPI_TXDATA          REG32(SPI_BASE + 0x00)
#define SPI_RXDATA          REG32(SPI_BASE + 0x04)
#define SPI_STATUS          REG32(SPI_BASE + 0x08)
#define SPI_CTRL            REG32(SPI_BASE + 0x0C)
#define SPI_CLKDIV          REG32(SPI_BASE + 0x10)

/* I2C master, 0x2000_4000 */
#define I2C_BASE            0x20004000u
#define I2C_CMD             REG32(I2C_BASE + 0x00)
#define I2C_TXRX            REG32(I2C_BASE + 0x04)
#define I2C_STATUS          REG32(I2C_BASE + 0x08)
#define I2C_PRESCALE        REG32(I2C_BASE + 0x0C)

/* PWM, 0x2000_5000 */
#define PWM_BASE            0x20005000u
#define PWM_CTRL            REG32(PWM_BASE + 0x00)
#define PWM_PERIOD          REG32(PWM_BASE + 0x04)
#define PWM_DUTY            REG32(PWM_BASE + 0x08)

/* Interrupt controller, 0x2000_6000. Level sources, output to the core MEIP. */
#define IRQC_BASE           0x20006000u
#define IRQC_PENDING        REG32(IRQC_BASE + 0x00)     /* Read only */
#define IRQC_ENABLE         REG32(IRQC_BASE + 0x04)
#define IRQ_UART            (1u << 0)
#define IRQ_ACCEL           (1u << 1)
#define IRQ_GPIO            (1u << 2)
#define IRQ_SPI             (1u << 3)
#define IRQ_DMA             (1u << 4)
#define IRQ_WDT             (1u << 5)
#define IRQ_MBOX            (1u << 6)
#ifndef SOC_NO_IPC_FIFO
#define IRQ_IPC_FIFO        (1u << 7)
#endif
#ifndef SOC_NO_SHA256
#define IRQ_SHA256          (1u << 8)
#define SOC_IRQ_N           9u
#elif !defined(SOC_NO_IPC_FIFO)
#define SOC_IRQ_N           8u
#else
#define SOC_IRQ_N           7u
#endif

/* SYSCTRL & Watchdog, 0x2000_7000 */
#define SYSCTRL_BASE        0x20007000u
#define SYSCTRL_SOC_ID      REG32(SYSCTRL_BASE + 0x00)
#define SYSCTRL_RESET_CAUSE REG32(SYSCTRL_BASE + 0x04)
#define SYSCTRL_BOOT_LOCK   REG32(SYSCTRL_BASE + 0x08)
#define SYSCTRL_WDT_CTRL    REG32(SYSCTRL_BASE + 0x0C)
#define SYSCTRL_WDT_LOAD    REG32(SYSCTRL_BASE + 0x10)
#define SYSCTRL_WDT_KICK    REG32(SYSCTRL_BASE + 0x14)
#define SYSCTRL_WDT_COUNT   REG32(SYSCTRL_BASE + 0x18)
#define SYSCTRL_WDT_STATUS  REG32(SYSCTRL_BASE + 0x1C)
#define SYSCTRL_CORE1_CTRL  REG32(SYSCTRL_BASE + 0x20)

/* CRC-32, 0x2000_8000 */
#define CRC32_BASE          0x20008000u
#define CRC32_CRC           REG32(CRC32_BASE + 0x00)
#define CRC32_DATA          REG32(CRC32_BASE + 0x04)
#define CRC32_CTRL          REG32(CRC32_BASE + 0x08)

/* SMP spinlocks & mailboxes (CORE1=1), 0x2000_9000 */
#define SMP_BASE            0x20009000u
#define SMP_LOCK(n)         REG32(SMP_BASE + 4u * (n))
#define SMP_MBOX0           REG32(SMP_BASE + 0x20)
#define SMP_MBOX1           REG32(SMP_BASE + 0x24)
#define SMP_MBOX_STATUS     REG32(SMP_BASE + 0x28)
#define SMP_MBOX_IRQ_EN     REG32(SMP_BASE + 0x2C)

#ifndef SOC_NO_IPC_FIFO
/* IPC 4x32 message FIFO (extra-features, slot 12), 0x2000_A000 */
#define IPC_FIFO_BASE       0x2000A000u
#define IPC_FIFO_DATA       REG32(IPC_FIFO_BASE + 0x00)
#define IPC_FIFO_STATUS     REG32(IPC_FIFO_BASE + 0x04)
#define IPC_FIFO_CTRL       REG32(IPC_FIFO_BASE + 0x08)
#define IPC_FIFO_PEEK       REG32(IPC_FIFO_BASE + 0x0C)
#endif

#ifndef SOC_NO_SHA256
/* SHA-256 accelerator (extra-features, slot 13), 0x2000_B000 */
#define SHA256_BASE         0x2000B000u
#define SHA256_CTRL         REG32(SHA256_BASE + 0x00)
#define SHA256_STATUS       REG32(SHA256_BASE + 0x04)
#define SHA256_DIN_BE       REG32(SHA256_BASE + 0x10)
#define SHA256_DIN_LE       REG32(SHA256_BASE + 0x14)
#define SHA256_STATE        REG32(SHA256_BASE + 0x18)
#define SHA256_DIGEST       REG32(SHA256_BASE + 0x20)
#define SHA256_CTRL_INIT    (1u << 0)
#define SHA256_CTRL_START   (1u << 1)
#define SHA256_CTRL_IRQ_EN  (1u << 2)
#define SHA256_ST_BUSY      (1u << 0)
#define SHA256_ST_DONE      (1u << 1)
#endif

#ifndef SOC_NO_PMU
/* Power Management Unit (extra-features, slot 14), 0x2000_C000 */
#define PMU_BASE            0x2000C000u
#define PMU_PERIPH_EN       REG32(PMU_BASE + 0x00)
#define PMU_STATUS          REG32(PMU_BASE + 0x04)
#define PMU_SLEEP_CNT       REG32(PMU_BASE + 0x08)
#define PMU_EN_IPC_FIFO     (1u << 0)
#define PMU_EN_SHA256       (1u << 1)
#endif

/* DMA controller, 0x4000_0000 */
#define DMA_BASE            0x40000000u
#define DMA_SRC             REG32(DMA_BASE + 0x00)
#define DMA_DST             REG32(DMA_BASE + 0x04)
#define DMA_LEN             REG32(DMA_BASE + 0x08)
#define DMA_CTRL            REG32(DMA_BASE + 0x0C)
#define DMA_STATUS          REG32(DMA_BASE + 0x10)

/* Machine mode CSR bits */
#define MSTATUS_MIE         (1u << 3)
#define MIE_MSIE            (1u << 3)
#define MIE_MTIE            (1u << 7)
#define MIE_MEIE            (1u << 11)
#define MCAUSE_MSI          0x80000003u
#define MCAUSE_MTI          0x80000007u
#define MCAUSE_MEI          0x8000000Bu
#define MCAUSE_ILLEGAL      2u

#define write_csr(reg, v)   __asm__ __volatile__ ("csrw " #reg ", %0" :: "r"(v) : "memory")
#define set_csr(reg, v)     __asm__ __volatile__ ("csrs " #reg ", %0" :: "r"(v) : "memory")
#define clear_csr(reg, v)   __asm__ __volatile__ ("csrc " #reg ", %0" :: "r"(v) : "memory")

#endif
