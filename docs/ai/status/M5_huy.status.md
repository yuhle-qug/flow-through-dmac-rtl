# Nhật ký Trạng thái AI — M5: Lê Quang Huy (Nhóm trưởng)

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M5` — Lê Quang Huy (`Top Integration, Verification Lead & Team Coordinator`)
- **Nhánh đang làm:** `main` (đã merge PR #9 `eea19a1` và PR #10 `c8ae76b` của M2)
- **Mốc hiện tại:** `M6 (Demo 4/4 PASS, đủ 4/4 unit test M1..M4 PASS; đã hoàn thiện bộ slide Beamer 6 chương + Kết luận trên Overleaf)`
- **Module/Tài liệu sẵn sàng ghép:** `overleaf_report/` (bộ slide Beamer 16:9 đầy đủ 6 chương + Kết luận/Tham khảo, đã thêm vào `.gitignore`), `results/regression/regression_summary.csv` (21 dòng), `results/benchmark/benchmark_results.csv` (75 dòng), `docs/ai/MILESTONE_BOARD.md`, `docs/report/CH5_VERIFICATION_DRAFT.md`, `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`
- **Trạng thái kiểm thử gần nhất:** `PASS` — trên `main@c8ae76b`: `tb_csr_unit.v` (`M2`) **PASS 7/7** (`-g2012 -Wall`, `0` warning), **`run_live_demo.ps1` PASS 4/4 bước** (`MON_ERR=0, SB_ERR=0`, exit `0`), `run_regression.ps1` (`21/21 PASS`), `run_benchmark.ps1` (`75/75 PASS`).
- **Lời nhắn nhanh cho đồng đội:** `@M2` Cảm ơn Dương, PR #10 đã giúp `tb_csr_unit` PASS 7/7 và Live Demo đạt **4/4 PASS**! `@M1` Nhờ em merge `docs/m1-chapter1-draft` vào `main` và bổ sung `scripts/plot_benchmark.py` nếu cần ảnh PNG ngoài. `@M3` Nhờ hoàn thiện Ch.3 trên `main`.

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
- [x] **[Review & Verify PR #10 `M2`]** Pull `main@c8ae76b`, chạy `tb_csr_unit.v` (**PASS 7/7**, 0 warning `-Wall`) và `scripts/run_live_demo.ps1` (**PASS 4/4 bước**, `MON_ERR=0, SB_ERR=0`, exit `0`).
- [x] **[M6 — Slide Beamer Overleaf]** Thêm `overleaf_report/` vào `.gitignore`; hoàn thiện đủ 6 chương + Kết luận/Tài liệu tham khảo (`ch1_intro.tex`..`ch7_conclusion.tex`) kèm biểu đồ vector `pgfplots` trích trực tiếp từ `benchmark_results.csv` và biên dịch sạch bằng `pdflatex`.
- [ ] **[M6 — Finalize]** Push thay đổi lên Overleaf, điền tên GV hướng dẫn ở `main.tex`, chạy lại `run_regression.ps1` trên `main@c8ae76b` nếu cần cập nhật commit hash mới trong CSV và gắn tag `v1.0-final`.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- Toàn bộ hướng dẫn bàn giao chi tiết, thứ tự merge PR và mẫu tin nhắn gửi từng người nằm tại `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`.
- **Blocker duy nhất cho Demo 4/4:** `rtl/Ctrl_reg_file.v` (`@M2`) chưa cài đặt `STATUS W1C` (`// STATUS W1C will be implemented in B6.`).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** `72e6440` — khóa đặc tả & giao thức đa AI.
- **Phiên 2 & 3 (M5 Infrastructure):** `7c48daa`, `15cdf03` → đã merge vào `main` qua PR #8 (`87393bc`).
- **Phiên 4 (2026-12-21 — Tích hợp M1..M5, Hardening & Bàn giao M5 → M6):** Pull `main` (`87393bc`), chạy baseline & 3 unit test M1/M3/M4 (tất cả PASS trừ Demo S4 W1C của M2); tạo nhánh `feat/m5-hardening-benchmark-handoff`, bổ sung 3 điểm hardening từ M4, chạy `run_regression.ps1` (`REG_EXIT=0`, 21/21 PASS, self-test 9/9) và `run_benchmark.ps1` (`BENCH_EXIT=0`, 75/75 PASS); cập nhật `MILESTONE_BOARD.md`, `CH5_VERIFICATION_DRAFT.md`, tạo `TEAM_HANDOFF_M5_TO_M6.md`.
- **Phiên 5 (2026-12-21 — Pull `c8ae76b`, Demo 4/4 PASS & Slide Beamer Overleaf 6 chương):** Pull `origin/main` (`c8ae76b`, gồm PR #9 của M5 và PR #10 `STATUS W1C` + `tb_csr_unit.v` của M2). Xác minh `tb_csr_unit.v` PASS 7/7 (`-g2012 -Wall`, 0 cảnh báo) và `scripts/run_live_demo.ps1` PASS 4/4 bước (`MON_ERR=0, SB_ERR=0`, exit 0). Thêm `overleaf_report/` vào `.gitignore`, soạn đủ 6 chương + Kết luận/Tài liệu tham khảo trên template Beamer Overleaf (với 3 biểu đồ `pgfplots` trích số liệu thật từ `benchmark_results.csv`), biên dịch sạch PDF bằng `pdflatex`.
