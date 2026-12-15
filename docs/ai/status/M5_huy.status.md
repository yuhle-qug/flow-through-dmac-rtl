# Nhật ký Trạng thái AI — M5: Lê Quang Huy (Nhóm trưởng)

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M5` — Lê Quang Huy (`Top Integration, Verification Lead & Team Coordinator`)
- **Nhánh đang làm:** `main (khởi tạo khung dự án M0)`
- **Mốc hiện tại:** `M0 hoàn tất -> Mở M1` (Chuẩn bị `rtl/DMAC.v`, `dmac_scoreboard.v`, `dmac_monitors.v`)
- **Module RTL đã sẵn sàng ghép:** *(Đang dựng khung `rtl/DMAC.v` và hạ tầng `tb/checkers/`)*
- **Trạng thái kiểm thử gần nhất:** `NOT_RUN`
- **Lời nhắn nhanh cho đồng đội:** `@M1 @M2 @M3 @M4` Toàn bộ hợp đồng cổng tại `docs/spec/04_MODULE_INTERFACES.md` đã khóa xong! Mọi người tạo nhánh `feat/m<x>-...` và bắt đầu triển khai module cùng unit test của mình nhé.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Hoàn tất cấu trúc thư mục dự án, đặc tả kỹ thuật `01..04`, ma trận kiểm thử `T01..T20`, đặc tả thực nghiệm, phân công 5 thành viên và giao thức đồng bộ đa AI trên GitHub.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M5-1]** Viết `rtl/DMAC.v` nối hoàn chỉnh các cổng theo `04_MODULE_INTERFACES.md` để sẵn sàng tích hợp ngay khi PR của M1..M4 gửi lên.
- [ ] **[M5-2]** Viết `tb/checkers/dmac_scoreboard.v` (ảnh chụp RAM 256-byte độc lập & đếm cạnh commit) và `tb/checkers/dmac_monitors.v` (giám sát 7 bất biến `INV-01..INV-07`).
- [ ] **[M5-3]** Viết khung `tb/DMAC_tb.v` và hai script tự động hóa `scripts/run_regression.ps1`, `scripts/run_benchmark.ps1`.
- [ ] **[Báo cáo]** Soạn khung Chương 5 (Kiến trúc môi trường kiểm chứng tự động Scoreboard & Monitors).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Điều phối:** Theo dõi PR đầu tiên từ `@M1..@M4` để thực hiện buổi ghép luồng truyền cơ bản ở cuối mốc `M1` và cập nhật `docs/ai/MILESTONE_BOARD.md`.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Hoàn thành thiết lập toàn bộ tài liệu kiến trúc, phân công 5 thành viên và hệ thống trạng thái AI không xung đột Git.
