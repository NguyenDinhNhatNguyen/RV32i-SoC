# Summary of the 3-stage and 5-stage core comparison (V2)

Run with `scripts/server_v2_batch.sh` on the server (an internal script, removed from the public repository), RTL commit 52adfcc, Genus on `soc_top`.
Each `summary_all_batch*.md` file is the `summary_all.md` of one batch.

| File | Period (ns) | Variants |
| --- | --- | --- |
| summary_all_batch1.md | 6.667 and 5.5 | core3, core5, core5_lfwd0, core5_ovl1 |
| summary_all_batch2.md | 5, 4.5 and 4.2 | core3, core5, core5_lfwd0 |
| summary_all_batch3.md | 4 and 3.8 | core5, core5_lfwd0 |

Full reports of four runs, each directory has `area.rpt`, `power.rpt`, `timing_paths.rpt`:

| Directory | Batch | Period (ns) |
| --- | --- | --- |
| core3_p4.5 | 2 | 4.5 |
| core5_p4.5 | 2 | 4.5 |
| core5_p4 | 3 | 4 |
| core5_lfwd0_p4 | 3 | 4 |

Minimum period = period + slip (negative WNS). The analysis is in `docs/implementation/timing_results.md` section 8.

The Genus `power.rpt` does not load a SAIF, so it is only used for relative comparison between variants.

Note: the "Defines" item of batches 1 and 2 prints the whole `puts` line because of a grep bug in the old script.
The WNS and area numbers are not affected. Batch 3 is correct.
