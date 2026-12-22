# Nhật ký Trạng thái AI — M5: Lê Quang Huy (Nhóm trưởng)

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M5` — Lê Quang Huy (`Top Integration, Verification Lead & Team Coordinator`)
- **Nhánh đang làm:** `main@db67df2`, đã đồng bộ với `origin/main`. PR #17 cập nhật số liệu Chương 6, PR #18 và #19 bổ sung bản thảo Chương 3 và Chương 2.
- **Mốc hiện tại:** `M5 = DONE` theo `MILESTONE_BOARD.md`. `M6 = IN_PROGRESS`. Bản thảo đủ sáu chương trên `origin/main`, chờ tích hợp báo cáo và slide cuối.
- **Tài liệu sẵn có:** Slide Beamer Nhóm 10 cục bộ gồm bảy mục và 40 trang trong `overleaf_report/`. Giữ mục lục hai cột và bổ sung các tín hiệu bus, phần tử RTL cơ sở cùng trạng thái khi nhường bus từ phần đóng góp của M1 và M3.
- **Trạng thái kiểm thử gần nhất:** Trên `main@e20b65f`, regression 21/21, benchmark 75/75, demo 4/4 và vẽ đủ 3 PNG, mã thoát `0`. Bốn bộ unit test đạt trên `main@9ffa3fa`.
- **Lời nhắn nhanh cho đồng đội:** `@M1` Đã đối chiếu đủ sáu dòng Bảng 6.2 của PR #17 với slide và CSV `e20b65f`. `@M2` và `@M3` đã có bản thảo Chương 2 và 3 trên `main`, có thể ghép vào báo cáo chung.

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
- [x] **[M5 — Chốt mốc]** Đồng bộ `MILESTONE_BOARD.md` với PR #11, #12 và #13 đã merge và kết quả nghiệm thu `9ffa3fa`.
- [x] **[M6 — Số liệu CPU trong Chương 6]** Chạy lại benchmark sau PR #15, xuất CSV từ `e20b65f` và đối chiếu Bảng 6.2 cùng các slide benchmark trong bản rà soát.
- [ ] **[M6 — Finalize]** Tích hợp nội dung Chương 6 đã rà soát cùng Chương 2 và 3, điền tên GV hướng dẫn ở `main.tex`, đồng bộ bản cuối lên Overleaf, diễn tập demo và gắn tag `v1.0-final`.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- Toàn bộ hướng dẫn bàn giao chi tiết, thứ tự merge PR và mẫu tin nhắn gửi từng người nằm tại `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`.
- **Phụ thuộc báo cáo:** `@M2` nhánh `docs/m2-chapter2-draft` đã có cập nhật tiến độ CSR và đang chuẩn bị nội dung Chương 2. `@M3` phụ trách Chương 3. PR #10 của M2 đã hoàn tất `STATUS W1C` và mở khóa bước 4 của demo.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** `72e6440` — khóa đặc tả & giao thức đa AI.
- **Phiên 2 & 3 (M5 Infrastructure):** `7c48daa`, `15cdf03` → đã merge vào `main` qua PR #8 (`87393bc`).
- **Phiên 4 (2026-12-21 — Tích hợp M1..M5, Hardening & Bàn giao M5 → M6):** Pull `main` (`87393bc`), chạy baseline & 3 unit test M1/M3/M4 (tất cả PASS trừ Demo S4 W1C của M2); tạo nhánh `feat/m5-hardening-benchmark-handoff`, bổ sung 3 điểm hardening từ M4, chạy `run_regression.ps1` (`REG_EXIT=0`, 21/21 PASS, self-test 9/9) và `run_benchmark.ps1` (`BENCH_EXIT=0`, 75/75 PASS); cập nhật `MILESTONE_BOARD.md`, `CH5_VERIFICATION_DRAFT.md`, tạo `TEAM_HANDOFF_M5_TO_M6.md`.
- **Phiên 5 (2026-12-21 — Pull `c8ae76b`, Demo 4/4 PASS & Slide Beamer Overleaf 6 chương):** Pull `origin/main` (`c8ae76b`, gồm PR #9 của M5 và PR #10 `STATUS W1C` + `tb_csr_unit.v` của M2). Xác minh `tb_csr_unit.v` PASS 7/7 (`-g2012 -Wall`, 0 cảnh báo) và `scripts/run_live_demo.ps1` PASS 4/4 bước (`MON_ERR=0, SB_ERR=0`, exit 0). Thêm `overleaf_report/` vào `.gitignore`, soạn đủ 6 chương + Kết luận/Tài liệu tham khảo trên template Beamer Overleaf (với 3 biểu đồ `pgfplots` trích số liệu thật từ `benchmark_results.csv`), biên dịch sạch PDF bằng `pdflatex`.
- **Phiên 6 (2026-12-22 — Đồng bộ PR của M1 và rà tiến độ):** Fast-forward `main` từ `85358ea` lên `9ffa3fa`. Xác nhận PR #11 (Chương 1), #12 (script và biểu đồ), #13 (Chương 6) đã merge. Chạy `iverilog -g2012 -Wall` và `vvp` cho bốn unit test trên bản sao `85358ea`. Regression 21/21, benchmark 75/75, demo 4/4 đều đạt. So sánh xác nhận RTL, testbench và script mô phỏng giống nhau giữa hai commit. Chạy script vẽ biểu đồ từ `9ffa3fa` trên CSV vừa sinh và nhận đủ 3 PNG. Log và kết quả lần chạy lưu trong `build/status-review-85358ea-c5fa83e6/`.
- **Phiên 7 (2026-12-22 — Nghiệm thu và chốt M5):** Chạy lại 4 bộ unit test với `iverilog -g2012 -Wall` và `vvp`, regression, benchmark và demo trên bản sao `9ffa3fa`. Các lượt chạy đạt 4/4 bộ unit test, 21/21 dòng regression, 75/75 cấu hình benchmark, 4/4 bước demo và sinh đủ 3 biểu đồ, mã thoát `0`. Log và kết quả lưu trong `build/m5-close-9ffa3fa-2436227a/`. Cập nhật bảng tiến độ `M5 = DONE`, `M6 = IN_PROGRESS`.
- **Phiên 8 (2026-12-22 — Đối chiếu độ trễ CPU cuối benchmark):** Tái lập Burst `LEN=128, w=3, CONTINUOUS` với max 5 chu kỳ và stall 1028. Trace xác nhận yêu cầu cuối còn treo, có 1027 chu kỳ stall. Sửa `DMAC_tb.v` đợi yêu cầu hoàn tất trước khi lấy chỉ số. Trace mới ghi max 1031 chu kỳ và bài kiểm tra bỏ đoạn chờ xác nhận guard phát hiện lỗi. Chạy lại 75/75 cấu hình, 21/21 lượt regression và demo 4/4. So với lần chạy gốc trên `9ffa3fa`, các cột độ trễ trung bình, độ trễ cực đại và số lần đổi chủ thay đổi lần lượt ở 41, 12 và 5 cấu hình. CSV đo lại, log, VCD và patch lưu trong `build/benchmark-cpu-drain-9ffa3fa-fbd3c7ef/` trên nền `9ffa3fa`.
- **Phiên 9 (2026-12-22 — Cập nhật benchmark sau merge):** Pull `main` lên `e20b65f`, xác nhận PR #15 và #14 đã merge. Xuất lại `results/benchmark/benchmark_results.csv` từ `e20b65f` với 75/75 cấu hình. Regression 21/21, demo 4/4 và vẽ 3 PNG trên bản sao cùng commit, mã thoát `0`. Đối chiếu Bảng 6.2 và các slide benchmark. Bản rà soát Chương 6, bản Beamer và log nằm trong `build/m6-benchmark-e20b65f/` để tích hợp vào tài liệu chung.
- **Phiên 10 (2026-12-22 — Cập nhật slide Nhóm 10):** Sắp xếp lại Beamer theo bảy mục, chuyển phần thuyết minh sang tiếng Việt và bổ sung sơ đồ bắt tay bus, đường dữ liệu, dạng sóng RAM cùng ví dụ từ mô phỏng. Dùng CSV đo trên `e20b65f`, biên dịch PDF cục bộ và chạy lại demo trên `ed86c3b` đạt 4/4 bước.
- **Phiên 11 (2026-12-22 — Bổ sung nội dung slide):** Thêm tám trang giải thích và kết quả, đối chiếu bản thảo Chương 2–3 trên `origin/main` với log hồi quy và CSV benchmark từ `e20b65f`. Biên dịch Beamer 29 trang và chạy lại demo trên `ed86c3b`, đạt 4/4 bước.
- **Phiên 12 (2026-12-22 — Đối chiếu Chương 6 sau PR #17):** Pull `main` lên `db67df2`. Đối chiếu tự động sáu cấu hình `LEN=128`, tải CPU liên tục giữa Bảng 6.2, slide và CSV 75 cấu hình đo trên `e20b65f`. Cả sáu dòng khớp ở thời gian DMA, độ trễ CPU trung bình và cực đại. Các file RTL, testbench, script và CSV không đổi sau lần cập nhật số liệu.
- **Phiên 13 — Chỉnh slide thuyết trình:** Khôi phục bố cục mục lục và kiểm tra đủ bảy trang chuyển mục. Thêm lời giải thích cho sơ đồ kiến trúc, cài đặt lõi, kiểm thử và cách đọc số liệu. Lược phần trình bày về lỗi, giữ ba tình huống truyền dữ liệu trên slide demo. Biên dịch PDF 38 trang và chạy bộ demo kiểm chứng, đạt 4/4 bước.
- **Phiên 14 — Đối chiếu đóng góp Chương 1 và 3 trên Overleaf:** Rà các commit `9561dae`, `c0497d8`, `fcba3af`, `76b8d5a`. Bổ sung hai slide về các nhóm tín hiệu bus và các khối RTL cơ sở, làm rõ tiến độ khi nhường bus. Biên dịch và rà PDF 40 trang với bảy mục lục chuyển mục. Chạy lại demo đạt 4/4 bước.
