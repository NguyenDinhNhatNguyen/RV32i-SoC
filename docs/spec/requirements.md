# Course requirements (CE434 Final Project) and where they are met

Source: CE434 Final Project course slides (16 Oct 2026).

The report PDF is due through Courses on 20 Dec 2026.

| Requirement | Where it is met |
| --- | --- |
| Mandatory architecture: RV32I core, SRAM hard macro, accelerator (Lab 2 + wrapper), interconnect, Timer, UART, GPIO | `rtl/core`, `rtl/mem`, `rtl/accel`, `rtl/bus`, `rtl/periph` |
| Cadence GPDK 45nm process, minimum frequency 50 MHz | `pnr/scripts/config.tcl`, `syn/constraints/*.sdc` (default 20 ns). V1: 100 MHz fixed on 18 Nov, Genus and Innovus 9 ns, Tempus 10 ns (`docs/implementation/timing_results.md` sections 5, 6). Submitted layout `s63eco3`: Genus 6.3 ns, sign-off at 6.667 ns, 150 MHz (section 10.10) |
| RTL design and functional verification | `tb/`, `fw/`, riscv-tests |
| Design constraints | `syn/constraints/` |
| Synthesis, gate-level optimisation, report | `syn/scripts/`, `appendix/syn*/` |
| Gate-level checks: timing, equivalence, function | STA (`sta/`), LEC (`lec/`), GLS (`tb/`) |
| Physical design, report | `pnr/scripts/`, `appendix/pnr*/` |
| Signoff: timing, equivalence, function, design rules, connectivity, electrical errors | Tempus, post-layout LEC, GLS with SDF, DRC/LVS/antenna, IR drop/EM |
| Result evaluation, comparison with similar designs | PPA table, comparison with PicoRV32/Ibex/SERV |
| CLEAN design, meets function and frequency | V1: milestone M3 Signoff clean, 03 Dec. Submitted layout `s63eco3` (17 Dec): setup +0.022 ns, hold +0.019 ns at 150 MHz, Pegasus DRC 0, antenna 0, LVS MATCH, GLS with SDF 82/82 at both corners (`docs/evaluation/ppa_results.md` section 0) |
| Report: every step, results, optimisation, conclusion, scripts/reports/logs in the appendix | `appendix/<step>/` |

Bonus options chosen: PPA optimisation (F_max, CPI, per-testcase power, EPI, area, GE, density), core extensions (interrupts, RV32IM, branch prediction), an interrupt-driven accelerator, SPI/PWM peripherals (I2C in tier 2), DMA (tier 2).
Two-core option (`CORE1=1`): RTL and simulation done, layout D9 passes the sign-off checks at 140 MHz (see `../verification/dual_core_tests.md` section 5). Not done: security.
