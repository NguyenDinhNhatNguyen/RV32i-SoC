# Tempus trial of the post-CTS uncertainty (03 Dec, Phát)

150 MHz layout of the 3-stage core (V2-09, `pnr/out_soc_v2_p6p667`), Tempus 4 views (`VIEWS=cross`), `soc_6p667.sdc` is `soc.sdc` with `SOC_PERIOD 6.667`. Run in a separate clone at commit `1f52040`. The analysis is in `docs/implementation/timing_results.md` section 9.1.

| Directory | Setup / hold uncertainty (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0.15 / 0.08 (SDC) | -0.038 | +0.022 | +4.428 | +0.029 |
| `unc` | 0.05 / 0.03 (`UNC_SETUP`, `UNC_HOLD`) | +0.062 | +0.072 | +4.528 | +0.079 |
