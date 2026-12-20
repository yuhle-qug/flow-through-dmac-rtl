# Nhật ký Trạng thái AI — M3: Nguyễn Đăng Hiếu

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M3` — Nguyễn Đăng Hiếu (`Bus Ownership & System Arbiter`)
- **Nhánh đang làm:** `feat/m3-bus-interface-arbiter`
- **Mốc hiện tại:** M1 — đã kiểm thử riêng phần bus M3.
- **Module RTL đã sẵn sàng ghép:** `dma_bus_interface` và hai model CPU, arbiter.
- **Trạng thái kiểm thử gần nhất:** PASS unit T12, T13 (giao diện, cả khởi động lại), T19 (RAM giả lập chờ 0 và 3 chu kỳ). Log local `build/m3.log`.
- **Lời nhắn nhanh cho đồng đội:** @M4 @M5 Khi ghép top cần xác nhận xung commit và CSR BUSY/ERROR/ERROR_CODE=3 khi timeout.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing (1-word), chính sách Trọng tài Bus chống đói CPU và quy tắc `BUS_TIMEOUT` tại `docs/spec/03_BUS_AND_HANDSHAKE.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [x] **[M3-1]** Viết `rtl/dma_bus_interface.v` tách bạch `task_active` khỏi `bus_granted`, hỗ trợ cả Burst và Cycle Stealing (chờ `hlda == 0` trước khi xin lại bus) kèm bộ đếm `BUS_TIMEOUT`.
- [x] **[M3-2]** Viết `tb/models/bus_arbiter.v` (ghép kênh CPU/DMAC xuống RAM, không thu hồi grant giữa giao dịch, ưu tiên CPU ít nhất 1 giao dịch giữa 2 lần Cycle Stealing).
- [x] **[M3-3]** Viết `tb/models/cpu_bus_master.v` phát workload thưa/liên tục và đo `stat_bus_stall_cycles`, `stat_max_req_latency`.
- [x] **[M3-4]** Viết `tb/tests/tb_bus_arb_unit.v` kiểm chứng `T12, T13, T19`.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 3 (Đối sánh các kiến trúc DMAC, lý do chọn Flow-Through & giao thức Trọng tài Bus).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp:** Khi viết `tb_bus_arb_unit.v`, dùng `tb/models/sync_ram_wait.v` của `@M1` (hoặc RAM stub nhỏ nếu nhánh của M1 chưa merge lên `main`).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M3_HIEU_BUS_INTERFACE_ARB.md` và khóa giao diện cổng `v1.0`.
- **2026-12-20:** Viết bốn file M3. `iverilog -g2012 -Wall -s tb_bus_arb_unit -o build/m3.vvp rtl/dma_bus_interface.v tb/models/bus_arbiter.v tb/models/cpu_bus_master.v tb/tests/tb_bus_arb_unit.v` và `vvp build/m3.vvp` thoát 0. T12 chờ RAM 5 chu kỳ, T13 cấp cạnh 63/64 và timeout cạnh 64, T19 sao chép 8 word. Chờ tích hợp với M1/M2/M4/M5.
- **2026-12-20:** Chạy lại unit test trên bộ mã M3 trước khi commit. Icarus Verilog và vvp thoát 0, T12/T13/T19 PASS trong phạm vi mô phỏng riêng. Bước tiếp theo là kiểm tra CSR và RAM thật khi tích hợp.
- **2026-12-20:** Giữ yêu cầu START mới trong lúc chờ HLDA cũ hạ sau khi kết thúc. Kiểm thử khởi động lại sau abort và tranh chấp khi RAM chờ 3 chu kỳ. Chạy lại iverilog -g2012 -Wall và vvp như trên, thoát 0. T12/T13/T19 PASS ở cấp unit.
