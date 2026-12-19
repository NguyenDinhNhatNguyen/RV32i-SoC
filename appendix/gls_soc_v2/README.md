# Zero-delay GLS on the V2 netlist (09 Dec, Phát)

`bash scripts/gls_soc.sh` on the server (Xcelium), memory images built at home on commit `31de447`. Each directory has `summary.txt` (the PASS line of each test) and `gls_paths.log` (macro paths). The analysis is in `docs/implementation/timing_results.md` section 10.6.

| Directory | Netlist | Result |
| --- | --- | --- |
| `c3` | V2-12 single core (`appendix/synth_soc_v2_12/`) | 79/79 PASS |
| `core1` | Phúc's dual core `CORE1=1` (9 macros), run with `CORE1=1` | 85/85 PASS, including 6 `dual_*` tests |
