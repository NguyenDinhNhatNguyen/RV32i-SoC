# System bus and memory

Bus protocol follows `docs/spec/core.md` section 5.1. Address map follows `docs/spec/soc_spec.md` section 3. Timing diagrams are in `docs/timing_bus.md`.

## 1. Files

| File | Content |
| --- | --- |
| `rtl/bus/soc_map.vh` | Address map, APB slot indices, default macro counts. Single source for every block |
| `rtl/bus/sys_bus.v` | valid/ready interconnect, address decoding, `N_MASTER` round-robin arbiter, error slave. `ENABLE_IMEM1 = 1` adds the IMEM slave of core 2 at `0x0000_8000` (default 0) |
| `rtl/bus/apb_bridge.v` | Bus to APB3 bridge, 12 PSEL slots by default (`SOC_APB_N = 12`, up to `15` when `EXTRA = 1`), a slot is disabled with `APB_EN` |
| `rtl/mem/sram_array.v` | Combines 2^`BANK_W` `sram_2k_macro` macros into one array |
| `rtl/mem/sram_wrap.v` | valid/ready slave for the SRAM array (DMEM), read-modify-write for SB/SH |
| `rtl/mem/imem_port.v` | IMEM shared between the instruction port and the data bus, with the boot ROM. Parameter `BASE` shifts the fetch window, `BOOT_EN = 0` drops the boot ROM, used for the IMEM of core 2 |
| `rtl/mem/boot_rom.v`, `boot_rom_init.vh` | 1 KB boot ROM in logic, content kept separate so a script can regenerate it |
| `tb/models/sram_2k_macro.v` | In-house macro model, with the exact name and pins of the real macro |
| `tb/unit/tb_sys_bus.v`, `tb_apb_bridge.v`, `tb_sram_wrap.v`, `tb_imem_port.v` | Unit tests |
| `tb/soc/tb_core_bus.v`, `fw/tests/bus/bus.S` | Real core running on the bus and memory |

## 2. Connection diagram

```text
             instruction port (if_*)
 rv32_core ─────────────────────────────► imem_port ── 4 IMEM macros + boot ROM
     │ data port (d_*)                        ▲
     ▼                                        │ imem_req
  sys_bus (master 0, master 1 is DMA, master 2 is core 2 when ENABLE_CORE1 = 1) ──┤
     │                                        │ dmem_req
     │                                        ▼
     │                                    sram_wrap ── 4 DMEM macros
     │ apb_req
     ▼
  apb_bridge ── PSEL[0..11] (0..14 when EXTRA = 1) ── Timer, UART, GPIO, SPI, I2C, PWM, IRQC, accel_apb, DMA, SYSCTRL, CRC32, SMP (+ IPC FIFO, SHA-256, PMU)
```

## 3. Address decoding

`sys_bus` selects the slave with `addr[31:28]`.

| Region | Slave | Condition, otherwise err is returned |
| --- | --- | --- |
| 0x0 | IMEM (`0x0000_0000`) and IMEM1 (`0x0000_8000`, 4 KB when `ENABLE_IMEM1 = 1`) | offset inside the IMEM0 or IMEM1 window. The boot ROM at 0x0001_0000 cannot be read from the data bus |
| 0x1 | DMEM | offset < DMEM size |
| 0x2, 0x3, 0x4 | `apb_bridge` | The bridge decodes the slot itself |
| others | Error slave | Always err |

`apb_bridge` selects the slot:

| Address | Slot (PSEL bit) | Block |
| --- | --- | --- |
| 0x2000_0000 + n × 0x1000, n = 0..6 | n | Timer, UART, GPIO, SPI, I2C, PWM, IRQC |
| 0x3000_0000 .. 0x3000_0FFF | 7 | Accelerator (`accel_apb`) |
| 0x4000_0000 .. 0x4000_0FFF | 8 | DMA (`dma_apb`, Tier 2, when `ENABLE_DMA = 1`) |
| 0x2000_7000 | 9 | SYSCTRL (`sysctrl_apb`, when `ENABLE_SYSCTRL = 1`: `SOC_ID`, `RESET_CAUSE`, `BOOT_LOCK`, watchdog, `CORE1_CTRL`) |
| 0x2000_8000 | 10 | CRC32 (`crc32_apb`, when `ENABLE_CRC = 1`) |
| 0x2000_9000 | 11 | Spinlock and mailbox (`smp_apb`, when `ENABLE_CORE1 = 1`) |
| 0x2000_A000 | 12 | IPC FIFO (`ipc_fifo_apb`, option `EXTRA = 1` / `SOC_HAS_IPC_FIFO = 1`) |
| 0x2000_B000 | 13 | SHA-256 (`sha256_apb`, option `EXTRA = 1` / `SOC_HAS_SHA256 = 1`) |
| 0x2000_C000 | 14 | PMU (`pmu_apb`, option `EXTRA = 1` / `SOC_HAS_PMU = 1`) |

PADDR is a 12-bit offset inside the slot, matching `accel_apb`, `timer_apb`, `gpio_apb`.

The bridge returns err without creating an APB transaction when: the address belongs to no slot, the slot has `APB_EN = 0` (feature disabled), or `be != 4'b1111`. APB3 has no PSTRB, so firmware accesses peripherals with `lw`/`sw`. For example `putchar` must write the UART with `sw`, not `sb`.

## 4. Design points

### 4.1 sys_bus

- The whole bus has at most 1 request waiting for a response. A new request is accepted when the bus is idle or in the same cycle as a response. With 1 master no cycle is lost compared with a direct connection (back-to-back loads still run at 1 instruction per cycle). With 2 masters, DMA and core transactions interleave, which is simple and always in order.
- Round-robin arbiter. When a request has appeared at the slave but the slave has not accepted it (SB/SH wait state), the grant is held for that master. This way the slave always sees a stable request (rule 1).
- `m_rsp_err` is per master and is 0 when there is no `rsp_valid`, because the core uses `d_rsp_err_i` without going through `d_rsp_valid_i`.
- There is no path from the slave ready back to the slave valid (rule 5).

### 4.2 Memory

- Default is option C (SoC spec section 7.2): IMEM 16 KB, DMEM 16 KB, 4 macros per region. Change it with `SOC_IMEM_BANK_W`, `SOC_DMEM_BANK_W` in `soc_map.vh` (0 = 1 macro of 4 KB, 1 = 8 KB, 2 = 16 KB). Update `fw/common/link.ld` and `tb/core/core_tb_map.vh` to match.
- The upper address bits select the macro. Only the selected macro has `CEN = 0`, the other macros are off to save power. The Q mux uses the select bits latched in the read cycle.
- SB/SH: read-modify-write in 2 cycles (SoC spec section 7.3). Reads and SW still take 1 cycle.
- `rsp_rdata = 0` for a write, because after a write cycle the macro Q keeps the old value rather than the data just written (section 6).
- IMEM: the bus has priority over instruction fetch, and IF stalls for 1 cycle. Fetching from the boot ROM is not blocked by the bus.
- The 1 KB boot ROM at 0x0001_0000 is the default reset vector of the core (SoC spec section 7.1). Its content is the UART bootloader (`fw/boot/boot.S`), generated into `boot_rom_init.vh` by `scripts/gen_boot_rom.py` (`make boot-gen`), keeping the format `8'hNN: word = 32'hXXXXXXXX;`. With `gpio_i[0] = 0` it jumps straight to IMEM, with 1 it loads a program over UART (`docs/design/boot_rom_and_loader.md`).

### 4.3 SoC spec section 7 points the RTL follows

All 5 points were decided on 25 Oct and match the RTL. The table below records what to change if a different choice is made later.

| Point | Current RTL | How to change if a different choice is made |
| --- | --- | --- |
| 7.1 Reset vector | Boot ROM 0x0001_0000 (UART bootloader, `gpio_i[0] = 0` jumps to 0x0) | Set `RESET_PC = 0` in the core, the boot ROM can stay |
| 7.2 IMEM, DMEM | 16 KB per region | `SOC_*_BANK_W` |
| 7.3 SB, SH | Read-modify-write | No change needed |
| 7.4 Unmapped address | Returns err | The error slave in `sys_bus` must be changed |
| 7.5 Accelerator | Through `apb_bridge` + `accel_apb`, slot 7 | No change needed |

## 5. In-house verification

```sh
scripts/eda.sh run "make lint-bus"   # Verilator -Wall, 13 configurations, 0 warnings
scripts/eda.sh run "make unit-bus"   # 11 unit test runs
scripts/eda.sh run "make fw-bus"     # core on the real bus, needs the riscv-tests submodule
```

Results on 07 Nov (main `fc60aff` plus the DMA enable and the round-robin test):

| Command | Result |
| --- | --- |
| `make lint-bus` | 0 warnings: `sys_bus` with N_MASTER = 1, 2, 4 and N_MASTER = 4 with IMEM1, `sram_array`, `sram_wrap`, `imem_port` with BANK_W = 0, 2 and the IMEM1 configuration (BANK_W = 0, BASE = 0x8000, BOOT_EN = 0), `apb_bridge`, `boot_rom`, `dma_apb`, `reset_sync` |
| `make unit-bus` | 11/11 PASS, including `tb_dma_apb` and the round-robin check of `tb_sys_bus`. Since 01 Dec there is also `tb_sys_bus` with 4 masters (two-core bus). Since 02 Dec the round-robin order is checked with both 2 and 4 masters (the winner must be the first waiting master after the one accepted last time), and a fixed-priority arbiter FAILS. Since 02 Dec there is also `tb_imem_port` in the IMEM1 configuration. Since 03 Dec there is also `tb_sys_bus` with 4 masters and the IMEM1 slave (`ENABLE_IMEM1 = 1`) |
| `make fw-bus` | 124/124 PASS: `smoke`, `hazard`, `bus`, rv32ui, rv32mi (M0W0 and M1W1), rv32um (M1W1) |
| Yosys `synth` | No warnings, no latches |

Unit tests check:

- `tb_sys_bus`: 2 masters, slaves with wait states and random delays, data and err compared with a reference. Checks rule 1 and rule 3 on both the master and the slave side, and that an unmapped address reaches no slave and gives err in the next cycle.
- `tb_sys_bus` checks the round-robin order (07 Nov): when both masters wait and no request is held at the slave, the master that was just accepted must not win again. Each run checks about 3,500 times. With an injected bug that turns the arbiter into fixed priority (master 0 or master 1 always wins), the test FAILS in both cases.
- `tb_apb_bridge`: slaves with wait states and PSLVERR, disabled slots, partial-word accesses, APB3 protocol (one-hot, SETUP then ACCESS, signals stable while PREADY = 0). Runs a matrix multiplication on the real `accel_apb`.
- `tb_sram_wrap`: word, half, byte read/write against a reference, exactly 1 wait state for SB/SH, read port with lower priority.
- `tb_sys_bus` with `ENABLE_IMEM1 = 1` (03 Dec): adds a model of a fourth slave at `0x0000_8000`, 4 KB. With `ENABLE_IMEM1 = 0` the same addresses must return err like unmapped addresses, and `imem1_req_valid` must never go to 1. Injected bugs that route the IMEM1 window to the error slave, or skip waiting for `imem1_rsp_valid`, FAIL.
- `tb_imem_port`: instruction fetch from IMEM, boot ROM, error addresses interleaved with data-bus writes to IMEM. IMEM1 configuration (`BASE = 0x8000`, `BOOT_EN = 0`, 02 Dec): fetch in the new window is correct, while the old window at 0 and the boot ROM address return an error. An injected bug that ignores `BASE` FAILS.

`tb_core_bus` runs the core from the boot ROM, through `sys_bus` into 8 simulated macros. The `bus.S` test reads INFO, multiplies a matrix with the accelerator, checks the access fault for each kind of bus error, and prints "bus ok" through a fake UART.

22 bugs were injected into a copy of the RTL (remove the pending-request check, remove grant holding, err not gated by valid, remove the DMEM size check, response to the wrong master, error slave responding late, remove the be check, remove `APB_EN`, non-zero rdata on a write, remove the SETUP phase, ignore PREADY, wrong accelerator slot, remove read-modify-write, no byte merge, instruction fetch not yielding to the bus, rdata not gated on a write, Q mux not latched, boot ROM blocked by the bus, combinational if_err, combinational ROM select, wrong ROM content, latch the macro select bit also on a write). The unit tests catch 21 bugs. The last one is logically equivalent because the wrapper does not use Q after a write cycle.

## 6. On the server

- Genus: add `sram_2k_macro.lib` to `read_libs`, and `init_hdl_search_path` includes `rtl/bus` and `rtl/mem` (for the `.vh` files). Do not read `tb/models/sram_2k_macro.v`.
- Xcelium (GLS): use `~/PDK_GPDK45/lib/sram_2k_macro.v` instead of the in-house model.
- Q behavior of the real macro (read from the `.v` model on the server with `scripts/macro_info.sh` on 30 Oct): Q changes only in a read cycle. In a write cycle and when `CEN = 1`, Q keeps the old value. The wrapper does not rely on these two behaviors (a write returns `rsp_rdata = 0`), so it is correct with the real macro. The in-house model turns Q into X on a write, which is stricter than the real macro, so it is kept.
