# Dual-core and boot tests for the S3 tier

Checks that `soc_top` with the second core (`CORE1=1`) behaves correctly: both cores contend for the bus and the spinlocks, boot works, and a wrong image is rejected. Run date: 04 Dec 2026, repo at commit `11d98a1` plus the changes below.

## 1. Test infrastructure

| File | Change |
| --- | --- |
| `fw/common/link_dual.ld` | Same as `link.ld`, plus a `.core1` section in IMEM1 (`0x0000_8000`, 4 KB). The `dual_*.S` tests place core 2 code here |
| `scripts/elf2hex.py` | Option `--imem1 <hex>`: third image for IMEM1, base and size taken from `SOC_IMEM1_*` in `soc_map.vh` |
| `Makefile` | Every `fw/tests/soc/dual_*.S` runs only when `CORE1=1`, is linked with `link_dual.ld`, and gets an extra `<name>.imem1.hex` |
| `scripts/soc_run.sh`, `scripts/gls_soc.sh` | If `<name>.imem1.hex` exists, pass `+imem1=` to `tb_soc` |
| `tb/soc/tb_soc.v` | `+imem1=<hex>` loads directly into the IMEM1 macro (RTL and GLS). Loading when there is no core 2 prints `ERROR` |
| `scripts/gls_paths.py` | Accepts a 9th macro (`u_core1_imem`) and writes `GLS_C1`. Previously the script stopped with an error on a 9-macro netlist |
| `syn/yosys/gls_home.tcl`, `Makefile` | `make gls-soc-home CORE1=1` builds a Yosys netlist with core 2 in `tb/soc/out/gls_home_core1/` |

- Preloading IMEM1 is only a testbench shortcut. On the chip, core 1 must copy the code into IMEM1 over the bus, as `dual_core.S` and `dual_boot` do.
- Tests without `.core1` (such as `dual_core.S`) run as before, with an all-zero `imem1.hex`.

## 2. New tests

### 2.1 `fw/tests/soc/dual_bus.S`: bus contention and spinlocks

1. Core 2 runs from the preloaded IMEM1 as soon as `CORE1_CTRL.RUN = 1`.
2. Both cores write their own 128-word buffer with `sw`, two `sh` or four `sb` in turn, read it back, and read `mtime` (APB) after every word, for 3 passes. The M1W1 build has the DMA copy 128 words at the same time. Checks: no word is wrong, `mtime` never goes backwards, core 2 runs while core 1 runs its own loop, the DMA copy is correct and there is no `ERR`.
3. Both cores take `LOCK1` 40 times each. Inside the critical section, each core writes its id to `OWNER`, waits, checks that `OWNER` is still its own id, and increments a shared counter. The counter must reach 80.
4. Independent locks: core 1 holds `LOCK2`. Core 2 reads `LOCK2` as 1 (busy) and `LOCK3` as 0 (acquired), releases it, then takes `LOCK3` again.

### 2.2 `fw/tests/soc/dual_wdt.S`: reset and restart of core 2

Runs twice, like `sysctrl.S`. Each time core 2 starts at `0x0000_8000` it adds 1 to `START`, then increments `BEAT` continuously.

- Run 1 (pin reset): release core 2, `START = 1`, `BEAT` increases. The watchdog resets (`RST_EN`) exactly while core 2 is writing DMEM.
- Run 2 (`RESET_CAUSE = WDT`):
  - `CORE1_CTRL` returns to 0 and core 2 is held in reset: `BEAT` stays still, `START` is still 1.
  - IMEM1 keeps its content through the reset.
  - `RUN = 1` again: core 2 restarts from the beginning (`START = 2`), it does not resume where it stopped.
  - `RUN = 0` in the middle of core 2's write loop: core 2 stops and the bus keeps serving core 1. `RUN = 1` restarts it (`START = 3`).

### 2.3 `dual_boot` in `make sim-boot CORE1=1`

`tb/boot/dual_hello.S` is loaded over UART by the real bootloader in the boot ROM. The host sends 3 packets:

| Packet | Expected result |
| --- | --- |
| Destination `0x0000_8000` (IMEM1) | Header NAK: IMEM1 is not a bootloader destination |
| Destination `0x0`, jump to `0x0000_8000` | Header NAK: jumps are allowed only inside IMEM0 |
| Destination `0x0`, jump to `0x0` | ACK, the program runs |

The program copies the core 2 code into IMEM1, sets `RUN`, waits for core 2 to answer in the upper half of DMEM, and only then prints `boot ok` and writes `tohost`. A packet with a bad CRC is still checked by the `badcrc` test, which also runs with `CORE1=1`.

## 3. Results

In the container, 3-stage core unless `CORE5=1` is stated:

| Command | Result |
| --- | --- |
| `make lint-soc` and `make lint-soc CORE1=1` | 11/11 OK, 0 warnings |
| `make fw-soc` (`CORE1=0`) | 137 PASS, no `dual_*` run |
| `make fw-soc CORE1=1` | 143 PASS (adds `dual_core`, `dual_bus`, `dual_wdt` at M0W0 and M1W1) |
| `make fw-bus CORE1=1` | 124 PASS |
| `make sim-boot` and `make sim-boot CORE1=1` | 7 and 8 PASS |
| `make fw-soc CORE1=1 CORE5=1 T='dual_core dual_bus dual_wdt sysctrl soc'` | 10 PASS |
| `make sim-boot CORE1=1 CORE5=1 T=dual_boot` | PASS |
| `make gls-soc-home CORE1=1 T='dual_core dual_bus dual_wdt sysctrl soc rv32ui-p-add'` | 6 PASS, `gls_paths.py` finds all 9 macros |
| `make gls-soc-home T='soc rv32ui-p-add'` | 2 PASS, 8 macros as before |
| `scripts/eda.sh check` | 2 PASS, accelerator lint 0 warnings |

Cycle counts (3-stage core, M1W1):

| Test | Cycles | Notes |
| --- | --- | --- |
| `dual_bus` | 24,735 | DMA copies 128 words in 422 busy cycles, at the same time as both cores |
| `dual_wdt` | 3,420 | Counted from the watchdog reset |
| `dual_boot` | jumps into the program at cycle 43,603 | Last packet is 209 bytes |

Gate-level simulation gives the RTL cycle count minus 1, like the other tests (`docs/implementation/gate_level_simulation.md`).

## 4. Fault injection

Each fault changes one RTL line in a copy, rebuilds the M1W1 `tb_soc` with `CORE1=1`, and reruns the tests. The script is `tb/soc/out/dbg/mut.sh` (not committed).

| Injected fault | `dual_core` | `dual_bus` | `dual_wdt` | `dual_boot` |
| --- | --- | --- | --- | --- |
| `c1_run_latch`: `RUN = 0` cannot hold core 2 back | PASS | PASS | **FAIL test 14** | |
| `c1_no_run`: core 2 runs right after reset without waiting for `RUN` | **FAIL test 5** | **FAIL test 1** | **FAIL test 2** | |
| `lock_no_take`: reading `LOCKn` does not take the lock | **FAIL test 11** | **FAIL test 9** | PASS | |
| `imem1_no_write`: drop every IMEM1 write from the bus | **FAIL test 1** | PASS | PASS | **FAIL** (timeout) |

- Every fault is caught by at least one test.
- Only `dual_wdt` catches `c1_run_latch`. This is why the mid-run stop of core 2 is needed.
- `dual_bus` and `dual_wdt` do not catch `imem1_no_write` because the testbench preloads IMEM1. The IMEM1 write path is checked by `dual_core` and `dual_boot`.

## 5. Two-core layout D9 (140 MHz)

Update of 23 Dec: D9 is signed off at 140 MHz with SI: setup +0.052 ns, hold +0.001 ns, Pegasus DRC 0, antenna 0, LVS MATCH, GLS 96/96, LEC 6600/6600 with 0 abort. Reports are in `appendix/signoff_d9_140/`. The submitted design stays the one-core `s63eco3`, and the one-core update is `s63g`.

The numbers below are the earlier status of 19 Dec, 12:00: RTL passes, layout not signed off. Run `d9_1ef79b1_89a067c6_g6.3_s7.142857_1218_205408` (Genus 6.3 ns, 9 SRAM macros), before ECO, target 140 MHz. Numbers reported by Hồ Thiện Nhân; the tool reports of this run are not in the repository.

| Item | Result |
| --- | --- |
| RTL regression, `fw-soc` | 20/20, 180/180 |
| `dual_work`, RTL simulation, same clock | 335,680 cycles on one core, 184,225 on two (1.82x) |
| Genus netlist | 6,589 flip-flops, 206 clock gates |
| Setup / hold / recovery / removal (ns) | +0.447 / **-0.201** / +3.931 / +0.025 |
| Timing violations, DRV violations, unconstrained endpoints | 100, 175, 972 |
| Pegasus | DRC 69, antenna 37, LVS MATCH |
| Density | 80.3% |
| GLS with SDF, 100 MHz, max and min | 96/96, 96/96 (not a 140 MHz sign-off) |
| LEC | Genus netlist vs layout PASS; RTL vs Genus netlist 0 non-equivalent, 187 aborts |

## 6. Remaining

- GLS on the 9-macro Genus netlist on the server (completed 09 Dec): `CORE1=1` netlist, `CORE1=1 bash scripts/gls_soc.sh` with a relative `OUT`, 85/85 PASS including the 6 `dual_*` tests (`appendix/gls_soc_v2/core1/`, `docs/implementation/timing_results.md` section 10.6).
- `HART_ID` is not implemented (decided 12 Dec, RTL frozen at `31de447`). The tests tell the two cores apart by `RESET_PC`.
- There is no C test for core 2 yet (`link_core1.ld`). The `+imem1` infrastructure is enough to add one.
