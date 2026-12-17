# Tempus thử uncertainty sau CTS (03/12, Phát)

Layout 150 MHz của lõi 3 tầng (V2-09, `pnr/out_soc_v2_p6p667`), Tempus 4 view (`VIEWS=cross`), `soc_6p667.sdc` là `soc.sdc` với `SOC_PERIOD 6.667`. Chạy trong clone riêng ở commit `1f52040`. Phân tích ở `docs/implementation/timing_results.md` mục 9.1.

| Thư mục | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0,15 / 0,08 (SDC) | -0,038 | +0,022 | +4,428 | +0,029 |
| `unc` | 0,05 / 0,03 (`UNC_SETUP`, `UNC_HOLD`) | +0,062 | +0,072 | +4,528 | +0,079 |
