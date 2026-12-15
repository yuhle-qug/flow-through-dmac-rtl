# Nhật ký Trạng thái AI — M2: Đặng Thị Thùy Dương

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M2` — Đặng Thị Thùy Dương (`CSR, Validation & Interrupts`)
- **Nhánh đang làm:** `chưa tạo nhánh (chuẩn bị feat/m2-csr-and-validator)`
- **Mốc hiện tại:** `M1 -> M3` (Thiết kế `dmac_cfg_check.v` và `Ctrl_reg_file.v`)
- **Module RTL đã sẵn sàng ghép:** *(Chưa có — chuẩn bị viết `dmac_cfg_check.v`, `Ctrl_reg_file.v`)*
- **Trạng thái kiểm thử gần nhất:** `NOT_RUN`
- **Lời nhắn nhanh cho đồng đội:** `@M3 @M4 @M5` Các cổng `cfg_mode, cfg_src, cfg_dst, cfg_len, task_start_pulse` và `hw_done_pulse/hw_err_pulse` sẽ tuân thủ chính xác Mục 2.2 của `04_MODULE_INTERFACES.md`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt bản đồ thanh ghi `0x0..0x9`, quy tắc `W1C`, `IRQ` và kiểm tra biên 9-bit tại `docs/spec/02_CSR_REGISTER_MAP.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M2-1]** Viết `rtl/dmac_cfg_check.v` kiểm tra tổ hợp `LEN == 0`, tràn địa chỉ 9-bit (`RANGE`) và giao đoạn (`OVERLAP`).
- [ ] **[M2-2]** Viết `rtl/Ctrl_reg_file.v` đầy đủ đọc/ghi Slave CPU, xung `task_start_pulse` 1 chu kỳ, khóa cấu hình khi `busy == 1`, cờ `STATUS` `W1C` ưu tiên sự kiện phần cứng cùng cạnh và đường `irq`.
- [ ] **[M2-3]** Viết `tb/tests/tb_csr_unit.v` kiểm chứng tự động 7 ca `T01, T02, T06, T07, T16, T18, T20` với `iverilog -g2012 -Wall`.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 2 (4 giai đoạn DMA, bảng so sánh chế độ truyền, thiết kế Register Map & IRQ).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Không bị chặn (Unblocked):** Toàn bộ khối CSR và Unit Test CSR có thể code và chạy `PASS` độc lập 100% mà không cần đợi module của thành viên khác!

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M2_DUONG_CSR_VALIDATION.md` và khóa giao diện cổng `v1.0`.
