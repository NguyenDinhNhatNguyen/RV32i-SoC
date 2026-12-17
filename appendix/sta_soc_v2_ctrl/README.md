# Tempus trên layout `_ctrl` của V2-09 (09/12, Phát)

Layout của Nguyên ngày 04/12 (`pnr/run_soc_ctrl`, lõi 420 × 420,7 µm, netlist 02/12 từ tag `v1-signoff`). Tempus 4 view (`VIEWS=cross`), `soc_6p667.sdc` là `soc.sdc` với `SOC_PERIOD 6.667`. Chạy trong clone riêng ở commit `31de447`. Phân tích ở `docs/implementation/timing_results.md` mục 10.3.

| Thư mục | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0,15 / 0,08 (SDC) | -0,053 | +0,013 | +4,110 | +0,099 |
| `unc` | 0,05 / 0,03 (`UNC_SETUP`, `UNC_HOLD`) | +0,047 | +0,063 | +4,210 | +0,149 |
