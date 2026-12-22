# Nhật ký Trạng thái AI — M1: Nguyễn Thị Minh Thúy

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M1` — Nguyễn Thị Minh Thúy (`Bus/Memory Adapter & Benchmark`)
- **Nhánh đang làm:** `docs/m1-chapter6-draft` (bản thảo Ch.6, tách từ `feat/m1-plot-benchmark`); PR #11 (Ch.1) và PR #12 (biểu đồ) chờ merge vào `main`
- **Mốc hiện tại:** `M5` (biểu đồ benchmark) → `M6` (Chương 1, Chương 6)
- **Module RTL đã sẵn sàng ghép:** `regn.v`, `counter_n.v`, `dmac_mem_adapter.v`, `sync_ram_wait.v` đã có trên `main` (PR #2)
- **Trạng thái kiểm thử gần nhất:** `tb_mem_subsys_unit.v` PASS 3386 check (exit 0). `scripts/plot_benchmark.py` chạy OK trên `benchmark_results.csv` 75 dòng (đều pass=1), sinh đủ 3 PNG theo `02_BENCHMARK_SPEC.md` mục 4.
- **Lời nhắn nhanh cho đồng đội:** `@M5` Nhờ review và merge PR #11 (PR #3 cũ đã merge nhầm vào `feat/m1-mem-adapter-ram` nên Ch.1 chưa có trên `main`) và PR #12 (3 biểu đồ cho Ch.6). Lưu ý: `cycles_per_word` trong CSV chưa tính `cfg_cycles`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Thống nhất hợp đồng cổng cho `regn`, `counter_n`, `dmac_mem_adapter` và `sync_ram_wait` tại `docs/spec/04_MODULE_INTERFACES.md`.
- [x] **[M1-1]** Viết `rtl/regn.v` và `rtl/counter_n.v` hỗ trợ tham số hóa `WIDTH` chuẩn.
- [x] **[M1-2]** Viết `rtl/dmac_mem_adapter.v` khóa tín hiệu theo `bus_granted` và chuyển đổi cực tính `mem_rd_n`/`mem_wr_n`.
- [x] **[M1-3]** Viết `tb/models/sync_ram_wait.v` hỗ trợ cả `cfg_latency = 0` và `cfg_latency > 0` kèm hủy yêu cầu treo khi mất request.
- [x] **[M1-4]** Viết `tb/tests/tb_mem_subsys_unit.v` kiểm chứng `T08, T09, T10` cấp phân hệ và chạy `iverilog -g2012 -Wall`.
- [x] **[M5-plot]** Viết `scripts/plot_benchmark.py`, sinh `fig_cycles_per_word_vs_len.png`, `fig_cpu_max_latency_vs_mode.png`, `fig_throughput_vs_ram_wait.png` (PR #12).
- [x] **[Báo cáo]** Mở lại PR #11 đưa Chương 1 vào `main`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[Báo cáo]** Bổ sung lần xuất bản/năm/số trang tài liệu tham khảo trong `CH1_INTRODUCTION_DRAFT.md`.
- [x] **[M6]** Bản thảo Chương 6 `docs/report/CH6_PERFORMANCE_DRAFT.md` (chờ Thúy đọc duyệt). Chi phí cấu hình đưa vào Bảng 6.1 thay vì vẽ thêm đường.
- [ ] **[M6]** Chạy lại `run_benchmark.ps1` trên commit cuối trước khi nộp (CSV hiện ghi `87393bc`).
- [ ] **[M6]** Nhờ `@M5` kiểm tra điểm đo Burst `w=3`: `cpu_req_latency_max=5` mâu thuẫn với `cpu_bus_stall_cycles=1028`.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Gửi đi:** `@M4 (Đức Mạnh)` có thể code `datapath.v` song song ngay bây giờ bằng đúng prototype `regn` và `counter_n` trong `04_MODULE_INTERFACES.md`.
- **Đang chờ:** Ở mốc `M5`, chờ `benchmark_results.csv` từ `@M5 (Quang Huy)` để chạy `scripts/plot_benchmark.py` sinh biểu đồ thật cho Chương 6.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M1_THUY_BUS_ADAPTER_BENCH.md` và khóa giao diện cổng `v1.0`.
- **Phiên 1 (2026-12-20):** Viết 4 module của M1 và `tb/tests/tb_mem_subsys_unit.v` đúng cổng đã khóa; cài Icarus Verilog 13.0. Unit test PASS 3386 check (exit 0, 0 cảnh báo), độ trễ 0/1/2/5/7/15; cài thử 6 lỗi vào bản sao, testbench bắt được 6/6. Đã push và mở PR. Tiếp theo: nháp Chương 1.
- **Phiên 2 (2026-12-22):** Gộp `main@85358ea`. Phát hiện Ch.1 chưa lên `main` nên mở PR #11. Viết `plot_benchmark.py` và sinh 3 biểu đồ, mở PR #12.
- **Phiên 2, tiếp (2026-12-22):** Soạn bản thảo Chương 6 trên nhánh `docs/m1-chapter6-draft` từ CSV 75 điểm. Burst khớp `2(1+w)·LEN+6`, hòa vốn với PIO tại `LEN>2,75` mọi `w`. Phát hiện số đo bất thường Burst `w=3` và `cfg_cycles=5` ghi cố định trong testbench.
