# SoC specification (SP-01)

Frozen on 25 Oct. The detailed core part is in `docs/spec/core.md`. This document records only what the blocks must agree on: clock, reset, bus, address map, memory, interrupts and the accelerator interface. The registers of each peripheral and the external pins of `soc_top` are in `docs/spec/periph.md`.

Section 7 records 5 points that once conflicted between the planning document, the core spec and the check results, together with the decisions taken. All 5 points were implemented that way in the RTL and checked against the project brief (16 Oct): the brief does not specify any of them.

## 1. Clock and reset

- One clock domain `clk`, no CDC. The course requirements ask for at least 50 MHz (20 ns period). 100 MHz was chosen on 18 Nov: synthesis and PnR at 9 ns, signoff at 10 ns (`docs/implementation/timing_results.md` sections 5, 6).
- **Decided 18 Nov: keep the RTL and the boot ROM at 100 MHz.** The reset value `BAUDDIV = 27` and the bootloader parameters (`BOOT_CLK_HZ`, `BOOT_BAUD`, `BOOT_TIMEOUT`) are still computed for 50 MHz. At 100 MHz, the UART after reset and the bootloader run at 230,400 baud, and the bootloader timeout is 0.5 s. A program that needs 115200 baud writes `BAUDDIV = 54` itself. It is not changed because the boot ROM is logic, so changing its content changes the netlist and requires synthesis, PnR, LEC and GLS again. If 115200 baud is required right after reset, it is fixed in the final ECO round (before 03 Dec).
- Reset `rst_n` is active low, asynchronous on assert and synchronous on deassert.
- One 2-flop reset synchronizer in `soc_top`. Every block shares the output of this synchronizer.
- SDC: only a false path from the `rst_n` pin to the synchronizer. The deassert path after it must be checked for recovery/removal.

## 2. System bus

It uses exactly the protocol in `docs/spec/core.md` section 5.1, summarized:

| Channel | Signals | Direction |
| --- | --- | --- |
| Request | `req_valid`, `req_ready`, `addr[31:0]`, `we`, `be[3:0]`, `wdata[31:0]` | master → slave, except `req_ready` which goes the other way |
| Response | `rsp_valid`, `rdata[31:0]`, `err` | slave → master |

- A request is accepted when `req_valid && req_ready`. `req_ready=0` is a wait state.
- Each request has exactly one `rsp_valid`, at the earliest in the next cycle, in order. At most 1 request is outstanding.
- `err` is meaningful only when `rsp_valid=1`, and then `rdata=0`.
- `sys_bus` has the parameter `N_MASTER` (1 at first, 2 with the DMA, 4 when core 2 is enabled with `ENABLE_CORE1 = 1`, round-robin arbiter).

Low-speed peripherals connect through a `bus → APB3` bridge (following the section "Comparison with the standard option" of the planning document). Each peripheral is an APB3 slave, and the bridge turns the slave's `PSLVERR` into `err`.

## 3. Address map

`addr[31:28]` selects the region, and `addr[15:12]` selects the peripheral within region `0x2`.

| Region | Base address | Size | Notes |
| --- | --- | --- | --- |
| IMEM | 0x0000_0000 | see section 7.2 | `.text`, readable/writable from the bus to load programs |
| IMEM1 | 0x0000_8000 | 4 KB | (`ENABLE_CORE1 = 1`), the private IMEM of core 2 (`docs/spec/v2_map.md` section 6) |
| Boot ROM | 0x0001_0000 | 1 KB | Reset vector (section 7.1), readable only by the instruction fetch port. See `docs/spec/periph.md` |
| DMEM | 0x1000_0000 | see section 7.2 | `.rodata`, `.data`, `.bss`, stack at the top |
| Timer | 0x2000_0000 | 4 KB | APB slot 0: CLINT-style mtime/mtimecmp. Registers in `docs/spec/periph.md` |
| UART | 0x2000_1000 | 4 KB | APB slot 1, registers in `docs/spec/periph.md` |
| GPIO | 0x2000_2000 | 4 KB | APB slot 2, registers in `docs/spec/periph.md` |
| SPI | 0x2000_3000 | 4 KB | APB slot 3, tier 1 |
| I2C | 0x2000_4000 | 4 KB | APB slot 4, tier 2 |
| PWM | 0x2000_5000 | 4 KB | APB slot 5, tier 1 |
| IRQ ctrl | 0x2000_6000 | 4 KB | APB slot 6: reduced interrupt collector (RTL-11), see section 5 |
| SYSCTRL | 0x2000_7000 | 4 KB | APB slot 9: watchdog, `BOOT_LOCK`, `CORE1_CTRL` (`docs/spec/periph.md` section 12) |
| CRC32 | 0x2000_8000 | 4 KB | APB slot 10: registers in `docs/spec/periph.md` section 11 |
| SMP | 0x2000_9000 | 4 KB | APB slot 11: (`ENABLE_CORE1 = 1`), spinlock & mailbox (`docs/spec/periph.md` section 13) |
| IPC FIFO | 0x2000_A000 | 4 KB | APB slot 12 (optional `EXTRA = 1` / `SOC_HAS_IPC_FIFO = 1`), see `docs/spec/periph.md` section 14 |
| SHA-256 | 0x2000_B000 | 4 KB | APB slot 13 (optional `EXTRA = 1` / `SOC_HAS_SHA256 = 1`), see `docs/spec/periph.md` section 15 |
| PMU | 0x2000_C000 | 4 KB | APB slot 14 (optional `EXTRA = 1` / `SOC_HAS_PMU = 1`), see `docs/spec/periph.md` section 16 |
| Accelerator | 0x3000_0000 | 4 KB | APB slot 7, register map in `docs/spec/accel.md` |
| DMA | 0x4000_0000 | 4 KB | APB slot 8, tier 2 (`ENABLE_DMA = 1`) |

`tb/core/core_tb_map.vh` and `fw/common/link.ld` must match this table.

## 4. Memory

Result (21 Oct): the macro `sram_2k_macro` is available.

| Parameter | Value |
| --- | --- |
| Organization | 1024 words × 32 bit = 4 KB |
| Size | 80 × 100 µm |
| Pins | `CLK`, `CEN` (active low), `WEN` (active low), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Byte write | Not available |
| Files | LEF, `.lib`, `.v` model. No GDS and CDL, which are not needed per the course requirements (22 Oct) |

Synchronous read: `Q` is available in the next cycle, matching the bus rule of `rsp_valid` in the next cycle.

## 5. Interrupts

- The core has 3 level inputs: `irq_software_i`, `irq_timer_i`, `irq_external_i` (`docs/spec/core.md` section 4.10).
- `irq_timer_i` comes from the Timer (mtime ≥ mtimecmp).
- `irq_external_i` is the OR of the peripheral sources through the reduced interrupt collector (RTL-11): bit 0 UART, 1 accelerator (`irq` of the wrapper), 2 GPIO and 3 SPI, 4 DMA (`ENABLE_DMA = 1`), 5 watchdog (`ENABLE_SYSCTRL = 1`), 6 mailbox 1 (`ENABLE_CORE1 = 1`), plus two optional sources when `EXTRA = 1`: bit 7 `ipc_fifo` (`SOC_HAS_IPC_FIFO = 1`) and bit 8 `sha256` (`SOC_HAS_SHA256 = 1`). The total number of sources is `SOC_IRQ_N = 7` by default and `9` when `EXTRA = 1`. The detailed bit assignment is in `docs/spec/periph.md` section 4.
- Registers of the interrupt collector:
  - `PENDING` (0x00) read-only. Each bit directly reflects the level of one interrupt source.
  - `ENABLE` (0x04) read/write.
  - `irq_external_i = OR(PENDING & ENABLE)`.
- Software clears the interrupt at the peripheral itself, for example by reading `DATA` of the UART, or writing 1 to the `DONE` bit of the accelerator `STATUS` register (0x004).
- Reason: the interrupt sources are level type. If `PENDING` were write-1-to-clear, the bit would be set again immediately while the source still holds its level.

## 6. Accelerator

- It connects as an APB3 slave, using the existing `rtl/accel/accel_apb.v` (APB3 with word access only, `PSLVERR` for undefined addresses and for writes to C_BUF).
- Register map (base 0x3000_0000): CTRL 0x000, STATUS 0x004, INFO 0x008, A_BUF 0x100, B_BUF 0x200, C_BUF 0x300. Details in `docs/spec/accel.md`.
- The `irq` of the accelerator goes to the interrupt collector (section 5).
- Firmware uses `fw/accel.h`.

## 7. Decisions (25 Oct)

### 7.1 Reset vector

- Planning document: 0x0000_0000 (start of IMEM).
- `rv32_core`: default `RESET_PC = 0x0001_0000` (boot ROM).
- **Decision:** keep 0x0001_0000 as in the core (`SOC_BOOT_BASE` in `rtl/bus/soc_map.vh`). RTL-08 already has a small boot ROM to load IMEM. In simulation, the parameter `RESET_PC` is set back to 0x0000_0000 to run the program loaded with `$readmemh` directly.
- **Strap pin `gpio_i[0]`** (D-039, `docs/design/boot_rom_and_loader.md` section 2): the boot ROM reads this pin right after reset.

| `gpio_i[0]` | Behavior |
| --- | --- |
| 0 | Jump straight to the start of IMEM (0x0000_0000), without touching the UART |
| 1 | Wait for the UART bootloader for at most `TIMEOUT_CYCLES`. When loading finishes or time runs out, jump to 0x0000_0000 |

The board needs a jumper that pulls `gpio_i[0]` to 1 when a program is to be loaded. After boot, this pin is used as a normal GPIO. A build without a GPIO to read the pin gets a bus error and traps to the IMEM jump branch, the same as strap 0.

### 7.2 IMEM and DMEM capacity

- One macro is only 4 KB. `tb/core/core_tb_map.vh` currently assumes 16 KB per region.
- CoreMark needs about 12–16 KB for `.text` and a few KB for data and stack. Dhrystone is much smaller.
- Options:

| Option | IMEM | DMEM | Macros | Macro area | Can run |
| --- | --- | --- | --- | --- | --- |
| A | 4 KB | 4 KB | 2 | 0.016 mm² | Dhrystone, riscv-tests |
| B | 8 KB | 8 KB | 4 | 0.032 mm² | Dhrystone, possibly a reduced CoreMark |
| C | 16 KB | 16 KB | 8 | 0.064 mm² | CoreMark, matches the current testbench |

- **Decision:** C, 8 macros (`SOC_IMEM_BANK_W = SOC_DMEM_BANK_W = 2`). It matches the testbench and is enough for CoreMark (a PPA score). The course requirements only ask for SRAM hard macros and do not limit the number of macros. The die estimate is in `docs/design/floorplan.md`. To change to A or B, only `BANK_W` and `SIZE` in `soc_map.vh` need to be edited.

### 7.3 Byte write (SB, SH)

- The core issues `be[3:0]`, and the macro has no byte-write pin.
- **Decision:** the SRAM wrapper (RTL-08, `rtl/mem/sram_wrap.v`) does a read-modify-write when `be != 4'b1111`. In cycle 1 it reads the word with `req_ready=0`, and in cycle 2 it merges the new byte and writes. A byte/half store takes 1 extra cycle, which fits the wait state rule of the bus. SW and all reads still take 1 cycle.

### 7.4 Unmapped addresses

- Planning document: a read returns 0 and a write is ignored.
- `docs/spec/core.md`: the error slave returns `err` and the core takes an access fault.
- **Decision:** return `err` as in the core spec (`sys_bus.v`, error slave `S_ERR`). A software bug shows up immediately instead of silently reading 0, and `accel_apb` already does this with `PSLVERR`.

### 7.5 Accelerator path

- The core bus returns data in the next cycle. `accel_wrapper` returns `s_rdata` within the same cycle.
- **Decision:** connect through the APB bridge with `accel_apb`, APB slot 7 in `soc_top.v` (section 6). The wrapper needs no change, and every peripheral takes the same path.

## 8. Status

| Item | Status |
| --- | --- |
| 1. Clock, reset | Frozen, following the planning document |
| 2. Bus | Frozen, following `docs/spec/core.md` 5.1 |
| 3. Address map | Frozen |
| 4. Memory | Frozen (7.2, 7.3) |
| 5. Interrupts | Frozen (IRQ ctrl, read-only PENDING, 23 Oct) |
| 6. Accelerator | Frozen (7.5) |
