# New V2 address map and registers

Drafted on 30 Nov. Sections 5 and 6 were frozen on 01 Dec (memory, IMEM1, Timer of core 2, macro names). Every block was frozen with the V2 RTL at `31de447` (08 Dec), and no item is still **TBD**. The V1 version is kept unchanged in `soc_spec.md`. Levels S1, S2, S3 are the V2 feature tiers.

## 1. New APB slots

V1 decodes region `0x2` with `addr[15:12]`, the slot equals that number, and only 0 to 6 are accepted. Slot 7 is the accelerator and slot 8 is the DMA (`rtl/bus/soc_map.vh`, `rtl/bus/apb_bridge.v`). Therefore new addresses from `0x2000_7000` must be mapped separately to slots from 9.

| Address | Block | APB slot | Level |
| --- | --- | --- | --- |
| `0x2000_7000` | SYSCTRL | 9 | S2 |
| `0x2000_8000` | CRC32 | 10 | S2 |
| `0x2000_9000` | Spinlock, mailbox (`smp_apb`, only when `ENABLE_CORE1 = 1`) | 11 | S3 |
| `0x2000_A000` | Message queue `ipc_fifo_apb` (`SOC_HAS_IPC_FIFO = 1`) | 12 | Extension (`EXTRA=1`) |
| `0x2000_B000` | SHA-256 accelerator `sha256_apb` (`SOC_HAS_SHA256 = 1`) | 13 | Extension (`EXTRA=1`) |
| `0x2000_C000` | Enable-flop management and WFI counting `pmu_apb` (`SOC_HAS_PMU = 1`) | 14 | Extension (`EXTRA=1`; `SOC_APB_N = 12` by default, `15` when `EXTRA = 1`) |

- `SOC_APB_N` is increased only up to the number of slots that already have RTL. For a slot without RTL, the `APB_EN` bit is 0 and the bridge returns an error like an unmapped address.
- `fw/tests/bus/bus.S` and `fw/tests/soc/crc_irq.S` changed the slot-less address from `0x2000_7000` to `0x2000_F000`.

## 2. Interrupts

| IRQC bit | Source | Notes |
| --- | --- | --- |
| 0, 1, 4 | UART, accelerator, DMA | As in V1 |
| 2 | GPIO | Reserved since V1, connected later |
| 3 | SPI | Reserved since V1, connected later |
| 5 | Watchdog | Connected 04 Dec: `SOC_IRQ_WDT`, 0 when `ENABLE_SYSCTRL = 0` (section 3) |
| 6 | Mailbox 1 (core 2 sends to core 1) | Connected 04 Dec: `SOC_IRQ_MBOX`, `SOC_IRQ_N = 7` by default, 0 when there is no core 2 (section 8) |
| 7 | IPC FIFO (`ipc_fifo_apb`) | Optional `EXTRA = 1` (`SOC_HAS_IPC_FIFO = 1`): `SOC_IRQ_IPC_FIFO`, slot 12 (`0x2000_A000`, section 9) |
| 8 | SHA-256 (`sha256_apb`) | Optional `EXTRA = 1` (`SOC_HAS_SHA256 = 1`): `SOC_IRQ_SHA256`, slot 13 (`0x2000_B000`); `SOC_IRQ_N = 7` by default, `9` when `EXTRA = 1` (section 9) |

Per-core interrupts at level S3 (a separate `ENABLE`, mailbox) were **TBD** (frozen 04 Dec, section 8: IRQC is not duplicated. Core 2 has its own timer and software interrupts in the Timer, and the external interrupt of core 2 comes directly from mailbox 0. Peripheral interrupts still go only to core 1).

## 3. SYSCTRL

Frozen 01 Dec. Registers in `periph.md` section 12, RTL `rtl/periph/sysctrl_apb.v`, parameter `ENABLE_SYSCTRL` (default 1, `0` to turn it off). The free address used in the bus error tests changed from `0x2000_7000` to `0x2000_F000` (`bus.S`, `crc_irq.S`).

| Register | Offset | Decision |
| --- | --- | --- |
| `SOC_ID` | 0x00 | `0x0036_0200`, read-only |
| `RESET_CAUSE` | 0x04 | bit0 PIN, bit1 WDT, write 1 to clear. The flop uses a reset from the `rst_n` pin only, so a watchdog reset does not clear it |
| `BOOT_LOCK` | 0x08 | bit0, write 1 to set, held until reset. Resets to 0, so it does not block `tohost` and `fence_i` of riscv-tests. When set, IMEM writes are dropped (no bus error). It also locks IMEM1 when present |
| `WDT_CTRL`, `WDT_LOAD`, `WDT_KICK`, `WDT_COUNT`, `WDT_STATUS` | 0x0C to 0x1C | Two-stage watchdog, kick key `0x5A5A_A5A5`. Reset is ANDed with `rst_n` at the input of `reset_sync` |
| `CORE1_CTRL` | 0x20 | bit0 RUN, reset 0 keeps core 2 idle (level S3) |

The watchdog interrupt (IRQC bit 5) was connected on 04 Dec (`wdt_irq.S`; after mailbox 1 was added the same day, `SOC_IRQ_N = 7` by default and `9` when `EXTRA = 1`, and `soc.S` checks against `SOC_IRQ_N`. `tb_sysctrl_apb` adds 4 corner cases: `WDT_LOAD = 0` takes 1 cycle per stage, a kick in the same cycle as reaching 0 makes the kick win and does not clear `TIMEOUT`, a set in the same cycle as a W1C makes the set win, and a new `WDT_LOAD` takes effect only at the next reload).

## 4. CRC32

Register details are in `periph.md` section 11. CRC-32 as in zlib (reflected polynomial `0xEDB88320`), the same kind as the bootloader (`fw/boot/boot.S`).

## 5. Memory (level S3)

| Region | Size | Number of `sram_2k_macro` macros | Address |
| --- | --- | --- | --- |
| IMEM0 (core 1) | 16 KB | 4 | `0x0000_0000`, as in V1 |
| IMEM1 (core 2) | 4 KB | 1 | `0x0000_8000` to `0x0000_8FFF` |
| DMEM, 2 banks split in half by `addr[13]` | 16 KB | 4 | Bank 0 `0x1000_0000` to `0x1000_1FFF`, bank 1 `0x1000_2000` to `0x1000_3FFF` |

Known constraints: the boot ROM is at `0x0001_0000`, IMEM is at most 64 KB so as not to overlap the boot ROM (`rtl/bus/soc_map.vh`), and `fw/common/link.ld` must match.

## 6. Decisions (01 Dec)

1. **IMEM1 at `0x0000_8000`, 4 KB.** In region `0x0`, `addr[16] = 0` and `addr[15] = 1` select IMEM1. The range `0x0000_4000` to `0x0000_7FFF` still returns an error, to leave room for IMEM0 to grow. Core 1 can write IMEM1 through the data bus to load the program of core 2, like the bootloader loads IMEM0. Core 2 only fetches instructions from IMEM1, the reset vector of core 2 is `0x0000_8000`, and core 2 stays idle until `CORE1_CTRL.RUN = 1`. `BOOT_LOCK` also locks IMEM1.
2. **DMEM split in half by `addr[13]`, not interleaved.** `sram_array` already selects the macro by word index `[11:10]` (the high bits), so splitting in half only groups 2 pairs of macros: no change is needed to `sram_array`, the `tohost` capture logic of `tb_soc`, `scripts/gls_paths.py` or the way LEC connects the macros. Each core keeps its stack and data in its own half. Dhrystone on core 1 uses about 12 KB so it goes through both halves, and the two cores contend only when core 2 also uses the upper half.
3. **`mtimecmp` and `msip` of core 2 are in the Timer (slot 0).** Added `0x14` `MTIMECMP1_LO`, `0x18` `MTIMECMP1_HI` (reset `0xFFFFFFFF` as for core 1), `0x1C` `MSIP1`, sharing `mtime`. Slot 12 (`0x2000_A000`) of section 1 as first planned was dropped.
4. **Macro names.** Keep the names of the 8 existing macros: IMEM0 is `u_imem.u_sram.u_arr.g_multi.g_bank[0..3].u_mac`, DMEM is `u_dmem.u_arr.g_multi.g_bank[0..3].u_mac`, so floorplan, `gls_paths.py` and LEC are unchanged. IMEM1 is named `u_core1_imem`, and with 1 macro it is `u_core1_imem.u_sram.u_arr.g_one.u_mac`. The name `u_imem1` is not used, because `pnr/scripts/soc_floorplan.tcl` filters macros with `*u_imem*` and would wrongly put the 9th macro in the IMEM row (5 macros × 80 µm nearly fill the 420 µm core). This macro is placed separately.

## 7. Bus approach for two cores

Proposed 01 Dec, done in two steps to be ready for the S3 mid-check on 05 Dec:

1. **Step 1: reuse `sys_bus` with `N_MASTER = 4`** (core 1, core 2, DMA, one unused port). `sys_bus` already has a round-robin arbiter for 1, 2, 4 masters. On 01 Dec `tb_sys_bus` ran at `N_MASTER = 4` and PASSED 12,000 requests (read, write, address error, APB error). The testbench does not yet check the round-robin order with more than 2 masters. What is added to `sys_bus` is the IMEM1 slave for the write path of core 1. The bus has only 1 request waiting for a response, so the two cores access it interleaved, not in parallel.
2. **Step 2, only if step 1 has passed the mid-check: a crossbar** that lets the two DMEM banks serve two masters at the same time. Step 1 remains the fallback if the crossbar is not ready in time.
### 7.1 Concrete work for step 1 (from code reading on 02 Dec)

All changes sit behind the parameter `ENABLE_CORE1` (default 0), so V1 and levels S1, S2 are unchanged. Core 2 uses the same kind of core as core 1: in the default build both are `rv32_core` (3-stage), and with `CORE5=1` both are `rv32_core5`. The two cores have the same ports and the same parameter `RESET_PC`, so core 2 only needs to be placed in the same `` `ifdef CORE5 `` block as core 1 (fixed 03 Dec, because the 3-stage core is favored, `docs/implementation/timing_results.md` section 8).

| File | Change |
| --- | --- |
| `rtl/bus/soc_map.vh` | `SOC_IMEM1_BASE` `0x0000_8000`, `SOC_IMEM1_SIZE` 4096, `SOC_DMEM_HALF` `0x1000_2000` (the upper half of DMEM for core 2). Done 04 Dec, adding `SOC_IMEM1_BANK_W` 0 and `SOC_ENABLE_CORE1_DEFAULT` (default 0) |
| `rtl/mem/imem_port.v` | Parameter `BASE` (default 0) to compare the fetch address with `BASE` instead of 0, and `BOOT_EN` (default 1) so that IMEM1 has no boot ROM. IMEM1 is `imem_port #(.BANK_W(0), .BASE(32'h8000), .BOOT_EN(0))` named `u_core1_imem`. Done 02 Dec: the boot ROM and the ROM select flop are in the block `g_boot`, so the netlist name changes to `u_imem/g_boot.*` |
| `rtl/bus/sys_bus.v` | New slave `imem1_*`, selected when region `0x0`, `addr[15] = 1` and the address is below `0x0000_9000`, only when the parameter `ENABLE_IMEM1 = 1`. Nothing changes when it is 0. Done 03 Dec: `soc_top` temporarily connects the 4 `imem1_*` ports in the off state, and `tb_sys_bus` has a 4-master configuration with IMEM1 |
| `rtl/bus/soc_top.v` | `ENABLE_CORE1`: adds `u_core1` (`rv32_core` or `rv32_core5` according to `CORE5`) with `RESET_PC = 32'h0000_8000`, fetching from `u_core1_imem`, with its data port as master 2 of `sys_bus` (`N_MASTER = 4`: 0 core 1, 1 DMA, 2 core 2, 3 unused). Core 2 is held in reset while `CORE1_CTRL.RUN = 0`: the reset of core 2 is `rst_n_sync` ANDed with `RUN`, and `RUN` comes from a flop so the reset is released synchronously, with Tempus checking recovery/removal like the other reset paths. Done 04 Dec: the reset of core 2 is the flop `c1_rst_n_q` (reset by `rst_n_sync`, loaded with `core1_run`), `BOOT_LOCK` also blocks the IMEM1 write path, and core 2 has no interrupt yet. Enabled with `CORE1=1` in the Makefile and `synth_soc.tcl`, and Genus then needs 9 macros (`N_MACRO` is derived automatically) |
| `rtl/core/rv32_csr.v`, `rtl/core5/rv32_core5.v` | Parameter `HART_ID` (default 0) for `mhartid`. Currently `mhartid` always reads 0 |
| `rtl/periph/timer_apb.v`, IRQC | `MTIMECMP1`, `MSIP1` at `0x14` to `0x1C`, a separate interrupt for core 2. The Timer part was done 04 Dec: parameter `N_HART`, and `soc_top` connects `irq_timer1`, `irq_software1` to core 2. The per-core external interrupt part was frozen 04 Dec (section 8) |
| `fw/common/link_core1.ld` | Core 2 program: `.text` in IMEM1 `0x0000_8000`, data and stack in the upper half of DMEM. The `link.ld` of core 1 is unchanged for the single-core benchmark. Two-core programs use a separate linker script for core 1 with the lower half of DMEM. Done 02 Dec |
| `tb/soc/tb_soc.v` | Loads the IMEM1 image (`+imem1=`) and the path of the 9th macro for GLS. Done 04 Dec: `elf2hex.py --imem1`, `link_dual.ld` (section `.core1` in IMEM1), `gls_paths.py` writes `GLS_C1`. The two-core tests are in `docs/verification/dual_core_tests.md` |

No DMEM change is needed in step 1: `sys_bus` has only 1 request waiting for a response, so splitting the banks has no effect yet. The split in half by `addr[13]` is done only when there is a crossbar.

Mid-check of S3 on 05 Dec:

1. `tb_sys_bus` with 4 masters PASSES, including a check of the round-robin order (present since 02 Dec).
2. Unit test of `imem_port` with `BASE = 0x8000`, `BOOT_EN = 0`: a fetch inside IMEM1 is correct, outside the range it returns an error, and the write path from the bus is correct (done 02 Dec, `make unit-bus`).
3. A two-core program on `tb_soc`: core 1 copies a program into IMEM1 through the bus and writes `CORE1_CTRL.RUN = 1`, core 2 writes a value into the upper half of DMEM, and core 1 reads it and then writes `tohost`. Done 04 Dec: `fw/tests/soc/dual_core.S` (`make fw-soc CORE1=1`), PASS at M0W0, M1W1 with both the 3-stage core and `CORE5=1`. It adds a two-way handshake and a check that `BOOT_LOCK` blocks IMEM1. An injected fault where core 2 does not leave reset gives FAIL at test 5, and `BOOT_LOCK` not blocking IMEM1 gives FAIL at test 7.
4. `fw-soc`, `fw-bus`, `isa-core` with `ENABLE_CORE1 = 0` keep the same PASS count (done 04 Dec: fw-soc 135, fw-bus 124, lint-all 0 warnings with both `CORE1=0` and `CORE1=1`).

Dependency: `CORE1_CTRL` is in SYSCTRL (pushed 04 Dec). Without `HART_ID`, core 2 still runs and the two cores are distinguished by `RESET_PC`.

## 8. Spinlock, mailbox and per-core interrupts (frozen 04 Dec)

Registers are in `periph.md` section 13.

| Part | Decision | RTL |
| --- | --- | --- |
| Spinlock | 8 locks `LOCK0..7` at `0x2000_9000`. A read tries to take the lock (returns 0 when taken), and writing 0 releases it. Atomic because `sys_bus` has only 1 request waiting | `rtl/periph/smp_apb.v`, slot 11 |
| Mailbox | `MBOX0` (core 1 sends to core 2), `MBOX1` (core 2 sends to core 1), `MBOX_STATUS`, `MBOX_IRQ_EN`. A write makes it full, and a read makes it empty | Same block |
| Per-core interrupts | IRQC is not duplicated. Core 2: timer and software through `MTIMECMP1`, `MSIP1` (section 6), external interrupt from mailbox 0. Core 1: adds IRQC bit 6 for mailbox 1. Every peripheral interrupt still goes only to core 1 | `timer_apb` (`N_HART`), `soc_top`, `soc_map.vh` (`SOC_IRQ_MBOX`, `SOC_IRQ_N = 7`) |

Every part is behind `ENABLE_CORE1` or has a default that keeps V1 unchanged: with `CORE1=0`, slot 11 returns an error like an unmapped address, and IRQC bit 6 is 0.

`HART_ID` is not implemented: it would require changing `rtl/core/rv32_core.v`, which the repo rules currently forbid. Core 2 still runs, and the two cores are distinguished by `RESET_PC`.

## 9. Optional extension peripherals (off by default: `SOC_APB_N = 12`, `SOC_IRQ_N = 7`; enabled by `EXTRA=1` or each `SOC_HAS_*=1`)

| Address | Block | APB slot | IRQC bit | Enable flag | Notes |
| --- | --- | --- | --- | --- | --- |
| `0x2000_A000` | `ipc_fifo_apb` | 12 | 7 (`SOC_IRQ_IPC_FIFO`) | `SOC_HAS_IPC_FIFO` | 4 × 32-bit message queue with a threshold interrupt, complementing the 1-word mailbox of `smp_apb` |
| `0x2000_B000` | `sha256_apb` | 13 | 8 (`SOC_IRQ_SHA256`) | `SOC_HAS_SHA256` | SHA-256 hash accelerator for 1 block of 512 bits (1 round/cycle, 64 rounds) for Secure Boot in the Boot ROM |
| `0x2000_C000` | `pmu_apb` | 14 | — | `SOC_HAS_PMU` | Enable-flop management for the new peripherals (`PERIPH_EN`) and counting of `WFI` sleep cycles (`SLEEP_CNT`) |
