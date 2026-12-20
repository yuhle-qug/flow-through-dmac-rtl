# Nhật ký Trạng thái AI — M1: Nguyễn Thị Minh Thúy

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M1` — Nguyễn Thị Minh Thúy (`Bus/Memory Adapter & Benchmark`)
- **Nhánh đang làm:** `feat/m1-mem-adapter-ram` (đã push, chờ review PR)
- **Mốc hiện tại:** `M1` (Thiết kế khối cơ sở & RAM model)
- **Module RTL đã sẵn sàng ghép:** `regn.v`, `counter_n.v`, `dmac_mem_adapter.v` và model `sync_ram_wait.v` (đạt unit test, chờ merge PR)
- **Trạng thái kiểm thử gần nhất:** `PASS` — `tb_mem_subsys_unit.v` 3386 check, exit 0; `iverilog 13.0 -g2012 -Wall` 0 cảnh báo. Chưa chạy tích hợp cấp top.
- **Lời nhắn nhanh cho đồng đội:** `@M4` `regn.v`, `counter_n.v` đã có trên nhánh này để dùng trong `datapath.v`, nhờ bạn review RTL. `@M5` Đã đủ 4 file của M1, nhờ bạn review `sync_ram_wait.v`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Thống nhất hợp đồng cổng cho `regn`, `counter_n`, `dmac_mem_adapter` và `sync_ram_wait` tại `docs/spec/04_MODULE_INTERFACES.md`.
- [x] **[M1-1]** Viết `rtl/regn.v` và `rtl/counter_n.v` hỗ trợ tham số hóa `WIDTH` chuẩn.
- [x] **[M1-2]** Viết `rtl/dmac_mem_adapter.v` khóa tín hiệu theo `bus_granted` và chuyển đổi cực tính `mem_rd_n`/`mem_wr_n`.
- [x] **[M1-3]** Viết `tb/models/sync_ram_wait.v` hỗ trợ cả `cfg_latency = 0` và `cfg_latency > 0` kèm hủy yêu cầu treo khi mất request.
- [x] **[M1-4]** Viết `tb/tests/tb_mem_subsys_unit.v` kiểm chứng `T08, T09, T10` cấp phân hệ và chạy `iverilog -g2012 -Wall`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[Báo cáo]** Thúy đọc duyệt bản thảo `docs/report/CH1_INTRODUCTION_DRAFT.md`, bổ sung lần xuất bản/năm/số trang tài liệu tham khảo.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Gửi đi:** `@M4 (Đức Mạnh)` có thể code `datapath.v` song song ngay bây giờ bằng đúng prototype `regn` và `counter_n` trong `04_MODULE_INTERFACES.md`.
- **Đang chờ:** Ở mốc `M5`, chờ `benchmark_results.csv` từ `@M5 (Quang Huy)` để chạy `scripts/plot_benchmark.py` sinh biểu đồ thật cho Chương 6.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M1_THUY_BUS_ADAPTER_BENCH.md` và khóa giao diện cổng `v1.0`.
- **Phiên 1 (2026-12-20):** Viết 4 module của M1 và `tb/tests/tb_mem_subsys_unit.v` đúng cổng đã khóa; cài Icarus Verilog 13.0. Unit test PASS 3386 check (exit 0, 0 cảnh báo), độ trễ 0/1/2/5/7/15; cài thử 6 lỗi vào bản sao, testbench bắt được 6/6. Đã push và mở PR. Tiếp theo: nháp Chương 1.
- **Phiên 1, tiếp (2026-12-20):** Soạn bản thảo Chương 1 trên nhánh `docs/m1-chapter1-draft`, đã mở PR riêng. Công thức PIO/DMA là mô hình ước lượng, chưa có số đo.
