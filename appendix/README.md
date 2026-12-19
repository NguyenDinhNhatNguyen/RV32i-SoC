# Phụ lục

Report và log chính thức copy từ server để đưa vào report. Mỗi bước một thư mục:

| Thư mục | Nội dung |
| --- | --- |
| `synth_accel/` | Genus cho accelerator, `cg0` không clock gating và `cg1` có clock gating, kèm LEC và GLS |
| `synth_accel_v2/` | Genus, LEC và GLS của accelerator tự cộng dồn (V2-04, 03/12), sau khi tắt gộp flop |
| `power_accel_v2/` | Genus power trước layout của 5 ảnh `accel_mode<k>_rv32im` (V2-04, V2-19, 03/12), `docs/evaluation/accelerator_energy.md` |
| `synth_blocks/` | Genus tổng hợp thử từng khối của SoC (STA-02), mỗi khối một thư mục và `summary.txt` |
| `synth_soc/` | Genus cho cả `soc_top` với `soc.sdc`, report và `summary.txt` (29/10) |
| `synth_soc_keepflop/` | Genus `soc_top` giữ mọi flop cho LEC (30/10), mạng reset chưa có buffer |
| `synth_soc_sweep/` | Quét chu kỳ Genus `soc_top` (STA-03), mỗi chu kỳ một thư mục `p<ns>` |
| `sta_soc/` | Tempus trước layout của `soc_top` (STA-03): setup, hold, recovery, removal, coverage |
| `synth_soc_reset/`, `sta_soc_reset/` | Genus và Tempus `soc_top` ngày 31/10, mạng reset có buffer |
| `synth_soc_i2c/`, `sta_soc_i2c/` | Genus và Tempus `soc_top` ngày 12/11, có DMA, SPI, PWM, I2C, netlist giao cho PnR |
| `synth_soc_sweep_1411/` | Quét chu kỳ Genus `soc_top` ngày 14/11 trên RTL đủ DMA, SPI, PWM, I2C (STA-03): 10, 9, 5, 4,5 ns và `summary.md`. `p10`, `p9` có thêm `post_syn_design_lint.rpt` |
| `synth_soc_cg0_p9/` | Genus `soc_top` không clock gating ở 9 ns (STA-04, 14/11), để so với `synth_soc_sweep_1411/p9` |
| `synth_soc_e60437a/`, `sta_soc_e60437a/` | Genus và Tempus của netlist chính thức STA-04 (14/11, RTL `e60437a`): Genus 9 ns, Tempus trước layout với SDC 10 ns (`sdc_10`, signoff) và 9 ns (`sdc_9`), kèm `soc_10ns.sdc` |
| `sta_soc_p9/` | Tempus trước layout ngày 14/11 (STA-04): netlist 9 ns với SDC 9 ns và 10 ns, netlist 10 ns với SDC 10 ns, gộp ở `summary.txt` |
| `sta_soc_u70/` | Tempus sau layout trên `pnr/out_soc_u70` (STA-05 chạy thử, 14/11), lõi 420 × 420,7 µm, 20 ns, kèm `tempus.log` |
| `core_signoff/` | Genus, LEC và GLS cho core `rv32_core` (D-042) |
| `pnr_accel/` | Innovus cho accelerator: timing từng bước, DRC, connectivity, antenna, công suất |
| `pnr_soc/` | Innovus cho `soc_top` (PD-04, 12/11 và 13/11), lõi 405 × 405,3 µm, `slack_summary.txt` và `pd_checks.rpt` |
| `pnr_soc_p9/` | Innovus `soc_top` trên netlist chính thức STA-04 (18/11, lõi 420 µm, SDC 9 ns), `eco/` là report sau ECO của Phát |
| `pnr_soc_p9/vssfix/`, `pnr_soc_p9/trim/` | PD-08 (26/11): kiểm connectivity, DRC, antenna sau khi sửa lưới `VSS`, skew cây clock cuối |
| `pnr_soc_p9/eco/scripts/`, `pnr_soc_p9/innovus_p9.log` | Script ECO 18/11 và log Innovus của lần chạy `_p9` (đã bỏ dòng license) |
| `pnr_soc_p9_412/`, `pnr_soc_p9_430/` | PD-07 (26/11): hai cỡ lõi khác trên netlist chính thức |
| `power_soc_post/` | PWR-02 (26/11): công suất sau layout của 8 testcase |
| `power_soc_post_fast/` | 27/11: công suất sau layout của 8 testcase ở góc fast (`fast_vdd1v0`, 1,1 V, `route_eco`). Tiêu đề `summary.md` in nhầm "slow corner", report từng testcase ghi đúng `av_hold` |
| `sta_soc_p9_trim/` | Tempus 4 view ở 10 ns trên layout cuối (26/11) |
| `sta_soc_p9_post/` | Tempus sau layout `_p9` (sau ECO, 18/11): `sdc_10` là signoff 100 MHz, `sdc_9` để đối chiếu, kèm `tempus.log` |
| `sta_soc_p9_sta05/` | STA-05 trên layout `_p9` (19/11): sau CTS và sau route với 4 view (`VIEWS=cross`), lần trước khi sửa SDC (`route_10_cross_before_fix`), F_max sau layout ở 9, 8,5, 8 ns, kèm `soc_10ns.sdc` mới |
| `synth_picorv32/` | Genus PicoRV32 (`ref/picorv32`, 3 cấu hình mặc định, I, IM) cùng flow với các khối, để so với `rv32_core` (EVA-02, 19/11) |
| `synth_blocks_v2/` | Genus từng khối của V2: `sysctrl_apb/` (V2-06, 01/12), kèm `sysctrl_xrun.log` |
| `synth_blocks_e60437a/` | Genus từng khối `uart_apb`, `spi_apb`, `i2c_apb` trên RTL `e60437a` (14/11) |
| `pnr_soc_u75/`, `pnr_soc_u70/`, `pnr_soc_u65/` | Innovus `soc_top` ở ba cỡ lõi khác (PD-07, 13/11), có `drc_after_eco.rpt` khi ECO sửa DRC |
| `macro_check/` | Thông tin macro `sram_2k_macro` đọc từ LEF và `.lib` trên server (29/10, 30/10) |
| `lec_soc/` | Conformal LEC của `soc_top`: `run2/` (LEC-01, netlist 12/11), `run3/` và `run4_seqfb/` (LEC-02, netlist chính thức 14/11, 20/11), `run5_seqeff/` (LEC-02 với `SEQ_EFFORT=high`, 25/11), `g2g/` (LEC-03, netlist tổng hợp với netlist sau layout, 20/11). `apb_bridge/` là LEC riêng khối (14/11) |
| `lec_soc/g2g_lec05/` | LEC-05 (26/11): netlist tổng hợp với netlist layout cuối `route_trim`, 4078 Equivalent, `PASS` |
| `pv_signoff_v1/` | Pegasus trên layout V1 cuối `route_trim` (V2-31, 01/12 và 02/12): `drc/` (32 lỗi via chồng), `ant/` (23), `drc_obs/` (lần macro có OBS, để so), `nets/`, `lvs/` (MATCH, macro hộp đen), `docs/implementation/physical_verification.md` |
| `ir_drop_trim/` | LEC-06 (26/11): IR drop tĩnh VDD trên layout cuối `route_trim`, `act0.1/` và `act0.5/`, 0 vi phạm, hình IR và tổng công suất |
| `layout_trim_stats/` | 27/11: số liệu bổ sung trên layout cuối `route_trim` (Innovus chỉ đọc): dây và via, slack 6000 endpoint, diện tích, số cell theo khối |
| `lint_hal/` | HAL lint của `soc_top` trên main `7008da2` (VER-03, 13/11): `summary.txt` và `xrun.log` |
| `ver05_regress/` | `make regress` và `make cov-soc` ngày 17/11 trên `3289802` (VER-05): bảng regression, coverage theo module, 74 lần chạy Verilator |
| `cov_soc_v2/` | `make cov-soc` ngày 17/12 trên RTL V2 (`8e493c4`): coverage theo module, 88 lần chạy Verilator, số lần kích hoạt SVA, 14 lỗi cấy. `docs/verification/regression.md` |
| `gls_soc/` | `make gls-soc` ngày 19/11 trên server (VER-07): netlist Genus STA-04, Xcelium, zero delay, 71/71 PASS, đường dẫn 8 macro |
| `gls_soc_sdf/` | `make gls-soc-sdf` ngày 26/11 trên server (VER-08): netlist và SDF sau ECO của `_p9`, 10 ns, 71/71 PASS, tóm tắt cảnh báo SDF khi elaborate |
| `gls_soc_sdf_minmax/` | `make gls-soc-sdf-minmax` ngày 26/11 trên server (VER-09): góc `max/` và `min/`, mỗi góc 71/71 PASS, `tempus_sdf.txt` là log ghi SDF hold |
| `power_soc_pre/` | Công suất Genus trước layout (PWR-01, 26/11): mỗi testcase một thư mục (`power.rpt`, `power_hier.rpt`, `activity.txt`), trường hợp `default` là toggle mặc định, bảng ở `summary.md` |
| `ver06_bench/` | Output `make bench-core` và `make bench-soc` ngày 12/11 (VER-06), chạy ở nhà trong Docker |
| `synth_soc_v2_sweep/` | Genus quét 6,667, 5,5 và 5 ns trên tag `v1-signoff` (V2-08, 02/12), `docs/implementation/timing_results.md` mục 7 |
| `synth_soc_v2_core_compare/` | Genus so sánh lõi 3 tầng và lõi 5 tầng ở `soc_top` (V2-12, 03/12), `docs/implementation/timing_results.md` mục 8 |
| `pnr_soc_v2_p6p667/` | Report Innovus của layout lõi cũ 150 MHz (V2-09, Nguyên, 02/12), `docs/implementation/place_and_route.md` mục 9 |
| `sta_soc_v2_p6p667/` | Tempus 4 view trên layout đó (V2-09, 02/12), `docs/implementation/place_and_route.md` mục 9 |
| `sta_soc_v2_unc/` | Tempus 4 view trên layout 150 MHz của V2-09 với uncertainty của SDC (`base`) và chỉ còn jitter sau CTS (`unc`), 03/12, `docs/implementation/timing_results.md` mục 9.1 |
| `synth_soc_v2_lvt/` | Genus `soc_top` với thư viện LVT (V2-20, 03/12): lõi 3 tầng 4,5, 4,0 và 3,6 ns, lõi 5 tầng 4,0 ns, `docs/implementation/timing_results.md` mục 9.2 |
| `synth_soc_v2_c3_p5p8/` | Genus `soc_top` lõi 3 tầng 5,8 ns không LVT (03/12), netlist để thử PnR 6,0 ns |
| `synth_soc_v2_12/` | Genus V2-12 (09/12): lõi 3 tầng, 6,667 ns, commit `31de447`, netlist giao cho PnR V2-13, `docs/implementation/timing_results.md` mục 10.1 |
| `synth_soc_v2_vt/` | Genus V2-12 với HVT (`SYN_LEAKAGE=1`) và LVT ở 6,667 ns (V2-20, 09/12), `docs/implementation/timing_results.md` mục 10.5 |
| `sta_soc_v2_12_pre/` | Tempus 4 view trước layout của netlist V2-12 một lõi (`c3`) và hai lõi của Phúc (`core1`), 09/12, mục 10.2 |
| `sta_soc_v2_ctrl/` | Tempus 4 view trên layout `_ctrl` của V2-09 với uncertainty của SDC (`base`) và chỉ jitter (`unc`), 09/12, mục 10.3 |
| `sta_soc_v2c2/` | Tempus 4 view trên layout hai lõi `_v2c2` của Phúc, 09/12, mục 10.4 |
| `lec_soc/v2_12/` | LEC RTL với netlist V2-12 một lõi (09/12): 4170 Equivalent, 0 Non-equivalent, 115 Abort ở bộ nhân chia và `u_apb`, mục 10.6 |
| `gls_soc_v2/` | GLS zero delay trên server (09/12): netlist V2-12 79/79 PASS (`c3`), netlist hai lõi 85/85 PASS (`core1`), mục 10.6 |
| `lec_soc/g2g_v2_12/` | LEC g2g V2-10 và V2-13 (10/12): netlist V2-12 với netlist layout `_v2_12`, 4285 Equivalent, 0 Non-eq, 0 Abort, `PASS`, `docs/implementation/equivalence_checking.md` |
| `ir_drop_v2_12/` | IR drop tĩnh và động không vector V2-10 và V2-13 trên layout `_v2_12` (10/12, 6,667 ns): tĩnh 1,47 / 3,01 mV, động 17,9 / 20,4 mV, 0 vi phạm, `docs/implementation/ir_drop.md` mục 11 |
| `pv_signoff_v2_12/` | Pegasus DRC, antenna và LVS trên layout V2 cuối `_v2_12` (V2-13, 10/12): DRC 57 lỗi `VIAk`, antenna 27, LVS `MATCH` (213 100 transistor, 8 macro, 72 264 net), `docs/implementation/physical_verification.md` mục 7 |
| `extra_blocks_v2/` | 3 khối mở rộng `EXTRA=1` (07/12 đến 10/12): Genus off và on, diện tích từng lần chạy (`genus_area_runs.txt`), GLS 79/79, power theo SAIF, LEC RTL `main` với netlist `out_soc_extra_on` (`lec_extra_on/`, 0 Non-equivalent), `docs/evaluation/evaluation.md` mục 3.1 |
| `pnr_soc_v2_12/` | Report Innovus của layout V2 cuối `_v2_12` (V2-13, Phúc chạy 10/12): DRC 0, antenna 0, setup -0,143, hold +0,007, skew 100 ps góc slow, max_tran 5 net, `docs/implementation/timing_results.md` mục 10.7 |
| `sta_soc_v2_12/` | Tempus 4 view trên layout `_v2_12` với uncertainty của SDC (`base`, setup -0,112) và chỉ jitter (`unc`, -0,012), 10/12, `docs/implementation/timing_results.md` mục 10.7 |
| `sta_soc_v2_12_p68/` | Tempus 4 view trên layout `_v2_12` ở chu kỳ sign-off 6,8 ns (14/12): `base` setup +0,021, hold +0,011, `unc` setup +0,121, hold +0,061, `docs/implementation/timing_results.md` mục 10.7 |
| `v2_13_eco/` | Bản V2-13 ECO sửa 5 net `max_tran` (14/12, không phải bản nộp, bản nộp là `signoff_s63eco3/`): Tempus ở 6,667 và 6,8 ns (`sta_p6p667/`, `sta_p6p8/`), `pnr/`, `pegasus/`, `lec_g2g/`, `ir/`, đoạn log ECO `eco_log_excerpt.txt`, GLS có SDF (max 82/82, min 82/82, benchmark 3/3) và công suất với SAIF có SDF ở `gls_power/`, `docs/evaluation/ppa_results.md` mục 10 |
| `gls_soc_v2_12_sdf/` | GLS có SDF trên layout `_v2_12` với model Stratus, 10 ns (12/12 đến 14/12): `bench/` 2/2, `max/` 82/82, `min/` 82/82 PASS, `docs/implementation/gate_level_simulation.md` mục 10 |
| `power_soc_v2_12/` | Công suất sau layout `_v2_12` với `MEAS_PERIOD=10` (12/12): SAIF có SDF (`sdf/`, số chính thức) và zero delay (`zero_delay/`), `docs/implementation/power_results.md` mục 10 |
| `v2f_survey/` | Khảo sát tần số V2-F (12/12 đến 14/12), mỗi bản một thư mục: `genus/`, `pnr/`, `sta/`, `gls/`, `power/`, `pegasus/`, `lec_g2g/`, `lec_rtl/`. `p52`, `opt52` có thêm `ir_gls_run.log` (IR và GLS hai góc). `opt46` thiếu power, Pegasus, LEC vì chuỗi job bị cắt. `opt46_dense` (lõi 405 µm) chỉ có mật độ và slack, `docs/evaluation/ppa_results.md` mục 10 |
| `d9/` | Cấu hình hai lõi D9 (17/12, gói dựa trên `1ef79b1`): bảng `make regress` 20/20 (`summary.txt`), danh sách 180 lượt `fw-soc` và log `dual_work` một lõi, hai lõi. `docs/dual_core.md` |
| `signoff_s63eco3/` | Bản nộp `s63eco3` (17/12, 150 MHz, netlist tổng hợp lại ở 6,3 ns). Tempus 4 view ở 6,667 ns với uncertainty của SDC (`sta_p6p667/base/`): setup +0,022, hold +0,019, recovery +4,776, removal +0,032, `max_tran` 0, 142 ICG không vi phạm. `pnr/`: report Innovus, CTS, diện tích, log ECO. `pegasus/`: DRC 0, antenna 0, LVS MATCH. `lec_g2g/` PASS, `lec_rtl/` 115 Abort. `gls_power/`: GLS có SDF 10 ns max và min 82/82, GLS 150 MHz góc max (`gls_150mhz_queue.log`) và góc min (`min_150mhz/`) đều 82/82, công suất với SAIF có SDF ở 10 ns và 150 MHz. `ir/`: IR VDD và VSS. `table_1712_comparison.txt`: bảng so sánh các bản của Nhân. `genus_6p3/`: report Genus của netlist 6,3 ns, WNS +0,5 ps, cell chuẩn 64 784 µm². `docs/implementation/timing_results.md` mục 10.10 |

Chỉ đưa report dạng văn bản. Không đưa netlist, SPEF, SDF, database hay file nào của GPDK45.
