# Nhật ký Trạng thái AI — M2: Đặng Thị Thùy Dương

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M2` — Đặng Thị Thùy Dương (`CSR, Validation & Interrupts`)
- **Nhánh đang làm:** `feat/m2-csr-and-validator`
- **Mốc hiện tại:** `M1` - Triển khai các khối cơ sở của M2.
- **Module RTL đã sẵn sàng ghép:** `dmac_cfg_check.v` đã hoàn thành và kiểm thử độc lập. `Ctrl_reg_file.v` đã triển khai các chức năng cơ bản, sẵn sàng bàn giao để review tại mốc M1. Phần W1C sẽ được hoàn thiện tại mốc M3.
- **Trạng thái kiểm thử gần nhất:** `PASS 12/12` đối với Configuration Validator và `PASS 8/8` đối với Basic CSR, kiểm thử sơ bộ bằng Icarus Verilog. Chưa thực hiện đầy đủ ma trận kiểm thử chính thức.
- **Lời nhắn nhanh cho đồng đội:** `@M5` Đã hoàn thành module kiểm tra tham số và các chức năng CSR cơ bản, giữ nguyên giao diện đã khóa. Sẵn sàng tạo Pull Request bàn giao mốc M1 để review.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt bản đồ thanh ghi `0x0..0x9`, quy tắc `W1C`, `IRQ` và kiểm tra biên 9-bit tại `docs/spec/02_CSR_REGISTER_MAP.md`.
- [x] **[M1 - M2-1]** Hoàn thành `rtl/dmac_cfg_check.v`, kiểm tra LEN = 0, RANGE bằng số học mở rộng 9-bit và OVERLAP. Kiểm thử độc lập đạt 12/12 PASS.
- [x] **[M1 - M2-2, phần cơ bản]** Triển khai `rtl/Ctrl_reg_file.v`, bao gồm đọc/ghi thanh ghi CSR, tích hợp module kiểm tra tham số, phát xung `task_start_pulse` một chu kỳ, khóa cấu hình khi BUSY, xử lý LEN = 0, RANGE, OVERLAP, sự kiện DONE/ERROR từ phần cứng và IRQ cơ bản. Kiểm thử sơ bộ đạt 8/8 PASS.
- [x] **[M1 - Kiểm thử trước bàn giao]** Chạy lại mô phỏng hai module bằng Icarus Verilog, kết quả Configuration Validator PASS 12/12 và Basic CSR PASS 8/8. Không thay đổi giao diện module đã khóa.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M1 - Bàn giao]** Commit, push nhánh `feat/m2-csr-and-validator` và tạo Pull Request để M5 review.
- [ ] **[M2-2 - Hoàn thiện tại M3]** Hoàn thiện cơ chế STATUS W1C, kiểm tra ưu tiên sự kiện phần cứng khi xảy ra đồng thời với thao tác W1C của CPU, kiểm tra đầy đủ ERROR_CODE và IRQ.
- [ ] **[M2-3]** Viết `tb/tests/tb_csr_unit.v` kiểm chứng tự động 7 ca `T01, T02, T06, T07, T16, T18, T20` với `iverilog -g2012 -Wall`.
- [ ] **[Tích hợp]** Phối hợp với M5 để review và tích hợp các module CSR vào hệ thống DMAC.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 2 (4 giai đoạn DMA, bảng so sánh chế độ truyền, thiết kế Register Map & IRQ).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Không bị chặn (Unblocked):** Có thể tiếp tục hoàn thiện khối CSR và xây dựng Unit Test CSR độc lập mà không cần đợi module của thành viên khác.
- **Gửi M5:** Bàn giao `rtl/dmac_cfg_check.v` và phiên bản cơ bản của `rtl/Ctrl_reg_file.v` tại mốc M1 để review.
- **Giao diện module:** Giữ nguyên giao diện đã khóa tại `docs/spec/04_MODULE_INTERFACES.md`.
- **Lưu ý tích hợp:** Phần W1C và kiểm thử chính thức theo ma trận của nhóm chưa hoàn thành. Hai bộ testbench hiện tại được sử dụng để kiểm thử sơ bộ và chưa được đưa vào repository chung.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M2_DUONG_CSR_VALIDATION.md` và khóa giao diện cổng `v1.0`.

- **[B3]** Hoàn thành module `dmac_cfg_check.v`. Biên dịch bằng `iverilog -g2012 -Wall`, chạy testbench độc lập bằng `vvp`, kết quả 12/12 PASS, exit code 0. Tiếp theo: triển khai khối thanh ghi `Ctrl_reg_file.v`.

- **[B4]** Triển khai các chức năng cơ bản của module `Ctrl_reg_file.v` và tích hợp `dmac_cfg_check.v`. Kiểm thử 8 nhóm chức năng: Reset và CSR Readback, Configuration Read/Write, START và BUSY Protection, Hardware DONE và IRQ, Zero-length Transfer, RANGE Error, OVERLAP Error, Hardware Error và IRQ Mask. Kết quả 8/8 PASS. Phần W1C và kiểm thử ưu tiên cùng cạnh sẽ được hoàn thiện ở bước tiếp theo.

- **[B5]** Kiểm tra bảng tiến độ `MILESTONE_BOARD.md` trên `origin/main`, xác nhận phạm vi bàn giao M1 và kế hoạch hoàn thiện CSR tại M3. Chạy lại kiểm thử B3 và B4, kết quả lần lượt PASS 12/12 và PASS 8/8. Cập nhật nhật ký cá nhân, chuẩn bị commit, push và tạo Pull Request cho M5 review.