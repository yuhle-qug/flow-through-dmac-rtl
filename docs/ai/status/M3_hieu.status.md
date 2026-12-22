# Nhật ký Trạng thái AI — M3: Nguyễn Đăng Hiếu

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M3` — Nguyễn Đăng Hiếu (`Bus Ownership & System Arbiter`)
- **Nhánh đang làm:** `docs/m3-chapter3-draft` trên nền `ed86c3b`.
- **Mốc hiện tại:** M6 — đã soạn `docs/report/CH3_BUS_ARBITRATION_DRAFT.md`, chờ review.
- **Module RTL đã sẵn sàng ghép:** `dma_bus_interface` và hai model CPU, arbiter.
- **Trạng thái kiểm thử gần nhất:** PASS unit T12/T13/T19 và top T19 riêng, SB_ERR=MON_ERR=0.
- **Lời nhắn nhanh cho đồng đội:** @M5 T19 top 16 byte, w=1 mất 70/175 chu kỳ. Benchmark 128 byte, w=3, CONTINUOUS có maxLat 1031/15.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing (1-word), chính sách Trọng tài Bus chống đói CPU và quy tắc `BUS_TIMEOUT` tại `docs/spec/03_BUS_AND_HANDSHAKE.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [x] **[M3-1]** Viết `rtl/dma_bus_interface.v` tách bạch `task_active` khỏi `bus_granted`, hỗ trợ cả Burst và Cycle Stealing (chờ `hlda == 0` trước khi xin lại bus) kèm bộ đếm `BUS_TIMEOUT`.
- [x] **[M3-2]** Viết `tb/models/bus_arbiter.v` (ghép kênh CPU/DMAC xuống RAM, không thu hồi grant giữa giao dịch, ưu tiên CPU ít nhất 1 giao dịch giữa 2 lần Cycle Stealing).
- [x] **[M3-3]** Viết `tb/models/cpu_bus_master.v` phát workload thưa/liên tục và đo `stat_bus_stall_cycles`, `stat_max_req_latency`.
- [x] **[M3-4]** Viết `tb/tests/tb_bus_arb_unit.v` kiểm chứng `T12, T13, T19`.
- [x] **[Báo cáo]** Soạn bản thảo Chương 3 (Đối sánh các kiến trúc DMAC, lý do chọn Flow-Through & giao thức Trọng tài Bus).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp:** Khi viết `tb_bus_arb_unit.v`, dùng `tb/models/sync_ram_wait.v` của `@M1` (hoặc RAM stub nhỏ nếu nhánh của M1 chưa merge lên `main`).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M3_HIEU_BUS_INTERFACE_ARB.md` và khóa giao diện cổng `v1.0`.
- **2026-12-20:** Viết bốn file M3. `iverilog -g2012 -Wall -s tb_bus_arb_unit -o build/m3.vvp rtl/dma_bus_interface.v tb/models/bus_arbiter.v tb/models/cpu_bus_master.v tb/tests/tb_bus_arb_unit.v` và `vvp build/m3.vvp` thoát 0. T12 chờ RAM 5 chu kỳ, T13 cấp cạnh 63/64 và timeout cạnh 64, T19 sao chép 8 word. Chờ tích hợp với M1/M2/M4/M5.
- **2026-12-20:** Chạy lại unit test trên bộ mã M3 trước khi commit. Icarus Verilog và vvp thoát 0, T12/T13/T19 PASS trong phạm vi mô phỏng riêng. Bước tiếp theo là kiểm tra CSR và RAM thật khi tích hợp.
- **2026-12-20:** Giữ yêu cầu START mới trong lúc chờ HLDA cũ hạ sau khi kết thúc. Kiểm thử khởi động lại sau abort và tranh chấp khi RAM chờ 3 chu kỳ. Chạy lại iverilog -g2012 -Wall và vvp như trên, thoát 0. T12/T13/T19 PASS ở cấp unit.
- **2026-12-21:** Merge PR #4. Chạy lại iverilog -g2012 -Wall và vvp trên main, T12/T13/T19 PASS (build/m3.log). Ghép thử 3f9f060 + M3 6ba388a + M2 e95ad19 + M5 15cdf03 trong build/check-m3-2eb26f. Unit M1/M3/M4 và run_regression.ps1 thoát 0, SB_ERR=MON_ERR=0, 20/20 seed PASS. Còn Chương 3 và kiểm thử lại sau tích hợp chính thức.
- **2026-12-21 (M6):** Soạn Chương 3. Chạy iverilog -g2012 -Wall và vvp với tb_bus_arb_unit gốc và bản tạm build/m3_real.v nối sync_ram_wait, không cảnh báo, exit 0 (build/tb_bus_arb_unit.v.log và build/m3_real.v.log). Chạy scripts/run_benchmark.ps1 trong build/ch3-d2a499 từ 85358ea, exit 0. Đối chiếu đủ 75 dòng. Còn review và đưa bản thảo vào main.
- **2026-12-22:** Cập nhật Chương 3 theo CSV e20b65f. iverilog -g2012 -Wall và vvp thoát 0, log build/tb_bus_arb_unit-T19.log và build/DMAC_tb-T19.log. Tách số chu kỳ truyền của T19 khỏi độ trễ CPU trong benchmark.
