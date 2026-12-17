# Hồ sơ bàn giao báo cáo cuối kỳ — Bản chính một lõi `s63eco3` (150 MHz)

**Đồ án:** CE434 · Chuyên đề vi mạch 1 · Nhóm 36 (UIT)
**Thiết kế:** SoC RISC-V RV32IM 3 tầng (IF/EX/WB), GPDK45 (gsclib045_svt), 8 macro SRAM (32 KiB)
**Bản chính thức:** `s63eco3` (1 lõi, `ENABLE_CORE1=0`, STA sign-off 150,0 MHz / 6,667 ns)
**Bản dự phòng:** `s63eco3` → `s63eco2` → `A7` (không dùng lại `V2-13 ECO` do còn 57 DRC và 27 Antenna)

> **Lưu ý về ảnh hiển thị:** Hai ảnh phân vùng và cây xung nhịp dưới đây tái sử dụng trực tiếp từ [`../figures/`](../figures/) (`s63eco3_blocks_legend.png` và `s63eco3_clock_tree_legend.png`). Khi commit lên GitHub cần `git add` kèm bộ 9 ảnh `docs/figures/s63eco3_*.png` (hiện đang untracked).

---

## 1. Hình ảnh thực nghiệm chính thức của bản chính `s63eco3`

### 1.1. Phân vùng tô màu theo module thực tế (Cadence Innovus, 30 536 cell và macro không tính filler)

![Phân vùng theo module bản chính s63eco3 kèm chú giải](../figures/s63eco3_blocks_legend.png)

- **Nguồn:** Database cuối `s63eco3` (`route.enc.dat`, die 450,0 × 450,68 µm), xuất bằng `pnr/scripts/v2f/layout_shots.tcl`.
- **Lưu ý quan trọng về nhãn ảnh:** Chuỗi `Core RV32I` trên bảng chú giải là tên hiển thị đặt trong script chụp `layout_shots.tcl` cho module `u_core`. Kiến trúc thực tế của `s63eco3` là **RV32IM** (`ENABLE_M=1`, gồm đầy đủ khối nhân chia `u_core/g_md.u_muldiv`, giữ nguyên ảnh gốc không chỉnh sửa).
- **Phân bố chính:** Lõi `u_core` màu đỏ (6 472 cell) nằm giữa hai hàng SRAM, `Accelerator 4x4` màu xanh ngọc (4 416 cell) ở biên phải dưới, `Boot ROM` màu vàng (756 cell) ngay dưới IMEM, `DMA` màu cam (191 cell), `Bus/APB` màu tím hồng (114 cell) và các ngoại vi APB dọc biên phải. Xem thêm bản vẽ tọa độ [`s63eco3_blocks_drawn.png`](../figures/s63eco3_blocks_drawn.png).

### 1.2. Cây xung nhịp (Clock Tree — Cadence Innovus CCOpt)

![Cây xung nhịp s63eco3 kèm chú giải](../figures/s63eco3_clock_tree_legend.png)

- **Nguồn:** Database cuối `s63eco3`, xuất bằng `pnr/scripts/v2f/clock_shots.tcl` (ẩn toàn bộ 32 034 net không phải clock).
- **Thông số CTS xác minh (`cts_clock_trees.rpt` và `cts_skew_groups.rpt`):** **4 206 DFF** thực tế sau layout, **142 ICG** (`TLATNTSCA`), **84 clock buffer** (0 inverter), **227 clock net** (41 trunk + 186 leaf), **4 214 clock sink** (4 206 DFF + 8 macro SRAM), tổng chiều dài dây clock 33 866,95 µm. Độ lệch xung nhịp (skew): **0,058 ns** (góc fast) và **0,175 ns** (góc slow). Xem thêm bản nền sáng [`s63eco3_clock_tree_drawn.png`](../figures/s63eco3_clock_tree_drawn.png).

### 1.3. Layout toàn chip sau định tuyến (Metal1 đến Metal9)

![Layout toàn chip s63eco3 sau định tuyến](../figures/s63eco3_layout.png)

- **Thông số vật lý:** Die 450,0 × 450,68 µm (0,2028 mm²), tổng **30 536 cell và macro** (không tính filler), giới hạn lớp định tuyến `TOP_LAYER = Metal9`, Pegasus **0 DRC** và **0 Antenna**, **LVS MATCH**.

### 1.4. Floorplan bố trí 8 macro SRAM (32 KiB)

![Floorplan bố trí 8 macro SRAM của s63eco3](../figures/s63eco3_floorplan_drawn.png)

- **Bố trí đối xứng:** 4 macro IMEM (16 KiB, hướng MX) phía trên và 4 macro DMEM (16 KiB, hướng R0) phía dưới trong vùng lõi 420,0 × 420,66 µm (mỗi macro 80 × 100 µm, tổng 64 000 µm²). Xem thêm ảnh chụp trực tiếp từ Innovus [`s63eco3_floorplan.png`](../figures/s63eco3_floorplan.png).

---

## 2. Bảng PPA chốt của bản chính `s63eco3`

| Thông số | Giá trị chốt (`s63eco3`) | Điều kiện đo / Phiên bản | Trạng thái |
| :--- | :--- | :--- | :--- |
| Chu kỳ / Tần số STA | **6,667 ns / 150,0 MHz** | Cadence Tempus 4-view, uncertainty `soc.sdc` | VERIFIED |
| Setup / Hold (Tempus base) | **+0,022 ns / +0,019 ns** | 0 vi phạm (`av_setup`, `av_hold`, 4 view) | VERIFIED |
| Recovery / Removal | **+4,776 ns / +0,032 ns** | 0 vi phạm (4 060/4 062 met) | VERIFIED |
| Clock Gating / `max_tran` | **142 ICG** (0 vi phạm) / **0 Tempus, 0 Innovus** | `violators.rpt`, `postroute_tran.txt` | VERIFIED |
| CTS & Phần tử tuần tự | **4 206 DFF**, **84 clock buffer**, **227 clock net**, **4 214 sink** | Skew fast **0,058 ns**, skew slow **0,175 ns** | VERIFIED |
| Diện tích Die / Core | **450,0 × 450,68 µm (0,2028 mm²)** / Core 420,0 × 420,66 µm | Gồm 8 macro SRAM (32 KiB = 64 000 µm²) | VERIFIED |
| Standard Cell (không filler) | **87 000,7 µm²** (84,80 kGE, **30 536 cell và macro**) | Filler riêng 9 648,5 µm² (+4,80% so với A7) | VERIFIED |
| Pegasus DRC / Antenna / LVS | **0 DRC** (562 luật) / **0 Antenna** (37 luật) / **LVS MATCH** | Macro SRAM black box (Verilog bus stub) | VERIFIED |
| IR Drop VDD (act 0,1 / 0,5) | Tĩnh **1,07 / 1,38 mV**, Động **18,90 / 21,30 mV** | Voltus góc slow, VDD **0,900 V**, ngưỡng 45 mV (0 vi phạm) | VERIFIED |
| IR Drop VSS (act 0,1) | Tĩnh **1,12 mV**, Động **12,40 mV** | 0 vi phạm (`ir_vss.sh`, pad VSS tại sWire gần nhất) | VERIFIED |
| CoreMark thực đo 150 MHz | **2,097 mW** (Leak 0,0204 / Int 1,0083 / Sw 1,0684), **15,77 pJ/lệnh** | GLS SDF max, clock **6,666 ns** → SAIF → Innovus | VERIFIED |
| Dhrystone thực đo 150 MHz | **1,855 mW** (Leak 0,0209 / Int 0,9034 / Sw 0,9311), **15,34 pJ/lệnh** | GLS SDF max, clock **6,666 ns** → SAIF → Innovus | VERIFIED |
| Accel Bench thực đo 150 MHz | **2,038 mW**, 2,5363 µJ, 186 673 chu kỳ | GLS SDF max, clock **6,666 ns** → SAIF → Innovus | VERIFIED |
| Hiệu năng PPA (CPI 1,128) | **132,9 MIPS**, **656 MIPS/mm²** (die), **63,4 MIPS/mW** | CPI toàn chương trình CoreMark (không trộn 1,094) | CALCULATED |
| So với A7 (146 MHz, 10 pin `max_tran`) | Tần số **+2,74%**, Std cell **+4,80%**, EPI **+4,48% / +4,05%** (tại 100 MHz) | Đều dưới ngưỡng đánh đổi 10% | CALCULATED |

---

## 3. Trạng thái kiểm chứng (Minh bạch các hạng mục đang chờ)

| Hạng mục | Kết quả hiện tại | Trạng thái |
| :--- | :--- | :--- |
| Kiểm chứng RTL | 472/472 `riscv-tests`, RISCOF PASS, 15/15 regression, 0 lint, 95,4% line cov | VERIFIED |
| STA 4-view & Physical Checks | 0 vi phạm setup/hold/DRV/clock gating, 0 DRC, 0 Antenna, LVS MATCH, 0 lỗi IR | VERIFIED |
| LEC Gate-to-Gate (`Genus ↔ Layout`) | **PASS** (4 285/4 285 Equivalent, 0 Non-equivalent, 0 Abort) | VERIFIED |
| LEC `RTL ↔ Layout` (lần 1) | 4 170 Equivalent, **0 Non-equivalent**, **115 Abort** (69 `u_muldiv` + 46 `u_apb`) | VERIFIED (chờ `pnr2`/`pnr3`) |
| GLS 100 MHz (clock 10 ns, MAX & MIN) | MAX 82/82 PASS, MIN 82/82 PASS (0 vi phạm sau reset) | VERIFIED |
| GLS 150 MHz MAX (clock 6,666 ns) | **82/82 test + 3/3 benchmark PASS** (0 vi phạm sau reset) | VERIFIED |
| GLS 150 MHz MIN (clock 6,666 ns) | Chưa có log xác nhận trên laptop | PENDING |

---

## 4. Liên kết nhanh tới tài liệu, bảng biểu và biểu đồ

### Tài liệu đọc trước và kiểm chứng
- Tra cứu nhanh số liệu chốt (PDF 2 trang): [`SO_LIEU_CHOT_NHANH.pdf`](SO_LIEU_CHOT_NHANH.pdf)
- Hướng dẫn sử dụng cho nhóm (Word): [`HUONG_DAN_SU_DUNG.docx`](HUONG_DAN_SU_DUNG.docx)
- Danh sách hạng mục đang chờ cập nhật sáng 18/12: [`DANH_SACH_CON_THIEU.md`](DANH_SACH_CON_THIEU.md)
- Báo cáo kiểm tra và xử lý mâu thuẫn số liệu: [`KIEM_TRA_MAU_THUAN.md`](KIEM_TRA_MAU_THUAN.md)

### 14 chương báo cáo Word sẵn sàng ghép ([`bao_cao_word/`](bao_cao_word/))
- [Chương 01 — Tổng quan đề tài](bao_cao_word/01_Tong_quan_de_tai.docx)
- [Chương 02 — Kiến trúc SoC](bao_cao_word/02_Kien_truc_SOC.docx)
- [Chương 03 — Thiết kế CPU RV32IM](bao_cao_word/03_Thiet_ke_CPU_RV32IM.docx)
- [Chương 04 — Bus, Bộ nhớ và Ngoại vi](bao_cao_word/04_Bus_Bo_nho_Ngoai_vi.docx)
- [Chương 05 — DMA và Accelerator 4x4](bao_cao_word/05_DMA_Accelerator.docx)
- [Chương 06 — Kiểm chứng RTL (Verification)](bao_cao_word/06_Verification.docx)
- [Chương 07 — Tổng hợp logic (Synthesis)](bao_cao_word/07_Synthesis.docx)
- [Chương 08 — Thiết kế vật lý (PnR & ECO)](bao_cao_word/08_Physical_Design.docx)
- [Chương 09 — STA & Timing Closure](bao_cao_word/09_STA_Timing_Closure.docx)
- [Chương 10 — Physical Verification & IR Drop](bao_cao_word/10_Physical_Verification.docx)
- [Chương 11 — LEC và GLS](bao_cao_word/11_LEC_GLS.docx)
- [Chương 12 — Power và PPA](bao_cao_word/12_Power_PPA.docx)
- [Chương 13 — Tối ưu hóa và So sánh phiên bản](bao_cao_word/13_Toi_uu_va_so_sanh.docx)
- [Chương 14 — Kết luận, Hạn chế và Hướng phát triển](bao_cao_word/14_Ket_luan_han_che.docx)

### Bảng Excel chính thức ([`bang_so_lieu/`](bang_so_lieu/))
- [`SO_LIEU_CHINH_THUC.xlsx`](bang_so_lieu/SO_LIEU_CHINH_THUC.xlsx) (16 sheet, dùng công thức Excel thật)
- [`BANG_SO_SANH_PHIEN_BAN.xlsx`](bang_so_lieu/BANG_SO_SANH_PHIEN_BAN.xlsx)
- [`DANH_MUC_HINH_ANH.xlsx`](bang_so_lieu/DANH_MUC_HINH_ANH.xlsx)

### Slide, Poster và 45 câu hỏi phản biện ([`slide_phan_bien/`](slide_phan_bien/))
- [`TOM_TAT_SLIDE.docx`](slide_phan_bien/TOM_TAT_SLIDE.docx)
- [`SO_LIEU_POSTER.docx`](slide_phan_bien/SO_LIEU_POSTER.docx)
- [`CAU_HOI_PHAN_BIEN.docx`](slide_phan_bien/CAU_HOI_PHAN_BIEN.docx)

### Biểu đồ PPA ([`bieu_do_ppa/`](bieu_do_ppa/)) và Tài liệu kỹ thuật gốc trong repo
- 10 biểu đồ PPA đầy đủ 3 định dạng SVG, PNG 300 DPI và CSV (`C01..C10`) trong [`bieu_do_ppa/`](bieu_do_ppa/).
- Đối chiếu tài liệu gốc trong repo: [`../eva03_ppa.md`](../eva03_ppa.md), [`../eva06_compare.md`](../eva06_compare.md), [`../report/soc.md`](../report/soc.md), [`../report/core.md`](../report/core.md), [`../report/pnr_accel.md`](../report/pnr_accel.md), [`../report/periph_signoff.md`](../report/periph_signoff.md).
- Bộ 64 file report EDA gốc thô (có đường dẫn máy chủ ASICLAB nội bộ) được lưu riêng nội bộ và không đưa lên GitHub công khai.
