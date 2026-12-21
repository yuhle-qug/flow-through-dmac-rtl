# Nhật ký Trạng thái AI — M5: Lê Quang Huy (Nhóm trưởng)

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M5` — Lê Quang Huy (`Top Integration, Verification Lead & Team Coordinator`)
- **Nhánh đang làm:** `feat/m5-hardening-benchmark-handoff` (PR #8 đã merge vào `main` tại `87393bc`)
- **Mốc hiện tại:** `M5 (Tích hợp M1..M5, hardening 3 điểm từ M4, xuất đủ CSV regression & benchmark, lập kế hoạch bàn giao M5 → M6)`
- **Module/Tài liệu sẵn sàng ghép:** `tb/checkers/dmac_monitors.v`, `tb/tests/tb_m5_checkers_self_test.v`, `tb/DMAC_tb.v`, `results/regression/regression_summary.csv` (21 dòng), `results/benchmark/benchmark_results.csv` (75 dòng), `docs/ai/MILESTONE_BOARD.md`, `docs/report/CH5_VERIFICATION_DRAFT.md`, `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`
- **Trạng thái kiểm thử gần nhất:** `PASS` — `run_regression.ps1` (`21/21 PASS`, `SB_ERR=0, MON_ERR=0`, self-test `9/9` lỗi tiêm vào, `-Wall` `0` warning, exit `0`) và `run_benchmark.ps1` (`75/75 PASS`, exit `0`). Riêng `run_live_demo.ps1` **PASS Step 1..3**, dừng ở Step 4 do `Ctrl_reg_file.v` (`M2`) chưa cài đặt `STATUS W1C`.
- **Lời nhắn nhanh cho đồng đội:** `@M1` Đã có `results/benchmark/benchmark_results.csv` thật (75 điểm), nhờ bạn merge `docs/m1-chapter1-draft` vào `main` và viết/chạy `scripts/plot_benchmark.py`. `@M2` **Ưu tiên cao nhất:** bổ sung `STATUS W1C` (`0x7`) vào `rtl/Ctrl_reg_file.v` để qua Step 4 Demo & `T18`, kèm `tb_csr_unit.v`. `@M4` Đã thêm đủ 3 góp ý (core-level `INV-01`, `T14` 63/64, `T15` 3 pha reset). Chi tiết tại `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Hoàn tất cấu trúc thư mục dự án, đặc tả kỹ thuật `01..04`, ma trận kiểm thử `T01..T20`, đặc tả thực nghiệm, phân công 5 thành viên và giao thức đồng bộ đa AI (`72e6440`).
- [x] **[M5-1..M5-4 & PR #8]** Hợp nhất `rtl/DMAC.v`, `dmac_scoreboard.v`, `dmac_monitors.v`, `DMAC_tb.v`, `tb_m5_checkers_self_test.v`, 3 script PowerShell và bản thảo Chương 5 vào `main` (`87393bc`).
- [x] **[M5-5 — Tích hợp toàn hệ thống]** Chạy baseline trên `main` (`87393bc`): `run_regression.ps1` PASS, `run_benchmark.ps1` PASS, `tb_mem_subsys_unit` (`M1`) PASS 3386 check, `tb_bus_arb_unit` (`M3`) PASS, `tb_core_wait` (`M4`) PASS 30/30; ghi nhận trung thực `run_live_demo.ps1` dừng ở Step 4 do thiếu `STATUS W1C` trong `Ctrl_reg_file.v` (`M2`).
- [x] **[M5-6 — Hardening theo phản hồi `M4`]**
  - Bổ sung cổng `core_req_valid`, `core_bus_granted` vào `dmac_monitors.v` để kiểm tra `req_valid -> bus_granted` ở mức core (`INV-01`) + thêm Fault 8 vào `tb_m5_checkers_self_test.v` (`9/9` phát hiện).
  - Thêm bộ chèn stall ngoài RAM trong `DMAC_tb.v` và nâng cấp `T14` kiểm tra đúng biên `63` (OK) vs `64` (`ERROR_CODE=4`, RD: `R=0/W=0`, WR: `R=1/W=0`, 0 ghi muộn, phục hồi sạch).
  - Bổ sung `T15` reset giữa giao dịch tại 3 pha (`Read-wait`, `Write-wait`, `Cycle Stealing Yield-bus`) kèm kiểm tra `INV-07` và `SB_PARTIAL_ABORT`.
- [x] **[M5-7 — Xuất CSV thật & Cập nhật Báo cáo/Điều phối]** Sinh `results/regression/regression_summary.csv` (`21/21 PASS`) và `results/benchmark/benchmark_results.csv` (`75/75 PASS`), cập nhật `docs/ai/MILESTONE_BOARD.md`, điền số liệu thật vào `docs/report/CH5_VERIFICATION_DRAFT.md`, và soạn `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[PR M5]** Commit, push nhánh `feat/m5-hardening-benchmark-handoff` và merge vào `main`.
- [ ] **[Review PR `M2`]** Ngay khi `@M2` mở PR bổ sung `STATUS W1C` + `tb_csr_unit.v`: review, merge vào `main`, sau đó chạy lại `run_regression.ps1` và `run_live_demo.ps1` để xác nhận **Demo 4/4 PASS**.
- [ ] **[M6]** Phối hợp gom Ch.1 (`@M1`), Ch.2 (`@M2`), Ch.3 (`@M3`), Ch.4 (`@M4`), Ch.5 (`@M5`), Ch.6 (`@M1 + @M5`), tổng hợp báo cáo PDF/slide Beamer và gắn tag `v1.0-final`.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- Toàn bộ hướng dẫn bàn giao chi tiết, thứ tự merge PR và mẫu tin nhắn gửi từng người nằm tại `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`.
- **Blocker duy nhất cho Demo 4/4:** `rtl/Ctrl_reg_file.v` (`@M2`) chưa cài đặt `STATUS W1C` (`// STATUS W1C will be implemented in B6.`).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** `72e6440` — khóa đặc tả & giao thức đa AI.
- **Phiên 2 & 3 (M5 Infrastructure):** `7c48daa`, `15cdf03` → đã merge vào `main` qua PR #8 (`87393bc`).
- **Phiên 4 (2026-12-21 — Tích hợp M1..M5, Hardening & Bàn giao M5 → M6):** Pull `main` (`87393bc`), chạy baseline & 3 unit test M1/M3/M4 (tất cả PASS trừ Demo S4 W1C của M2); tạo nhánh `feat/m5-hardening-benchmark-handoff`, bổ sung 3 điểm hardening từ M4, chạy `run_regression.ps1` (`REG_EXIT=0`, 21/21 PASS, self-test 9/9) và `run_benchmark.ps1` (`BENCH_EXIT=0`, 75/75 PASS); cập nhật `MILESTONE_BOARD.md`, `CH5_VERIFICATION_DRAFT.md`, tạo `TEAM_HANDOFF_M5_TO_M6.md`.
