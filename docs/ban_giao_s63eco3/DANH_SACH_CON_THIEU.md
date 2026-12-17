# DANH SÁCH HẠNG MỤC CÒN THIẾU / ĐANG CHỜ CẬP NHẬT

Các hạng mục dưới đây **không cản trở** việc viết báo cáo và làm slide ngay lập tức vì toàn bộ số liệu cốt lõi của bản chính `s63eco3` đã đầy đủ. Tuy nhiên cần cập nhật thêm nếu có kết quả mới từ server ASICLAB vào sáng 18/12.

1. **Kết quả LEC RTL-to-Layout lần 2 và lần 3 (`lec_rtl_pnr2`, `lec_rtl_pnr3`):**
   - *Hiện trạng:* Job đã chạy nền trên server tối 17/12 (lần 2 bật `analyze abort -compare`, lần 3 bật `effort complete` 16 luồng).
   - *Tác động:* Nếu một trong hai job đạt 0 Abort thì mục LEC ở Chương 11 có thể cập nhật lên PASS không còn Abort. Nếu vẫn còn Abort thì giữ nguyên văn bản hiện tại (đã đủ chuẩn nộp).
2. **Xác nhận GLS 150 MHz góc min (6,666 ns, fast corner):**
   - *Hiện trạng:* Đã có GLS 100 MHz góc min 82/82 PASS và GLS 150 MHz góc max 85/85 PASS, còn GLS 150 MHz góc min đang chờ xác nhận.
   - *Tác động:* Ghi rõ trạng thái chờ xác nhận trong Chương 11 và Sheet `10_GLS`, không suy diễn PASS khi chưa có log.
3. **Thử nghiệm trần tần số 155 MHz (`s61`) và 160 MHz (`s59`):**
   - *Hiện trạng:* Job thăm dò trần tần số chạy nền trên server tối 17/12.
   - *Tác động:* Không đưa vào số liệu chính thức, chỉ dùng làm dẫn chứng trả lời câu hỏi phản biện "vì sao dừng ở 150 MHz".
4. **File report Genus riêng của netlist `s63` (tổng hợp ở 6,3 ns):**
   - *Hiện trạng:* Số liệu thực tế sau layout/CTS/LEC của `s63eco3` đã xác minh là **4 206 DFF**, 142 ICG và 30 536 cell và macro (không tính filler), không dùng số 4 276 DFF của V2-12. File `syn/out_soc_s63eco3/{summary.txt,area.rpt,qor.rpt,timing.rpt}` chưa được kéo về laptop.
   - *Tác động:* Bổ sung thêm bảng chi tiết tổng hợp trước PnR vào Chương 7.
4. **Ảnh bản đồ nhiệt IR Drop (`ir_linear.gif`, `ir_limit.gif`) của `s63eco3`:**
   - *Hiện trạng:* Đã có đầy đủ file số liệu `VDD.main.rpt` và `VDD.layerbased_ir.rpt`, chưa kéo file ảnh GIF bản đồ nhiệt của riêng `s63eco3` (trước đây backup chỉ nén report chữ và database).
   - *Tác động:* Tăng tính trực quan cho Chương 10 và Slide phần IR Drop.
5. **File `power.rpt` chi tiết từng khối ở 150 MHz:**
   - *Hiện trạng:* Đã có `summary.md` đầy đủ 3 thành phần (Leakage, Internal, Switching, Energy) ở 150 MHz và 3 file `power.rpt` chi tiết ở 100 MHz.
   - *Tác động:* Nếu cần bảng phân tách công suất theo từng phân hệ ở đúng 150 MHz thì kéo thêm 3 file `power.rpt` này.
