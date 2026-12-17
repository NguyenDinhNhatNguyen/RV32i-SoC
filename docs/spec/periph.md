# Peripheral and boot ROM specification

Register maps of the blocks behind the APB3 bridge. Base addresses come from `rtl/bus/soc_map.vh` (`docs/spec/soc_spec.md` section 3). The accelerator has its own document in `docs/spec/accel.md`.

Common conventions for every APB3 peripheral:

- Word access only (`addr[1:0] = 0`). A misaligned address or an undefined offset returns `PSLVERR`, and the APB bridge turns it into `err` on the bus.
- Each block occupies a 4 KB window, decoded by `PADDR[11:2]`.
- Output interrupts are level type, through 1 flop (1-cycle delay). GPIO and SPI come directly from the status flop and the enable bit, and only IRQC latches. Software clears the interrupt at the peripheral itself.

## 1. Timer (`rtl/periph/timer_apb.v`, 0x2000_0000)

A reduced CLINT-style timer that counts every clock cycle.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | MTIME_LO | RW | 0 | Low 32 bits of the counter |
| 0x04 | MTIME_HI | RW | 0 | High 32 bits |
| 0x08 | MTIMECMP_LO | RW | 0xFFFF_FFFF | Low 32 bits of the compare value |
| 0x0C | MTIMECMP_HI | RW | 0xFFFF_FFFF | High 32 bits |
| 0x10 | MSIP | RW | 0 | bit0 drives `irq_software_i` of the core |
| 0x14 | MTIMECMP1_LO | RW | 0xFFFF_FFFF | Core 2, present only when `N_HART = 2` (`ENABLE_CORE1 = 1`) |
| 0x18 | MTIMECMP1_HI | RW | 0xFFFF_FFFF | Core 2 |
| 0x1C | MSIP1 | RW | 0 | bit0 drives `irq_software_i` of core 2 |

- `irq_timer = (mtime >= mtimecmp)`, connected directly to `irq_timer_i` of the core.
- Core 2 (04 Dec): parameter `N_HART` (default 1). With 2, `irq_timer1 = (mtime >= mtimecmp1)` and `irq_software1 = MSIP1` go to core 2, sharing `mtime`. With 1, offsets `0x14` to `0x1C` return `PSLVERR` as in V1. Tests: `tb_timer_hart1`, `fw/tests/soc/dual_core.S` tests 8 and 9.
- A 64-bit mtimecmp write does not cause a spurious interrupt: write HI = 0xFFFF_FFFF, then LO, then HI.
- A 64-bit mtime read: read HI, LO, HI, then compare the two HI values to catch a carry in between.

## 2. UART (`rtl/periph/uart_apb.v`, 0x2000_1000)

8N1 UART, with TX and RX FIFOs `2**FIFO_AW` bytes deep (default 8).

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | DATA | W | — | Pushes byte `[7:0]` into the TX FIFO. If the FIFO is full the byte is dropped and TXOVF is set |
| 0x00 | DATA | R | — | Pops byte `[7:0]` from the RX FIFO. An empty FIFO returns 0 with no error |
| 0x04 | STATUS | R | — | bit0 TXF, bit1 TXE, bit2 TXB, bit3 RXF, bit4 RXNE, bit5 OVR, bit6 FE, bit7 TXOVF |
| 0x04 | STATUS | W | — | Write 1 to bits 5..7 to clear. Other bits are ignored |
| 0x08 | CTRL | RW | 0x03 | bit0 TXEN, bit1 RXEN, bit2 TXIE, bit3 RXIE, bit4 ERRIE |
| 0x0C | BAUDDIV | RW | 27 | `baud = f_clk / (16 × DIV)`. 27 gives 115200 baud at 50 MHz (error +0.47%). At 100 MHz the reset value 27 gives 230,400 baud, and for 115200 write 54. Decided on 18 Nov to keep the reset value (`docs/spec/soc_spec.md` section 1) |

STATUS bit meanings:

| Bit | Name | Meaning |
| --- | --- | --- |
| 0 | TXF | TX FIFO full |
| 1 | TXE | TX FIFO empty |
| 2 | TXB | Shifting bits out |
| 3 | RXF | RX FIFO full |
| 4 | RXNE | RX FIFO has data |
| 5 | OVR | A new byte arrived while the RX FIFO was full (held until cleared) |
| 6 | FE | Stop bit is 0 (held until cleared) |
| 7 | TXOVF | DATA written while the TX FIFO was full (held until cleared) |

- `irq = TXIE & TXE | RXIE & RXNE | ERRIE & (OVR | FE | TXOVF)`.
- RX samples 16 times per bit, in the middle of the bit. The `uart_rx` pin goes through a 2-flop synchronizer.

## 3. GPIO (`rtl/periph/gpio_apb.v`, 0x2000_2000)

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | DATA_OUT | RW | 0 | Value driven to the pins |
| 0x04 | DATA_IN | R | — | Pin value (through a 2-flop synchronizer). A write returns `PSLVERR` |
| 0x08 | DIR | RW | 0 | 1 is output, 0 is input |
| 0x0C | IRQ_EN | RW | 0 | A bit set to 1 lets that pin raise an interrupt |
| 0x10 | IRQ_STATUS | RW1C | 0 | Set when the pin has a rising edge, write 1 to clear |

- There is no internal tri-state. `gpio_o`, `gpio_oe`, `gpio_i` are separate, and the pad is added at chip level.
- Interrupt: `irq = |(IRQ_STATUS & IRQ_EN)`, going to IRQC bit 2. A rising edge is caught after the 2-flop synchronizer and wins over a clear in the same cycle. A pin that is high at reset also sets its bit, so software clears `IRQ_STATUS` before enabling.
- `ENABLE_IO_IRQ = 0`: 0x0C and 0x10 do not exist (they return `PSLVERR`).

## 4. Interrupt collector IRQC (`rtl/periph/irqc_apb.v`, 0x2000_6000, RTL-11)

The registers frozen in `docs/spec/soc_spec.md` section 5:

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | PENDING | R | — | Each bit is the current level of one interrupt source. A write returns `PSLVERR` |
| 0x04 | ENABLE | RW | 0 | Enables each source. Keeps the low `SOC_IRQ_N = 7` bits by default (up to `9` bits when `EXTRA = 1`) |

- `irq = |(PENDING & ENABLE)`, through 1 flop, connected to `irq_external_i` of the core.
- `PENDING` follows the level of the source even when `ENABLE` is off, so software can read which source is pending.
- There is no write-1-to-clear. Software clears the interrupt at the peripheral itself: read `DATA` of the UART, write 1 to the `DONE` bit of the accelerator.

Interrupt source bit assignment (`SOC_IRQ_*` macros in `rtl/bus/soc_map.vh`):

| Bit | Source | Available in `soc_top` |
| --- | --- | --- |
| 0 | UART | `uart_irq` |
| 1 | Accelerator | `accel_irq` |
| 2 | GPIO | `gpio_irq` when `ENABLE_IO_IRQ = 1`, otherwise 0 |
| 3 | SPI | `spi_irq` when `ENABLE_IO_IRQ = 1` and `ENABLE_SPI = 1`, otherwise 0 |
| 4 | DMA | `dma_irq` when `ENABLE_DMA = 1`, otherwise 0 |
| 5 | Watchdog | `irq` of `sysctrl_apb` (`TIMEOUT & IRQ_EN`) when `ENABLE_SYSCTRL = 1`, otherwise 0 (connected 04 Dec) |
| 6 | Mailbox 1 | `irq1` of `smp_apb` (`FULL1 & IRQ_EN[1]`, core 2 sends to core 1) when `ENABLE_CORE1 = 1`, otherwise 0 (04 Dec) |
| 7 | IPC FIFO | `irq` of `ipc_fifo_apb` (`SOC_IRQ_IPC_FIFO`, APB slot 12, `0x2000_A000`) when `SOC_HAS_IPC_FIFO = 1`, otherwise 0 |
| 8 | SHA-256 | `irq` of `sha256_apb` (`SOC_IRQ_SHA256`, APB slot 13, `0x2000_B000`) when `SOC_HAS_SHA256 = 1` (`SOC_IRQ_N = 7` by default, `9` when `EXTRA = 1`) |

APB slot 6 is enabled in `soc_top`. To add a new source, connect it to the corresponding bit of `irq_src` in `soc_top` and increase `SOC_IRQ_N`.

## 5. Boot ROM (`rtl/mem/boot_rom.v`, 0x0001_0000)

- 1 KB (256 words), built from synthesized logic, with no macro.
- It is the reset vector of the core (`RESET_PC = 0x0001_0000`). Only the instruction fetch port can read it, and the data port cannot see it.
- Synchronous read like the SRAM: data is available in the next cycle.
- The content is in `rtl/mem/boot_rom_init.vh`: the UART bootloader (`fw/boot/boot.S`), generated by `scripts/gen_boot_rom.py` (`make boot-gen`). If pin `gpio_i[0] = 0` it jumps straight to the start of IMEM, and if 1 it loads a program over UART. The protocol is in `docs/design/boot_rom_and_loader.md`.

## 6. External pins of `soc_top`

| Pin | Direction | Width | Meaning |
| --- | --- | --- | --- |
| `clk` | in | 1 | System clock, fixed at 100 MHz (18 Nov), the course requirements ask for at least 50 MHz |
| `rst_n` | in | 1 | External reset, active low, asynchronous |
| `gpio_i` | in | 32 | GPIO input pins |
| `gpio_o` | out | 32 | GPIO output value |
| `gpio_oe` | out | 32 | 1 when the pin is an output |
| `uart_rx` | in | 1 | UART receive |
| `uart_tx` | out | 1 | UART transmit |
| `spi_sclk`, `spi_mosi`, `spi_cs_n` | out | 1 each | SPI master (section 8) |
| `spi_miso` | in | 1 | SPI receive |
| `pwm_o` | out | 1 | PWM output (section 9) |
| `i2c_scl_i`, `i2c_sda_i` | in | 1 each | Actual level on the I2C lines (section 10) |
| `i2c_scl_oe`, `i2c_sda_oe` | out | 1 each | 1 = the pad pulls the line to 0, 0 = released (pull-up resistor outside) |

109 signal pins in total. Pin placement on the die: `pnr/scripts/soc_floorplan.tcl` (left and right edges).

## 7. DMA (`rtl/bus/dma_apb.v`, 0x4000_0000, RTL-15, Tier 2)

Present only when `soc_top` is built with `ENABLE_DMA = 1`. The DMA is then the 2nd master of `sys_bus` and shares the bus with the core through a round-robin arbiter. With `ENABLE_DMA = 0` every access to 0x4000_0000 returns `err`.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | SRC | RW | 0 | Source byte address. Bits 1:0 always read 0 |
| 0x04 | DST | RW | 0 | Destination byte address. Bits 1:0 always read 0 |
| 0x08 | LEN | RW | 0 | Number of words to copy, 16 bit |
| 0x0C | CTRL | W | — | bit0 START (accepted only when idle), bit1 IRQ_EN |
| 0x0C | CTRL | R | 0 | bit1 IRQ_EN |
| 0x10 | STATUS | R | 0 | bit0 BUSY, bit1 DONE, bit2 ERR |
| 0x10 | STATUS | W | — | Write 1 to bit1 or bit2 to clear |

- Copies by word (`be = 4'b1111`), both source and destination increase by 4 after each word, copying forward word by word.
- Writes to SRC, DST, LEN, CTRL while BUSY are ignored. SRC, DST, LEN keep the written value, and the running address is kept internally.
- START clears DONE and ERR. With `LEN = 0`, DONE is set immediately and there is no bus transaction.
- A bus error on a read or write stops the DMA with ERR = 1 and DONE = 1. The words before the error have been copied.
- `irq = DONE & IRQ_EN`, through 1 flop, going to IRQC bit 4. Software clears it by writing 1 to the DONE bit of STATUS.
- Procedure: write SRC, DST, LEN, write CTRL = 1 (or 3 to use the interrupt), wait for DONE or the interrupt, read ERR, write STATUS = 2 to clear DONE.

## 8. SPI (`rtl/periph/spi_apb.v`, 0x2000_3000, RTL-13)

SPI master, 8-bit frames, MSB first. Word access, other offsets return PSLVERR. The register map follows the RTL (frozen 07 Nov).

| Offset | Name | R/W | Meaning |
| --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | Write: byte [7:0] to send, the transfer starts immediately. Read: the byte received in the most recent transfer |
| `0x04` | `STATUS` | R | Bit 0 `BUSY`: 1 while transferring. Writing here has no effect |
| `0x08` | `CTRL` | R/W | [15:8] clock divider (`sclk` toggles after every `DIV + 1` cycles), [2] CPHA, [1] CPOL, [0] `cs_n` (software pulls it low). Reset `0x1` |

- Software writes `CTRL` to select the mode and pull `cs_n` low, writes `DATA`, waits for `BUSY = 0`, and reads `DATA`.
- Interrupt (`ENABLE_IO_IRQ = 1`): `STATUS` bit 1 `DONE` is set when a transfer finishes, and writing 1 to this bit or starting a new transfer clears it. `CTRL` bit 3 `IE`. `irq = DONE & IE`, going to IRQC bit 3 (`SOC_IRQ_SPI`). When waiting for a transfer to finish, bit 0 of `STATUS` must be masked. With `ENABLE_IO_IRQ = 0` these two bits read 0.
- `mosi` comes from a flop. CPHA = 0: the first bit is available before the first edge, later bits change at the second edge, and the slave samples at the first edge. CPHA = 1: the bit changes at the first edge, and the slave samples at the second edge (fixed 10 Nov, before that `mosi` changed exactly at the sampling edge). `spi_apb` samples `miso` at the same edge as the slave.
- `tb_soc` loops `spi_mosi` back to `spi_miso`, and `fw/tests/soc/spi_pwm.S` checks all 4 modes. `tb/unit/tb_spi_apb.v` also checks that `mosi` does not change at the sampling edge, in all 4 modes.

## 9. PWM (`rtl/periph/pwm_apb.v`, 0x2000_5000, RTL-13)

Word access, other offsets return PSLVERR. The register map follows the RTL (frozen 07 Nov).

| Offset | Name | R/W | Meaning |
| --- | --- | --- | --- |
| `0x00` | `PERIOD` | R/W | PWM period, in clock cycles. Reset 0 |
| `0x04` | `DUTY` | R/W | Number of high cycles in one PWM period. `DUTY = 0` is always low, `DUTY ≥ PERIOD` is always high. Reset 0 |
| `0x08` | `CTRL` | R/W | Bit 0 `EN`: 1 = generate PWM. With `EN = 0` or `PERIOD = 0`, `pwm_o = 0`. Reset 0 |

- `tb_soc` connects `pwm_o` to pin `gpio_i[15]`, and `spi_pwm.S` reads it back through GPIO `DATA_IN`.

## 10. I2C (`rtl/periph/i2c_apb.v`, 0x2000_4000, RTL-14, Tier 2)

I2C master, open drain, MSB first. Word access, other offsets return PSLVERR. The register map follows the RTL (10 Nov).

| Offset | Name | R/W | Meaning |
| --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | Write: byte [7:0] to send (address or data). Read: the byte received by the most recent `READ` command. A write while busy is ignored |
| `0x04` | `CMD` / `STATUS` | R/W | Write (command): [0] `START`, [1] `STOP`, [2] `READ`, [3] `WRITE`, [4] `ACK_OUT` (the bit the master sends after a read byte, 1 = NACK). Read (status): [0] `BUSY`, [1] `ACK_IN` (the bit the slave returns after a write byte, 0 = ACK). Reset reads `0x2` |
| `0x08` | `CTRL` | R/W | [15:0] clock divider: each SCL step lasts `DIV + 1` cycles, and one SCL bit has 4 steps. A write while busy is ignored. Reset 0 |

- One command can combine several bits, executed in the order `START`, then `WRITE` or `READ`, then `STOP`. For example, writing one byte with START is `0x09`, and reading the last byte with NACK and STOP is `0x16`.
- `START` while the bus is busy (after an ACK, SCL low) is a repeated START: release SDA, raise SCL, then pull SDA low (fixed 10 Nov).
- Software writes `DATA`, writes `CMD`, waits for `BUSY = 0`, and reads `ACK_IN` or `DATA`.
- There is no clock stretching (`scl_i` is unused) and no interrupt.
- `tb/models/i2c_slave_model.v` is a simulated slave at address 0x50. `tb_i2c_apb` and `fw/tests/soc/i2c.S` use it to check write, read with repeated START, ACK, NACK and wrong address.

## 11. CRC32 (`rtl/periph/crc32_apb.v`, 0x2000_8000)

CRC-32 as in zlib and the bootloader: reflected polynomial `0xEDB88320`, initial value `0xFFFF_FFFF`, bit-reflected result. Word access, other offsets return `PSLVERR`. With `ENABLE_CRC = 0`, slot 10 is off and an access returns a bus error.

| Offset | Name | R/W | Meaning |
| --- | --- | --- | --- |
| `0x00` | `CTRL` | W | Bit 0 = 1: restart. Reads 0 |
| `0x04` | `DATA_W` | W | Feeds 4 bytes, byte `[7:0]` first. Reads 0 |
| `0x08` | `DATA_B` | W | Feeds byte `[7:0]`. Reads 0 |
| `0x0C` | `RESULT` | R | CRC of the bytes fed since the most recent restart. A write returns `PSLVERR` |

- Each write is processed within 1 cycle, with no wait state and no interrupt. Genus block run (04 Dec, `make synth-block B=crc32_apb`, 20 ns): 1,202.5 µm², 32 flops, 1 ICG, setup +9.951 ns. Report in `appendix/synth_blocks_v2/crc32_apb/`.
- Tests: `tb/unit/tb_crc32_apb.v`, `fw/tests/soc/crc_irq.S` (which also checks the GPIO and SPI interrupts on `soc_top`).

## 12. SYSCTRL (`rtl/periph/sysctrl_apb.v`, 0x2000_7000)

System control block in slot 9, level S2. The `soc_top` parameter is `ENABLE_SYSCTRL`, default 1. When set to 0, slot 9 returns a bus error, `wdt_rst_n = 1`, `boot_lock = 0`, and the `soc_top` logic is the same as the earlier version. Word access, other offsets or a write to a read-only register return `PSLVERR`. There is no wait state.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| 0x00 | `SOC_ID` | R | `0x0036_0200` | SoC ID (group 36, V2.0), parameter `SOC_ID`. A write returns `PSLVERR` |
| 0x04 | `RESET_CAUSE` | R, W1C | `0x1` | bit0 PIN: the most recent reset came from the `rst_n` pin. bit1 WDT: from the watchdog. Write 1 to clear. Only the `rst_n` pin resets this register, a watchdog reset does not |
| 0x08 | `BOOT_LOCK` | R, W1S | 0 | bit0 LOCK. Write 1 to set, a write of 0 is ignored, held until the next reset. **When set, every IMEM write from the data bus (core and DMA) is dropped without a bus error** (the IMEM port has no error return path, so firmware does not get a trap). It resets to 0, so riscv-tests (`tohost`, `fence_i`), the bootloader and DMA writes to IMEM are not affected unless firmware sets it. IMEM1 of level S3 shares this bit |
| 0x0C | `WDT_CTRL` | RW | 0 | bit0 EN, bit1 IRQ_EN, bit2 RST_EN. Writing EN from 0 to 1 loads `WDT_COUNT` from `WDT_LOAD`. `IRQ_EN = 1` lets the watchdog interrupt go to IRQC bit 5 (connected 04 Dec) |
| 0x10 | `WDT_LOAD` | RW | `0xFFFF_FFFF` | Reload value |
| 0x14 | `WDT_KICK` | W | — | Writing the correct key `0x5A5A_A5A5` loads `WDT_COUNT` from `WDT_LOAD`, and any other value is ignored. Reads 0 |
| 0x18 | `WDT_COUNT` | R | `0xFFFF_FFFF` | Counter, decrements by 1 every cycle when EN = 1. A write returns `PSLVERR` |
| 0x1C | `WDT_STATUS` | R, W1C | 0 | bit0 TIMEOUT |
| 0x20 | `CORE1_CTRL` | RW | 0 | bit0 RUN. Resets to 0: core 2 stays idle until firmware sets RUN = 1 (level S3, connected to core 2 since 04 Dec when `ENABLE_CORE1 = 1`) |

Two-stage watchdog. Each time `WDT_COUNT` reaches 0 it reloads from `WDT_LOAD` and:

- `TIMEOUT = 0`: sets `TIMEOUT`. The output is `irq = TIMEOUT & IRQ_EN` (level). This output has been connected to IRQC bit 5 since 04 Dec (`SOC_IRQ_WDT`, test `fw/tests/soc/wdt_irq.S`). The handler clears the interrupt by writing 1 to `WDT_STATUS` bit 0, or by turning off `IRQ_EN`.
- `TIMEOUT = 1` (not cleared since the previous time) and `RST_EN = 1`: watchdog reset.

Reset circuit (`docs/design/soc_top_integration.md`):

- `wdt_rst_n` comes from a flop and goes to 0 for `RST_CYCLES` (8) cycles. `soc_top` ANDs it with the `rst_n` pin at the input of `u_rst`, so every block still uses `rst_n_sync` (asynchronous assert, synchronous deassert) as in V1. STA checks the path from this flop to the two flops of `u_rst` as an ordinary recovery/removal path.
- The flop that generates the reset pulse and `RESET_CAUSE` use a separate reset `POR_RESETn`, taken from the `rst_n` pin through a second synchronizer `u_rst_por`. Therefore a watchdog reset does not clear them and the pulse does not end early by itself. The remaining flops (`BOOT_LOCK`, watchdog, `CORE1_CTRL`) use `rst_n_sync`, so after a watchdog reset the watchdog is off and the IMEM lock is open.

Tests: `tb/unit/tb_sysctrl_apb.v` (reset values, `PSLVERR`, IMEM lock, counting and kick, two stages, pulse width, `RESET_CAUSE` after a watchdog reset and a pin reset, `WDT_LOAD = 0`). SoC-level test: `fw/tests/soc/sysctrl.S` (run in `make fw-soc`): reset values, bus error, IMEM lock with `sw` and `sb`, counting and kick, `TIMEOUT`, then a real watchdog reset, the program runs again and checks `RESET_CAUSE = WDT`, watchdog off, IMEM lock open, DMEM data intact. Genus block run (01 Dec, `make synth-block B=sysctrl_apb`, 20 ns): 1,098.8 µm², 78 flops, 4 ICGs, setup +9.811 ns. Report in `appendix/synth_blocks_v2/sysctrl_apb/`.

## 13. Spinlock and mailbox (`rtl/periph/smp_apb.v`, 0x2000_9000)

Present only when `ENABLE_CORE1 = 1` (slot 11). Spec frozen on 04 Dec. Word access, other offsets return `PSLVERR`.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| `0x00` to `0x1C` | `LOCK0` to `LOCK7` | R/W | 0 | A read tries to take the lock: returns 0 and takes the lock if it is free, returns 1 if someone already holds it. Writing bit0 = 0 releases it, and bit0 = 1 takes it without trying |
| `0x20` | `MBOX0` | R/W | 0 | Core 1 sends to core 2. A write stores the word and sets `FULL0`. A read returns the word and clears `FULL0` |
| `0x24` | `MBOX1` | R/W | 0 | Core 2 sends to core 1, like `MBOX0` with `FULL1` |
| `0x28` | `MBOX_STATUS` | R | 0 | bit0 `FULL0`, bit1 `FULL1`. A write returns `PSLVERR` |
| `0x2C` | `MBOX_IRQ_EN` | RW | 0 | bit0 lets `FULL0` interrupt core 2, bit1 lets `FULL1` interrupt core 1 |

- `irq0 = FULL0 & IRQ_EN[0]` is connected directly to `irq_external_i` of core 2. `irq1 = FULL1 & IRQ_EN[1]` goes to IRQC bit 6 of core 1. Both interrupts are level type.
- `sys_bus` has only 1 request waiting for a response, so a `LOCKn` read is atomic between the two cores and the DMA. The cores do not need an atomic instruction (RV32I has no A extension).
- A write to a full mailbox overwrites it. Software reads `MBOX_STATUS` before sending.

Tests: `tb/unit/tb_smp_apb.v` (8 locks, two mailboxes, interrupts, `PSLVERR`). SoC level: `fw/tests/soc/dual_core.S` test 11 (both cores increment a shared counter 50 times each under `LOCK0`, the result must be 100, and an injected fault where the read does not take the lock gives FAIL) and test 12 (mailbox 0 interrupts core 2, core 2 replies through mailbox 1, core 1 sees IRQC bit 6). `fw/tests/soc/dual_bus.S` adds a long critical section under `LOCK1` and checks that the two locks are independent.

## 14. IPC FIFO message queue (`rtl/periph/ipc_fifo_apb.v`, 0x2000_A000, optional `EXTRA=1`)

An IPC with a 4-word queue, complementing the 1-word mailbox of `smp_apb`. APB slot 12, off by default (enabled by `EXTRA=1` or `SOC_HAS_IPC_FIFO=1`). It uses a 4 × 32-bit array of flip-flops with clock enable (no SRAM macro added), and `PRDATA`, `PSLVERR` and `irq` are all driven directly from flops, with 0 wait cycles.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | 0 | When `EN = 1`: a write pushes a word into the FIFO (if full it keeps the old data and sets `OVF`); a read returns the head element and pops it (if empty it returns 0 and sets `UDF`) |
| `0x04` | `STATUS` | R/W1C | `0x08` | `[2:0] LEVEL` (0..4), `[3] EMPTY`, `[4] FULL`, `[5] OVF` (W1C), `[6] UDF` (W1C) |
| `0x08` | `CTRL` | R/W | 0 | `[0] EN`, `[1] IE_NE` (`LEVEL > 0`), `[2] IE_WM` (`LEVEL >= WM + 1`), `[4:3] WM` (threshold 1..4). Writing bit `[8] = 1` quickly clears the pointers and flags |
| `0x0C` | `PEEK` | R | 0 | Reads the head element without popping it; a write returns `PSLVERR` |

The level interrupt, registered through a flop, is connected to IRQC bit 7 (`SOC_IRQ_IPC_FIFO`). Tests: `tb/unit/tb_ipc_fifo_apb.v`, `fw/tests/soc/ipc_fifo.S`, `fw/tests/soc/dual_ipc_fifo.S` (`CORE1=1`).

## 15. SHA-256 hardware accelerator and Secure Boot (`rtl/periph/sha256_apb.v`, 0x2000_B000, optional `EXTRA=1`)

APB slot 13, off by default (enabled by `EXTRA=1` or `SOC_HAS_SHA256=1`). It processes 1 block of 512 bits according to FIPS 180-4 with the parameter `SHA_ROUND_CYCLES = 1` by default (1 round/cycle, 64 cycles/block; setting `SHA_ROUND_CYCLES = 2` splits the `T1` addition into 2 stages through the flop `t1_q`, 128 cycles/block as timing margin without changing firmware because it reads the `DONE` flag). It stores `W[0..15]` and `[a..h]` as shift chains with enable flops to eliminate a large mux tree and to avoid toggling when idle or when `pmu_en_i = 0`. `PRDATA`, `PSLVERR` and `irq` are driven directly from flops, with 0 wait cycles. Only an accepted write of `CTRL.INIT = 1` (when `!BUSY`) has 7 wait cycles: `PREADY` is low until the 8 IV constants are loaded (`rtl/periph/sha256_apb.v` lines 124, 140, 238 to 248, 290).

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| `0x00` | `CTRL` | R/W | 0 | `[0] INIT` (sequentially loads the 8 FIPS 180-4 IV constants into the shift chain `[a..h]` in 8 cycles when `!BUSY`, does not set `DONE`), `[1] START` (runs 64 compression rounds when `!BUSY`), `[2] IRQ_EN` (enables the level interrupt when `DONE = 1`) |
| `0x04` | `STATUS` | R/W1C | 0 | `[0] BUSY` (read-only), `[1] DONE` (write 1 to clear) |
| `0x10` | `DIN_BE` | W | 0 | Shifts one 32-bit big-endian word into `W[0..15]` when `!BUSY`; a read returns 0 |
| `0x14` | `DIN_LE` | W | 0 | Shifts one 32-bit little-endian word (hardware byte order swap) into `W[0..15]` when `!BUSY`; a read returns 0 |
| `0x18` | `STATE` | W | 0 | Shifts one 32-bit word into `[a..h]` (write 8 words in the order `H7..H0` when chaining multiple blocks) when `!BUSY`; a read returns 0 |
| `0x20` | `DIGEST` | R | 0 | Sequentially reads the 8 result words `H7..H0` and rotates to restore `[a..h]`; a write returns `PSLVERR` |

The level interrupt is connected to IRQC bit 8 (`SOC_IRQ_SHA256`). The Boot ROM firmware (`fw/boot/boot_sec.S` when `SOC_HAS_SHA256 = 1`, packed by `scripts/uart_pack.py --secure`; when `EXTRA = 0` the default `fw/boot/boot.S` of `143/256` words is kept) checks the magic `"SECB"` (`0x53454342`), hashes the payload with `sha256_apb`, compares the 8 reference digest words in constant time, sets `SYSCTRL.BOOT_LOCK = 1` and then jumps to `entry + 0x28`; if the hash signature is wrong or the hardware block is missing, it refuses to boot (`NAK` in UART mode, stops in `WFI` in strap 0 / timeout mode). Tests: `tb/unit/tb_sha256_apb.v`, `fw/tests/soc/sha256.S`, `make sim-boot` (`secboot_ok`, `secboot_bad`).

## 16. Power management unit PMU (`rtl/periph/pmu_apb.v`, 0x2000_C000, optional `EXTRA=1`)

APB slot 14, off by default (opt-in through `EXTRA=1` or `SOC_HAS_PMU=1`; by default no flag that removes the block is passed and `pmu_en_* = 1` is hard-wired). It uses enable flops only (no hand-inserted clock-gating cells, to stay compatible with the automatic ICG flow of Genus) to freeze the switching activity of `ipc_fifo_apb` and `sha256_apb` when unused, and it also counts the `WFI` sleep cycles of the core through the existing `core_sleep` path in `soc_top`. `PRDATA` and `PSLVERR` are driven directly from flops, with 0 wait cycles.

| Offset | Name | Access | Reset | Meaning |
| --- | --- | --- | --- | --- |
| `0x00` | `PERIPH_EN` | R/W | `0x03` | `[0] EN_IPC_FIFO`, `[1] EN_SHA256`. When the corresponding bit is 0, the peripheral stops all of its internal flops, drives `irq = 0` and returns `PSLVERR` for every APB access |
| `0x04` | `STATUS` | R | `0x03` | `[1:0]` current enable state, `[8] IPC_ACTIVE`, `[9] SHA_BUSY`; a write returns `PSLVERR` |
| `0x08` | `SLEEP_CNT` | R/W1C | 0 | `[15:0]` 16-bit counter that increments when `core_sleep = 1` (`WFI`) and holds while the core runs; write bit `0 = 1` to clear it to 0 |

Tests: `tb/unit/tb_pmu_apb.v`, `fw/tests/soc/pmu.S`, `fw/tests/soc/dual_clint_pmu.S` (`CORE1=1`).

### 16.1 Genus `soc_top`, slow (source: Genus run of 08 Dec)

Synthesis area and timing table of the 3 extension blocks (`ipc_fifo_apb`, `sha256_apb`, `pmu_apb`) on GPDK45 slow corner:

| `soc_top` configuration (slow corner) | Off (`EXTRA=0`) | All 3 on (`EXTRA=1`) | Per-block breakdown / Notes |
| --- | --- | --- | --- |
| 1 core, `4.8 ns` | `135,121 µm²`, WNS `0` | `146,982 µm²` (`+8.8%`), WNS `0` | IPC only: `136,005 µm²`; SHA-256 only: `145,084 µm²`; PMU only: `134,877 µm²` |
| 1 core, `6.667 ns` | `128,419 µm²` | `140,364 µm²` | Meets timing at 150 MHz |
| 2 cores (`CORE1=1`), `6.667 ns` | `171,604 µm²` | `184,227 µm²` | 9 SRAM macros |
| 1-core sweep `WNS (ps)` (`4.7 / 4.6 / 4.5 / 4.4 ns`) | `−69 / −168 / −357 / −444` | `−126 / −224 / −308 / −588` | SHA 2 cycles/round (`SHA_ROUND_CYCLES=2`) at `4.4 ns`: `−595 ps` (no improvement → SHA is not on the critical path) |
| GLS SAIF `10 ns` (same hex set) | CoreMark `0.5539 mW`<br>Dhrystone `0.4874 mW` | CoreMark `0.5611 mW` (`+1.3%`)<br>Dhrystone `0.4960 mW` (`+1.8%`) | Gate-level power with real SAIF activity |

The final layout keeps `EXTRA=0` because the density in the 2-core configuration (`CORE1=1`) is already `≈ 91%`.
