# So sánh hiệu năng, diện tích và năng lượng sau layout (EVA-06)

Phúc soạn ngày 16/12. Bảng này quy kết quả của nhóm về bốn chỉ số MIPS, MIPS/mm², MIPS/mW và pJ/lệnh, rồi đặt cạnh PicoRV32 và Ibex. Phần diện tích kGE và CoreMark/MHz của hai lõi tham chiếu lấy lại từ `docs/evaluation/core_comparison.md`. Mọi số của nhóm lấy từ report đã có trong `appendix/`, không chạy lại tool.

**[CHỜ BẢN CUỐI]** Cột V2 dùng layout nộp V2-13 ECO (14/12). Nếu nhóm đổi layout nộp thì thay cột này theo `docs/report/soc.md` mục Y.14.6.

## 1. Cách tính

| Chỉ số | Công thức | Ghi chú |
| --- | --- | --- |
| MIPS | f / CPI | f là tần số sign-off. CPI lấy từ CoreMark trên `soc_top` |
| MIPS/mm² | MIPS / diện tích | Ghi ba mức diện tích: die, lõi (core box), chỉ cell chuẩn |
| pJ/lệnh | P × CPI / f_đo | P đo ở clock 10 ns, nên f_đo = 100 MHz |
| MIPS/mW | 1000 / (pJ/lệnh) | Bằng số lệnh trên mỗi nJ, gần như không đổi theo tần số |

- **CPI CoreMark** = 1 040 707 chu kỳ / 922 375 lệnh = **1,128** (`docs/evaluation/ppa_results.md` mục 4, GLS `soc_top`, rv32im). V1 và V2 dùng cùng lõi 3 tầng nên số chu kỳ CoreMark giống nhau (`appendix/gls_soc_v2_12_sdf/bench/summary.txt`: 1 040 708 chu kỳ).
- **Công suất đo ở 100 MHz, không phải ở tần số sign-off.** pJ/lệnh và MIPS/mW tính ở chính 100 MHz. Ở 147 MHz, công suất động tăng theo f nên năng lượng mỗi lệnh gần như giữ nguyên. Leakage chỉ khoảng 0,02 mW (dưới 2% tổng), nên phần lệch do leakage không đáng kể.
- **Một lõi.** Bản nộp không bật lõi thứ hai (`CORE1=0`).
- **Diện tích die có 8 macro SRAM (32 KB) và boot ROM.** Die = lõi 420,0 × 420,7 µm cộng 15 µm mỗi cạnh cho vành nguồn, tức 450,0 × 450,7 µm = 0,2028 mm². 8 macro chiếm 64 000 µm², khoảng 32% die.

## 2. Bảng của nhóm (V1 và V2)

| Chỉ số | V1 (`route_trim`) | V2-13 ECO [CHỜ BẢN CUỐI] |
| --- | ---: | ---: |
| Tần số sign-off | 100 MHz (10 ns) | 147,1 MHz (6,8 ns) |
| CPI CoreMark | 1,128 | 1,128 |
| **MIPS** | **88,6** | **130,3** |
| Die (mm²) | 0,2028 | 0,2028 |
| Lõi (mm²) | 0,1767 | 0,1767 |
| Cell chuẩn sau layout (mm²) | 0,0718 | 0,0829 |
| **MIPS/mm², theo die** | **437** | **643** |
| MIPS/mm², theo lõi | 502 | 738 |
| MIPS/mm², chỉ cell chuẩn | 1 234 | 1 573 |
| Công suất CoreMark, SAIF zero delay (mW) | 0,907 | 1,041 (`_v2_12`, trước ECO) |
| Công suất CoreMark, SAIF có SDF (mW) | Chưa đo | 1,333 |
| **pJ/lệnh**, zero delay | **10,23** | **11,74** |
| pJ/lệnh, có SDF | | **15,04** |
| **MIPS/mW**, zero delay | **97,7** | **85,1** |
| MIPS/mW, có SDF | | 66,5 |

Nguồn:
- Tần số: `docs/report/soc.md` mục Y.14.6 và Y.14.7.
- Diện tích cell chuẩn: V1 `docs/implementation/place_and_route.md` mục 6, V2 `docs/report/soc.md` mục Y.14.6.
- Công suất V1: `docs/implementation/power_results.md` mục 9.
- Công suất V2: `appendix/power_soc_v2_12/` (zero delay, có SDF) và `appendix/v2_13_eco/gls_power/`.

Nhận xét:

- V2 tăng MIPS 47% nhờ tần số, CPI giữ nguyên. Die không đổi nên MIPS/mm² theo die cũng tăng 47%.
- **Chỉ so V1 với V2 bằng cùng loại SAIF.** Cùng SAIF zero delay, V2 tốn hơn V1 khoảng 15% năng lượng mỗi lệnh (11,74 so với 10,23 pJ), vì cell chuẩn lớn hơn 15% (ECO, cây clock và cell lái mạnh hơn để chạy 147 MHz). Số 15,04 pJ có SDF cao hơn chủ yếu do glitch (`docs/implementation/power_results.md` mục 10.3), không so thẳng với 10,23 pJ của V1.
- Công suất đo ở góc slow (0,9 V, 125 °C), Innovus, SAIF từ GLS. Đây là góc bi quan nhất về timing, không phải góc tiêu biểu về công suất.

## 3. So với PicoRV32 và Ibex

Hai lõi tham chiếu không có số công bố về tần số và công suất trong cùng công nghệ và cùng điều kiện với nhóm. Vì vậy bảng dưới so theo **trên mỗi MHz** và **chỉ phần lõi** (không có SRAM, bus, ngoại vi), là phần duy nhất so được.

| Lõi | ISA | Diện tích lõi (kGE) | CoreMark/MHz | DMIPS/MHz | MIPS/MHz (= 1 / CPI) | CoreMark/MHz / kGE | Nguồn |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| **`rv32_core`** (nhóm) | RV32IM | **29,46** | **3,21** (`soc_top`) | **0,88** (`soc_top`) | **0,887** (CoreMark) | **0,109** | Genus GPDK45, `appendix/core_signoff/` |
| PicoRV32 IM | RV32IM | 28,78 | Không công bố | 0,516 | 0,244 (Dhrystone, CPI 4,1) | | Cùng flow Genus của nhóm, CPI từ README |
| Ibex small | RV32IMC | 26,60 (khoảng 24) | 2,47 | | Không công bố | 0,093 (0,103) | README Ibex, Yosys (ước lượng thương mại) |
| Ibex maxperf | RV32IMC | 32,48 (khoảng 30) | 3,13 | | Không công bố | 0,096 (0,104) | như trên |

- Ở cùng tần số, `rv32_core` thực hiện nhiều lệnh hơn PicoRV32 khoảng 3,6 lần (0,887 so với 0,244 lệnh mỗi chu kỳ) với diện tích gần bằng. PicoRV32 cần trung bình khoảng 4 chu kỳ mỗi lệnh.
- CoreMark/MHz của `rv32_core` ngang Ibex maxperf và cao hơn Ibex small. Hiệu năng trên kGE ngang hoặc nhỉnh hơn Ibex một chút. Chi tiết và giới hạn ở `docs/evaluation/core_comparison.md` mục 4 và 5.
- **MIPS/mW và pJ/lệnh của PicoRV32 và Ibex: không có số cùng điều kiện.** Các bài đo công suất đã công bố dùng công nghệ khác (22 nm, 130 nm) và điện áp khác. So với số 45 nm của nhóm sẽ sai lệch nhiều lần, nên bảng để trống thay vì quy đổi.

## 4. Giới hạn

- Tần số sign-off của V2 dư setup 22 ps, hold 12 ps (`docs/report/soc.md` mục Y.14.6). MIPS ở trên là MIPS tại tần số sign-off, không phải F_max.
- CoreMark chỉ chạy 3 vòng (`docs/evaluation/benchmarks.md`), nên CPI là của bản đo này, chưa phải điểm CoreMark chính thức.
- MIPS tính theo lệnh RISC-V của CoreMark, không phải DMIPS. Chương trình khác cho CPI khác: Dhrystone 1,240, `soc_fw` 1,142 (`docs/evaluation/ppa_results.md` mục 4).
- Diện tích die gồm cả 8 macro SRAM. Thiết kế có ít SRAM hơn sẽ có MIPS/mm² theo die cao hơn mà lõi không tốt hơn. Khi so với thiết kế khác, dùng cột chỉ cell chuẩn hoặc kGE của lõi.
- PDK chỉ có thư viện slow và fast, không có typical. Công suất ở góc slow.
