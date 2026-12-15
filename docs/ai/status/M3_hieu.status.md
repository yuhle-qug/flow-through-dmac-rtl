# Nhật ký Trạng thái AI — M3: Nguyễn Đăng Hiếu

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M3` — Nguyễn Đăng Hiếu (`Bus Ownership & System Arbiter`)
- **Nhánh đang làm:** `chưa tạo nhánh (chuẩn bị feat/m3-bus-interface-arbiter)`
- **Mốc hiện tại:** `M1 -> M4` (Thiết kế `dma_bus_interface.v`, `bus_arbiter.v`, `cpu_bus_master.v`)
- **Module RTL đã sẵn sàng ghép:** *(Chưa có — chuẩn bị viết `dma_bus_interface.v`)*
- **Trạng thái kiểm thử gần nhất:** `NOT_RUN`
- **Lời nhắn nhanh cho đồng đội:** `@M4 @M5` Tên module giao diện Bus đã chốt là `dma_bus_interface` (`rtl/dma_bus_interface.v`) để tương thích cờ `-g2012` của SystemVerilog.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing (1-word), chính sách Trọng tài Bus chống đói CPU và quy tắc `BUS_TIMEOUT` tại `docs/spec/03_BUS_AND_HANDSHAKE.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M3-1]** Viết `rtl/dma_bus_interface.v` tách bạch `task_active` khỏi `bus_granted`, hỗ trợ cả Burst và Cycle Stealing (chờ `hlda == 0` trước khi xin lại bus) kèm bộ đếm `BUS_TIMEOUT`.
- [ ] **[M3-2]** Viết `tb/models/bus_arbiter.v` (ghép kênh CPU/DMAC xuống RAM, không thu hồi grant giữa giao dịch, ưu tiên CPU ít nhất 1 giao dịch giữa 2 lần Cycle Stealing).
- [ ] **[M3-3]** Viết `tb/models/cpu_bus_master.v` phát workload thưa/liên tục và đo `stat_bus_stall_cycles`, `stat_max_req_latency`.
- [ ] **[M3-4]** Viết `tb/tests/tb_bus_arb_unit.v` kiểm chứng `T12, T13, T19`.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 3 (Đối sánh các kiến trúc DMAC, lý do chọn Flow-Through & giao thức Trọng tài Bus).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp:** Khi viết `tb_bus_arb_unit.v`, dùng `tb/models/sync_ram_wait.v` của `@M1` (hoặc RAM stub nhỏ nếu nhánh của M1 chưa merge lên `main`).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M3_HIEU_BUS_INTERFACE_ARB.md` và khóa giao diện cổng `v1.0`.
