# Evaluation of the 3 extension blocks `EXTRA=1` (07 Dec to 10 Dec, server)

The three blocks are `ipc_fifo_apb`, `sha256_apb` and `pmu_apb`. The analysis is in `docs/evaluation/evaluation.md` section 3.1.

| File | Content | Source file on the server |
| --- | --- | --- |
| `genus_gls_power_runs.txt` | Summary of the queued runs (07 Dec and 08 Dec): Genus `soc_top` off and on, period sweep, each block alone, `SHA_ROUND_CYCLES=2` (`rc2`), GLS and CoreMark and Dhrystone power, exit code of each job | `queue_logs/KETQUA_ALL.txt` |
| `gls_extra_on_79.txt` | `gls_soc.sh` on the `EXTRA=1` netlist, 79/79 PASS | `syn/out_glsx_on/summary.txt` |
| `gls_extra_on_saif3.txt` | GLS of the 3 tests `ipc_fifo`, `pmu`, `sha256` with SAIF dumping, 3/3 PASS | `syn/out_glsx_on/gls_pwr/summary.txt` |
| `power_extra_on_tests.md` | `soc_top` power of the 3 tests above, from SAIF | `syn/out_glsx_on/power/summary.md` |
| `block_power_hier.txt` | Lines of the 3 blocks in the hierarchical power reports of the 3 tests above (08 Dec, file created 09 Dec) | `extra_block_power.txt` |
| `genus_area_runs.txt` | `git reflog` of `~/extra_eval`, then the `soc_top` line and the lines of the 3 blocks (if any) in `area.rpt` of each `syn/out_*`. Areas in µm², macros included. Columns: instance, module, cell count, cell area, net area, total area | `extra_area.txt` in the `nhan_1112.tgz` package (11 Dec), with the PWR-02 `_ctrl` part removed as it is not part of this evaluation |
| `lec_extra_on/` | Conformal LEC of RTL `main` with `EXTRA=1` against the `out_soc_extra_on` netlist (run by Phúc, files dated 10 Dec): `lec_verification.rpt` (compare point table), `lec_noneq.rpt`, `lec_abort.rpt`, `lec_unmapped.rpt` | `lec_extra/` in the `nhan_1112.tgz` package |

Run conditions:

- Netlist `~/extra_eval/syn/out_soc_extra_on/soc_top_netlist.v` (Genus 4.8 ns, 1 core, `EXTRA=1`), not in the repository. The off version is `out_soc_extra_off`.
- GLS hex files built from `b3f4b25` with `EXTRA=1`.
- `gls_soc.sh` runs zero delay. `power_soc.sh` uses Genus, slow corner, 10 ns clock, activity from the GLS SAIF.
- `block_power_hier.txt` keeps the original units: power in W. The second column is the % of cells in `soc_top`, not the % of power. Columns in order: cell count, % cells, leakage, internal, switching, total, level, instance.
- Runs with the `_hvt` suffix are invalid (`hvt_cells=0`) and are not used.
- `PWR02` in `genus_gls_power_runs.txt` has no result (`pwr02_gls` exited with `rc=1`, `summary.txt` missing) and is not used.

RTL source of the netlists:

- Commit at synthesis time. According to the reflog (top of `genus_area_runs.txt`), `~/extra_eval` was cloned on 07 Dec 12:56:45 (+0700) at `4a28461`. One second later it switched to branch `extra-features` at `d7044c2`. It only moved to `b3f4b25` on 08 Dec 14:59:05. The queued Genus runs finished between 07 Dec 13:12:41 (`genus_extra_on`) and 08 Dec 00:01:15 (`g_repeat_on`) (`genus_gls_power_runs.txt`). The queue log has no time zone, but whether read as +0700 or UTC, all these times fall between the two checkouts. So these netlists, including `out_soc_extra_on` and `out_soc_extra_off`, were synthesized from `d7044c2`. The reflog does not show whether there were uncommitted changes.
- Exception: `out_c1_ipcpmu_6667` (2 cores, IPC and PMU only) is not in the queue log, so its time and commit are unknown.
- LEC (`lec_extra_on/`). Phúc ran Conformal to compare RTL `main` (with `fbf81ab`) with `EXTRA=1` against the `out_soc_extra_on` netlist. The commit and netlist path were recorded by the person who ran it and are not in the reports. Result: 5,193 Equivalent (71 PO, 5,114 DFF, 8 BBOX), 0 Non-equivalent, 119 Abort, all DFFs. Of these, 69 Aborts are in `u_core/g_md.u_muldiv` and 50 in `u_apb` (counted in `lec_abort.rpt`). `sha256_apb`, `ipc_fifo_apb` and `pmu_apb` have no point in `lec_noneq.rpt` or `lec_abort.rpt`. Aborts in the multiplier/divider and `u_apb` also occur in the V2-12 single-core LEC (`appendix/lec_soc/v2_12/`, 69 and 46).
- Conclusion: the `out_soc_extra_on` netlist is equivalent to the frozen RTL with `EXTRA=1`, except for 119 Abort points that are not proven. The GLS 79/79, the 3 SAIF tests and the power numbers on this netlist therefore apply to the frozen RTL. The off version `out_soc_extra_off` has not been through LEC. `git diff d7044c2 fbf81ab -- rtl/` only differs in comments in `rtl/bus/soc_top.v`, `rtl/periph/irqc_apb.v` and in where `rnd_q` is declared in `sha256_apb.v` (this block is absent when `EXTRA=0`).
