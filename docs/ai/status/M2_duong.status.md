# Nhật ký Trạng thái AI — M2: Đặng Thị Thùy Dương

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M2` — Đặng Thị Thùy Dương (`CSR, Validation & Interrupts`)
- **Nhánh đang làm:** `docs/m2-chapter2-draft`
- **Mốc hiện tại:** Hoàn thành nhiệm vụ RTL và Unit Test thuộc mốc `M3`, PR đã được M5 merge vào `main`. Chuyển sang chuẩn bị báo cáo thuộc mốc `M6`.
- **Module RTL đã sẵn sàng tích hợp:** `dmac_cfg_check.v` và `Ctrl_reg_file.v` đã hoàn thiện theo đặc tả CSR và giao diện module đã khóa.
- **Trạng thái kiểm thử gần nhất:** Unit Test chính thức đạt PASS 7/7. Live Demo toàn hệ thống đạt PASS 4/4, MON_ERR=0, SB_ERR=0 trên nhánh cá nhân sau khi đồng bộ origin/main.
- **Lời nhắn nhanh cho đồng đội:** `@M5` Đã hoàn thiện STATUS W1C, IRQ, ưu tiên sự kiện phần cứng cùng cạnh và Unit Test CSR. Live Demo Step 4 đã PASS, bao gồm RANGE, MEM_TIMEOUT, IRQ, W1C Clear và Recovery. Sẵn sàng review và merge PR.
- **Mốc hiện tại:** `M6` — Hoàn thành bản thảo Chương 2, chuẩn bị bàn giao cho M5 review.
- **Trạng thái kiểm thử gần nhất:** CSR Unit Test PASS 7/7, Live Demo PASS 4/4. M5 đã xác nhận kết quả kiểm thử trên main.
- **Lời nhắn nhanh cho đồng đội:** `@M5` Đã hoàn thành bản thảo Chương 2, bao gồm nguyên lý DMA, các chế độ truyền, thiết kế CSR, Validator 9-bit, START/BUSY, W1C, IRQ và minh chứng kiểm thử.

---

## 2. Việc đã hoàn thành (Done)

- [x] **[M0]** Chốt bản đồ thanh ghi `0x0..0x9`, quy tắc `W1C`, `IRQ` và kiểm tra biên 9-bit tại `docs/spec/02_CSR_REGISTER_MAP.md`.

- [x] **[M1 - M2-1]** Hoàn thành `rtl/dmac_cfg_check.v`, bao gồm kiểm tra LEN = 0, RANGE bằng số học mở rộng 9-bit, OVERLAP và điều kiện cấu hình hợp lệ. Kiểm thử độc lập đạt 12/12 PASS.

- [x] **[M1 - M2-2, phần cơ bản]** Triển khai `rtl/Ctrl_reg_file.v`, bao gồm đọc/ghi CSR, tích hợp Validator, phát START một chu kỳ, bảo vệ cấu hình khi BUSY, xử lý DONE/ERROR và IRQ. Kiểm thử sơ bộ đạt 8/8 PASS.

- [x] **[M1 - Bàn giao]** Commit, push nhánh `feat/m2-csr-and-validator` và tạo Pull Request M1 cho M5 review.

- [x] **[M3 - M2-2, hoàn thiện CSR]** Hoàn thiện STATUS W1C, xóa DONE, ERROR và ERROR_CODE, xử lý ưu tiên sự kiện phần cứng khi trùng cạnh clock với thao tác W1C của CPU.

- [x] **[M3 - Kiểm thử sơ bộ]** Kiểm thử W1C đạt 8/8 PASS. Kiểm thử hồi quy Basic CSR sau khi bổ sung W1C đạt 8/8 PASS.

- [x] **[M3 - M2-3]** Hoàn thành `tb/tests/tb_csr_unit.v`, gồm các task đọc/ghi CSR, kiểm tra tự động, đếm xung START, giám sát trạng thái và Watchdog chống treo mô phỏng.

- [x] **[M3 - Unit Test chính thức]** Kiểm thử thành công toàn bộ 7 nhóm chức năng được phân công:
  - `T01` — Reset & CSR Readback: PASS.
  - `T02` — LEN = 0 ở cả Burst và Cycle Stealing: PASS.
  - `T06` — 9-bit RANGE và biên hợp lệ: PASS.
  - `T07` — OVERLAP và các vùng nhớ liền kề: PASS.
  - `T16` — Write/START Ignored While BUSY: PASS.
  - `T18` — IRQ Mask, W1C & Same-Edge Priority: PASS.
  - `T20` — Reserved CSR Read-Zero / Write-Ignore: PASS.

- [x] **[M3 - Bàn giao]** Commit, push nhánh `feat/m2-csr-w1c` và tạo Pull Request để M5 review.
- [x] **[B9 - Đồng bộ]** Đồng bộ nhánh cá nhân với phiên bản `origin/main` chứa các cập nhật hardening và benchmark của M5.
- [x] **[B9 - Unit Test]** Kiểm thử lại `tb_csr_unit.v` sau khi đồng bộ, kết quả PASS 7/7.
- [x] **[B9 - Integration]** Chạy Live Demo toàn hệ thống bằng `scripts/run_live_demo.ps1 -NoVcd`, kết quả PASS 4/4, MON_ERR=0, SB_ERR=0.
- [x] **[B9 - W1C Recovery]** Xác nhận Live Demo Step 4 hoạt động thành công, bao gồm phát hiện lỗi RANGE, MEM_TIMEOUT, IRQ, W1C Clear và khôi phục truyền dữ liệu.
- [x] **[M3 - Review & Merge]** Pull Request của nhánh `feat/m2-csr-w1c` đã được M5 merge vào `main`.
- [x] **[M5 - Xác nhận tích hợp]** Phối hợp cùng M5 chạy lại Top Regression và Live Demo trên nhánh `main` sau khi merge.
- [x] **[M6 - Báo cáo]** Hoàn thành bản thảo Chương 2 tại `docs/report/CH2_CSR_PROTOCOL_DRAFT.md`, gồm 7 mục, bảng biểu, sơ đồ, tài liệu tham khảo và minh chứng kiểm thử thực tế.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M6 - Bảo vệ]** Chuẩn bị nội dung thuyết trình và câu hỏi bảo vệ liên quan đến CSR, Validator, W1C và IRQ.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)

- **Trạng thái Unit Test:** Hoàn thành 7/7 nhóm kiểm thử chính thức thuộc phạm vi M2.

- **Gửi M5:** Các file cần review và tích hợp:
  - `rtl/dmac_cfg_check.v`
  - `rtl/Ctrl_reg_file.v`
  - `tb/tests/tb_csr_unit.v`

- **Giao diện module:** Không thay đổi tên cổng, độ rộng bit hoặc cực tính tín hiệu đã khóa tại `docs/spec/04_MODULE_INTERFACES.md`.

- **Phụ thuộc tích hợp:** Cần phối hợp với M5, M3 và M4 khi kết nối CSR với Bus Interface, DMA Core và Top-Level DMAC.

- **Lưu ý kiểm chứng:** Kết quả PASS 7/7 hiện tại là kết quả Unit Test độc lập của M2. Chưa xác nhận Top Regression, Scoreboard, giao dịch RAM hoặc Benchmark toàn hệ thống.

- **Lệnh kiểm thử chính thức:**
  - `iverilog -g2012 -Wall -s tb_csr_unit -o build/m2_csr.vvp rtl/dmac_cfg_check.v rtl/Ctrl_reg_file.v tb/tests/tb_csr_unit.v`
  - `vvp build/m2_csr.vvp`

- **@M5:** - **@M5:** PR CSR W1C và Unit Test đã được merge vào main. Live Demo đạt PASS 4/4 trên nhánh cá nhân trước khi merge. Đề nghị xác nhận kết quả Top Regression và Live Demo trên main sau khi tích hợp.
- **@M4:** Khối CSR và Validator đã hoàn thiện, giữ nguyên giao diện module đã khóa. Kiểm thử tích hợp với DMA Core trong Live Demo đã thành công.
- **Lưu ý kiểm thử:** Kết quả Live Demo PASS 4/4 được xác nhận trên nhánh cá nhân. Chưa xác nhận Top Regression đầy đủ sau khi merge phiên bản W1C vào main.

## 5. Lịch sử phiên (Session Log)

- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M2_DUONG_CSR_VALIDATION.md` và khóa giao diện cổng `v1.0`.

- **[B3]** Hoàn thành `dmac_cfg_check.v`, kiểm tra LEN = 0, RANGE và OVERLAP. Kiểm thử độc lập đạt 12/12 PASS.

- **[B4]** Triển khai các chức năng cơ bản của `Ctrl_reg_file.v`, tích hợp Validator và kiểm thử các chức năng CSR cơ bản. Kết quả 8/8 PASS.

- **[B5]** Kiểm tra bảng tiến độ nhóm, chạy lại kiểm thử B3 và B4, cập nhật nhật ký cá nhân, commit, push và tạo Pull Request bàn giao M1 cho M5 review.

- **[B6]** Tạo nhánh `feat/m2-csr-w1c`, bổ sung STATUS W1C, xóa ERROR_CODE và ưu tiên sự kiện phần cứng cùng cạnh clock. Kiểm thử W1C đạt 8/8 PASS; kiểm thử hồi quy Basic CSR đạt 8/8 PASS.

- **[B7]** Hoàn thành testbench chính thức `tb/tests/tb_csr_unit.v`. Bổ sung cơ chế Self-checking, Monitor, START pulse counter và Watchdog. Chạy mô phỏng bằng Icarus Verilog, đạt PASS 7/7 nhóm kiểm thử được giao: T01, T02, T06, T07, T16, T18 và T20.

- **[B8]** Chạy lại Unit Test chính thức, lưu kết quả mô phỏng, cập nhật nhật ký cá nhân và chuẩn bị bàn giao phiên bản M3 cho M5 review.

- **[B9]** Đồng bộ nhánh `feat/m2-csr-w1c` với `origin/main` tại commit `eea19a1`. Kiểm thử lại CSR Unit Test đạt PASS 7/7. Chạy Live Demo toàn hệ thống đạt PASS 4/4, MON_ERR=0, SB_ERR=0. Xác nhận xử lý thành công RANGE, MEM_TIMEOUT, IRQ, W1C Clear và Recovery tại Step 4. Chuẩn bị bàn giao kết quả tích hợp cho M5.

- **[B10 - Khởi tạo]** PR hoàn thiện CSR W1C và Unit Test đã được M5 merge vào main. Tạo nhánh `docs/m2-chapter2-draft` để cập nhật nhật ký cá nhân và triển khai bản thảo Chương 2.

- **[B11]** Hoàn thành bản thảo Chương 2 theo đề cương nhóm. Đối chiếu nội dung với đặc tả kỹ thuật, mã RTL và kết quả nghiệm thu CSR Unit Test 7/7, Live Demo 4/4. Chuẩn bị bàn giao cho M5 review và tích hợp báo cáo.