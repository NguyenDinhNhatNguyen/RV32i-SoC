/* soc_hw.h - register map of the soc_top peripherals for C firmware.
 * Base addresses match rtl/bus/soc_map.vh; register offsets and bit masks match
 * rtl/periph/, rtl/bus/dma_apb.v, docs/spec/soc_spec.md, docs/spec/periph.md,
 * and docs/spec/v2_map.md. The accelerator is in fw/accel.h.
 * Every peripheral takes 32-bit word accesses only; other accesses return PSLVERR.
 */
#ifndef SOC_HW_H
#define SOC_HW_H
#include <stdint.h>

#define REG32(a)            (*(volatile uint32_t *)(a))

/* Memory and bus region base addresses (rtl/bus/soc_map.vh) */
#ifndef IMEM_BASE
#define IMEM_BASE           0x00000000u
#endif
#ifndef IMEM1_BASE
#define IMEM1_BASE          0x00008000u
#endif
#ifndef BOOT_BASE
#define BOOT_BASE           0x00010000u
#endif
#ifndef DMEM_BASE
#define DMEM_BASE           0x10000000u
#endif
#ifndef DMEM_HALF
#define DMEM_HALF           0x10002000u
#endif
#ifndef ACCEL_BASE
#define ACCEL_BASE          0x30000000u
#endif

/* Timer (CLINT style, 2-hart when CORE1=1), 0x2000_0000 (slot 0) */
#define TIMER_BASE          0x20000000u
#define TIMER_MTIME_LO      REG32(TIMER_BASE + 0x00)
#define TIMER_MTIME_HI      REG32(TIMER_BASE + 0x04)
#define TIMER_MTIMECMP_LO   REG32(TIMER_BASE + 0x08)    /* Reset value 0xFFFF_FFFF */
#define TIMER_MTIMECMP_HI   REG32(TIMER_BASE + 0x0C)    /* Reset value 0xFFFF_FFFF */
#define TIMER_MSIP          REG32(TIMER_BASE + 0x10)
#define TIMER_MTIMECMP1_LO  REG32(TIMER_BASE + 0x14)    /* Hart 1 (CORE1=1) */
#define TIMER_MTIMECMP1_HI  REG32(TIMER_BASE + 0x18)
#define TIMER_MSIP1         REG32(TIMER_BASE + 0x1C)

/* UART 8N1, 0x2000_1000 (slot 1) */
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

/* GPIO, 0x2000_2000 (slot 2) */
#define GPIO_BASE           0x20002000u
#define GPIO_DATA_OUT       REG32(GPIO_BASE + 0x00)
#define GPIO_DATA_IN        REG32(GPIO_BASE + 0x04)     /* Read only, 2-flop synchronizer */
#define GPIO_DIR            REG32(GPIO_BASE + 0x08)     /* 1 = output */
#define GPIO_IRQ_EN         REG32(GPIO_BASE + 0x0C)
#define GPIO_IRQ_STATUS     REG32(GPIO_BASE + 0x10)     /* Write 1 to clear */

/* SPI master, 0x2000_3000 (slot 3, rtl/periph/spi_apb.v) */
#define SPI_BASE            0x20003000u
#define SPI_DATA            REG32(SPI_BASE + 0x00)      /* W: TX byte [7:0], R: last RX byte */
#define SPI_STATUS          REG32(SPI_BASE + 0x04)
#define SPI_CTRL            REG32(SPI_BASE + 0x08)
#define SPI_ST_BUSY         (1u << 0)
#define SPI_ST_DONE         (1u << 1)                   /* Write 1 to clear (ENABLE_IO_IRQ=1) */
#define SPI_CTRL_CS_N       (1u << 0)                   /* Reset 1 (deselected) */
#define SPI_CTRL_CPOL       (1u << 1)
#define SPI_CTRL_CPHA       (1u << 2)
#define SPI_CTRL_IE         (1u << 3)
#define SPI_CTRL_DIV(d)     (((uint32_t)(d) & 0xFFu) << 8)

/* I2C master, 0x2000_4000 (slot 4, rtl/periph/i2c_apb.v) */
#define I2C_BASE            0x20004000u
#define I2C_DATA            REG32(I2C_BASE + 0x00)
#define I2C_CMD             REG32(I2C_BASE + 0x04)      /* Write: command bits */
#define I2C_STATUS          REG32(I2C_BASE + 0x04)      /* Read: BUSY, ACK_IN */
#define I2C_CTRL            REG32(I2C_BASE + 0x08)      /* [15:0] clock divider */
#define I2C_CMD_START       (1u << 0)
#define I2C_CMD_STOP        (1u << 1)
#define I2C_CMD_READ        (1u << 2)
#define I2C_CMD_WRITE       (1u << 3)
#define I2C_CMD_ACK_OUT     (1u << 4)
#define I2C_ST_BUSY         (1u << 0)
#define I2C_ST_ACK_IN       (1u << 1)

/* PWM, 0x2000_5000 (slot 5, rtl/periph/pwm_apb.v) */
#define PWM_BASE            0x20005000u
#define PWM_PERIOD          REG32(PWM_BASE + 0x00)
#define PWM_DUTY            REG32(PWM_BASE + 0x04)
#define PWM_CTRL            REG32(PWM_BASE + 0x08)
#define PWM_CTRL_EN         (1u << 0)

/* Interrupt controller, 0x2000_6000 (slot 6). Level sources, output to core 0 MEIP. */
#define IRQC_BASE           0x20006000u
#define IRQC_PENDING        REG32(IRQC_BASE + 0x00)     /* Read only */
#define IRQC_ENABLE         REG32(IRQC_BASE + 0x04)
#define SOC_IRQ_UART        0u
#define SOC_IRQ_ACCEL       1u
#define SOC_IRQ_GPIO        2u
#define SOC_IRQ_SPI         3u
#define SOC_IRQ_DMA         4u
#define SOC_IRQ_WDT         5u
#define SOC_IRQ_MBOX        6u
#define IRQ_UART            (1u << SOC_IRQ_UART)
#define IRQ_ACCEL           (1u << SOC_IRQ_ACCEL)
#define IRQ_GPIO            (1u << SOC_IRQ_GPIO)
#define IRQ_SPI             (1u << SOC_IRQ_SPI)
#define IRQ_DMA             (1u << SOC_IRQ_DMA)
#define IRQ_WDT             (1u << SOC_IRQ_WDT)
#define IRQ_MBOX            (1u << SOC_IRQ_MBOX)
#ifdef SOC_HAS_IPC_FIFO
#define SOC_IRQ_IPC_FIFO    7u
#define IRQ_IPC_FIFO        (1u << SOC_IRQ_IPC_FIFO)
#endif
#ifdef SOC_HAS_SHA256
#define SOC_IRQ_SHA256      8u
#define IRQ_SHA256          (1u << SOC_IRQ_SHA256)
#define SOC_IRQ_N           9u
#elif defined(SOC_HAS_IPC_FIFO)
#define SOC_IRQ_N           8u
#else
#define SOC_IRQ_N           7u
#endif

/* SYSCTRL & Watchdog, 0x2000_7000 (slot 9, rtl/periph/sysctrl_apb.v) */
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
#define SYSCTRL_RC_PIN      (1u << 0)
#define SYSCTRL_RC_WDT      (1u << 1)
#define SYSCTRL_LOCK_IMEM   (1u << 0)
#define SYSCTRL_WDT_EN      (1u << 0)
#define SYSCTRL_WDT_IRQ_EN  (1u << 1)
#define SYSCTRL_WDT_RST_EN  (1u << 2)
#define SYSCTRL_WDT_KEY     0x5A5AA5A5u
#define SYSCTRL_WDT_TIMEOUT (1u << 0)
#define SYSCTRL_CORE1_RUN   (1u << 0)

/* CRC-32, 0x2000_8000 (slot 10, rtl/periph/crc32_apb.v) */
#define CRC32_BASE          0x20008000u
#define CRC32_CTRL          REG32(CRC32_BASE + 0x00)    /* W: bit 0 restarts CRC */
#define CRC32_DATA_W        REG32(CRC32_BASE + 0x04)    /* W: 4 bytes, [7:0] first */
#define CRC32_DATA_B        REG32(CRC32_BASE + 0x08)    /* W: 1 byte [7:0] */
#define CRC32_RESULT        REG32(CRC32_BASE + 0x0C)    /* R: current CRC-32 */
#define CRC32_CTRL_INIT     (1u << 0)

/* SMP spinlocks & mailboxes (CORE1=1), 0x2000_9000 (slot 11, rtl/periph/smp_apb.v) */
#define SMP_BASE            0x20009000u
#define SMP_LOCK(n)         REG32(SMP_BASE + 4u * (n))
#define SMP_MBOX0           REG32(SMP_BASE + 0x20)      /* Core 0 -> Core 1 */
#define SMP_MBOX1           REG32(SMP_BASE + 0x24)      /* Core 1 -> Core 0 (IRQC bit 6) */
#define SMP_MBOX_STATUS     REG32(SMP_BASE + 0x28)
#define SMP_MBOX_IRQ_EN     REG32(SMP_BASE + 0x2C)
#define SMP_MBOX_FULL0      (1u << 0)
#define SMP_MBOX_FULL1      (1u << 1)

#ifdef SOC_HAS_IPC_FIFO
/* IPC 4x32 message FIFO (EXTRA=1, slot 12), 0x2000_A000 */
#define IPC_FIFO_BASE       0x2000A000u
#define IPC_FIFO_DATA       REG32(IPC_FIFO_BASE + 0x00)
#define IPC_FIFO_STATUS     REG32(IPC_FIFO_BASE + 0x04)
#define IPC_FIFO_CTRL       REG32(IPC_FIFO_BASE + 0x08)
#define IPC_FIFO_PEEK       REG32(IPC_FIFO_BASE + 0x0C)
#endif

#ifdef SOC_HAS_SHA256
/* SHA-256 accelerator (EXTRA=1, slot 13), 0x2000_B000 */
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

#ifdef SOC_HAS_PMU
/* Power Management Unit (EXTRA=1, slot 14), 0x2000_C000 */
#define PMU_BASE            0x2000C000u
#define PMU_PERIPH_EN       REG32(PMU_BASE + 0x00)
#define PMU_STATUS          REG32(PMU_BASE + 0x04)
#define PMU_SLEEP_CNT       REG32(PMU_BASE + 0x08)
#define PMU_EN_IPC_FIFO     (1u << 0)
#define PMU_EN_SHA256       (1u << 1)
#endif

/* DMA controller, 0x4000_0000 (slot 8, rtl/bus/dma_apb.v) */
#define DMA_BASE            0x40000000u
#define DMA_SRC             REG32(DMA_BASE + 0x00)
#define DMA_DST             REG32(DMA_BASE + 0x04)
#define DMA_LEN             REG32(DMA_BASE + 0x08)
#define DMA_CTRL            REG32(DMA_BASE + 0x0C)
#define DMA_STATUS          REG32(DMA_BASE + 0x10)
#define DMA_CTRL_START      (1u << 0)
#define DMA_CTRL_IRQ_EN     (1u << 1)
#define DMA_ST_BUSY         (1u << 0)
#define DMA_ST_DONE         (1u << 1)
#define DMA_ST_ERR          (1u << 2)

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
