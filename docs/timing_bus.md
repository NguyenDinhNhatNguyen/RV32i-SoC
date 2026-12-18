# System bus timing diagrams

Follows `docs/spec/core.md` section 5.1, rule 7. Each column is one clock cycle. Signals change just after the rising edge and are sampled at the rising edge at the end of the cycle. An empty cell means "don't care".

A request is accepted in the cycle where `req_valid = 1` and `req_ready = 1` (marked **accept**).

The bus timing is the same in V1 and in the submitted V2. V2 only adds APB slots, interrupt sources, the watchdog reset and `BOOT_LOCK` (`docs/report/soc.md` section Y.14.1).

## 1. Back-to-back SRAM reads (one load per cycle)

| Cycle | t0 | t1 | t2 | t3 |
| --- | --- | --- | --- | --- |
| req_valid | 1 | 1 | 0 | 0 |
| addr | A0 | A1 | | |
| we | 0 | 0 | | |
| req_ready | 1 (**accept**) | 1 (**accept**) | 1 | 1 |
| Macro CEN | 0 | 0 | 1 | 1 |
| rsp_valid | 0 | 1 | 1 | 0 |
| rdata | | M[A0] | M[A1] | |

- The macro reads synchronously, so the data is ready in the next cycle. This matches the rule "rsp_valid comes at the earliest in the next cycle".
- At t1, request A1 is accepted in the same cycle as the response to A0 (rule 3). No cycle is lost.

## 2. Full-word SRAM write (SW)

| Cycle | t0 | t1 |
| --- | --- | --- |
| req_valid | 1 | 0 |
| we, be | 1, 1111 | |
| req_ready | 1 (**accept**) | 1 |
| CEN, WEN | 0, 0 | 1, 1 |
| rsp_valid | 0 | 1 |
| rdata | | 0 |

- V2: when `BOOT_LOCK = 1`, a write to IMEM from the data bus is dropped. `soc_top` masks `we`, so the macro does a read of the same word instead. The response still comes in the next cycle and no bus error is raised (`rtl/bus/soc_top.v`, `req_we (s_we & ~boot_lock)`).

## 3. Byte or halfword write to SRAM (SB, SH): read, modify, write

| Cycle | t0 | t1 | t2 |
| --- | --- | --- | --- |
| req_valid | 1 | 1 (held) | 0 |
| we, be | 1, 0010 | 1, 0010 | |
| req_ready | 0 (wait) | 1 (**accept**) | 1 |
| CEN, WEN | 0, 1 (read old word) | 0, 0 (write merged word) | 1, 1 |
| Macro D | | {Q[31:16], wdata[15:8], Q[7:0]} | |
| rsp_valid | 0 | 0 | 1 |

- The macro has no byte write enable (`docs/spec/soc_spec.md` section 7.3). Cycle t0 reads the old word with `req_ready = 0`.
- The master holds the request during the wait state (rule 1), so t1 still has `addr`, `be` and `wdata` to merge with Q.
- A byte or halfword store takes exactly 1 extra cycle. Reads and SW are unchanged.

## 4. Peripheral read through the APB bridge with a wait state

| Cycle | t0 | t1 | t2 | t3 | t4 |
| --- | --- | --- | --- | --- | --- |
| req_valid | 1 | 0 | 0 | 0 | 0 |
| req_ready | 1 (**accept**) | 0 | 0 | 0 | 1 |
| PSEL | 0 | 1 | 1 | 1 | 0 |
| PENABLE | 0 | 0 (SETUP) | 1 (ACCESS) | 1 | 0 |
| PREADY | | | 0 (wait) | 1 | |
| PRDATA | | | | D | |
| rsp_valid | 0 | 0 | 0 | 0 | 1 |
| rdata | | | | | D |

- Without a wait state at the slave, the response comes at t3, so one APB access takes 3 cycles.
- The bridge keeps `req_ready = 1` when idle, including the cycle with `rsp_valid` (t4), so the master can issue the next request right away.
- PSEL, PENABLE, PADDR, PWDATA and the response all come from flops.

## 5. Error: unmapped address or APB access that is not a full word

| Cycle | t0 | t1 |
| --- | --- | --- |
| req_valid | 1 | 0 |
| addr | 0x5000_0000 | |
| req_ready | 1 (**accept**) | 1 |
| valid to the real slave | 0 | 0 |
| rsp_valid | 0 | 1 |
| err | 0 | 1 |
| rdata | | 0 |

- The error slave in `sys_bus` (unmapped address) or in `apb_bridge` (disabled slot, `be != 1111`) answers in the next cycle and starts no transaction at a real slave.
- `err` is 1 only together with `rsp_valid`. The core turns it into a load or store access fault (mcause 5 or 7, mtval = address).

## 6. Instruction fetch while the data bus uses IMEM

| Cycle | t0 | t1 | t2 |
| --- | --- | --- | --- |
| if_req, if_addr | 1, P | 1, P | 1, P+4 |
| req_valid to IMEM | 1 (load from IMEM) | 0 | 0 |
| if_gnt | 0 | 1 | 1 |
| IMEM macro reads | load address | P | P+4 |
| if_rdata | | | M[P] |

- The bus has priority. IF loses 1 cycle (2 cycles for SB or SH to IMEM). The core repeats the same address while `if_gnt = 0`.
- Fetches from the boot ROM or from a faulting address are not blocked by the bus (`if_gnt = 1`).
