# Nhật ký Trạng thái AI — M1: Nguyễn Thị Minh Thúy

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M1` — Nguyễn Thị Minh Thúy (`Bus/Memory Adapter & Benchmark`)
- **Nhánh đang làm:** `chưa tạo nhánh (chuẩn bị feat/m1-mem-adapter-ram)`
- **Mốc hiện tại:** `M1` (Thiết kế khối cơ sở & RAM model)
- **Module RTL đã sẵn sàng ghép:** *(Chưa có — đang chuẩn bị viết `regn.v`, `counter_n.v`, `dmac_mem_adapter.v`)*
- **Trạng thái kiểm thử gần nhất:** `NOT_RUN`
- **Lời nhắn nhanh cho đồng đội:** `@M4` Mình sẽ ưu tiên xong `regn.v` và `counter_n.v` trước tiên để bạn gọi trong `datapath.v` theo đúng cổng Mục 1 của `04_MODULE_INTERFACES.md`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Thống nhất hợp đồng cổng cho `regn`, `counter_n`, `dmac_mem_adapter` và `sync_ram_wait` tại `docs/spec/04_MODULE_INTERFACES.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M1-1]** Viết `rtl/regn.v` và `rtl/counter_n.v` hỗ trợ tham số hóa `WIDTH` chuẩn.
- [ ] **[M1-2]** Viết `rtl/dmac_mem_adapter.v` khóa tín hiệu theo `bus_granted` và chuyển đổi cực tính `mem_rd_n`/`mem_wr_n`.
- [ ] **[M1-3]** Viết `tb/models/sync_ram_wait.v` hỗ trợ cả `cfg_latency = 0` và `cfg_latency > 0` kèm hủy yêu cầu treo khi mất request.
- [ ] **[M1-4]** Viết `tb/tests/tb_mem_subsys_unit.v` kiểm chứng `T08, T09, T10` cấp phân hệ và chạy `iverilog -g2012 -Wall`.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 1 (PIO vs DMA, cấu trúc 3 đường Bus hệ thống).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Gửi đi:** `@M4 (Đức Mạnh)` có thể code `datapath.v` song song ngay bây giờ bằng đúng prototype `regn` và `counter_n` trong `04_MODULE_INTERFACES.md`.
- **Đang chờ:** Ở mốc `M5`, chờ `benchmark_results.csv` từ `@M5 (Quang Huy)` để chạy `scripts/plot_benchmark.py` sinh biểu đồ thật cho Chương 6.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M1_THUY_BUS_ADAPTER_BENCH.md` và khóa giao diện cổng `v1.0`.
