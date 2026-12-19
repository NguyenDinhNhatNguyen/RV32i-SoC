# Tempus on the V2-09 `_ctrl` layout (09 Dec, Phát)

Nguyên's layout of 04 Dec (`pnr/run_soc_ctrl`, 420 × 420.7 µm core, netlist of 02 Dec from tag `v1-signoff`). Tempus 4 views (`VIEWS=cross`), `soc_6p667.sdc` is `soc.sdc` with `SOC_PERIOD 6.667`. Run in a separate clone at commit `31de447`. The analysis is in `docs/implementation/timing_results.md` section 10.3.

| Directory | Setup / hold uncertainty (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0.15 / 0.08 (SDC) | -0.053 | +0.013 | +4.110 | +0.099 |
| `unc` | 0.05 / 0.03 (`UNC_SETUP`, `UNC_HOLD`) | +0.047 | +0.063 | +4.210 | +0.149 |
