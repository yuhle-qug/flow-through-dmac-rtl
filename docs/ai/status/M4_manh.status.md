# Nhật ký Trạng thái AI — M4: Lê Tất Đức Mạnh

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M4` — Lê Tất Đức Mạnh (`Flow-Through Core & Wait-State FSM`)
- **Nhánh đang làm:** `feat/m4-core-waitstate-fsm`
- **Mốc hiện tại:** `M2` (Wait-State, `S_YIELD_BUS`, `MEM_TIMEOUT` đã xong ở mức unit test)
- **Module RTL đã sẵn sàng ghép:** `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v` — đúng cổng khóa ở Mục 4 của `04_MODULE_INTERFACES.md`, không có IR mới.
- **Trạng thái kiểm thử gần nhất:** `PASS` — `tb/tests/tb_core_wait.v` 30/30 ca (T03, T04, T05, T09, T10, T14, T15 + Cycle Stealing context + `bus_timeout_abort`), `iverilog 12.0 -g2012 -Wall` 0 cảnh báo, `vvp` exit 0 (log local `build/m4_core.log`). Đã thử cài 4 lỗi cố ý vào Controller → TB đều bắt được (exit 1). Chưa chạy tích hợp cấp top `DMAC.v`.
- **Lời nhắn nhanh cho đồng đội:** `@M3` `word_done_pulse`/`core_done_pulse`/`mem_timeout_pulse` là xung **tổ hợp**, cao trong chu kỳ ngay trước cạnh commit/timeout → `dma_bus_interface` chuyển trạng thái cùng cạnh với Controller; `S_YIELD_BUS` chờ `bus_granted == 0` rồi sang `S_WAIT_GRANT`. `@M5` Nối `core_abort_pulse = mem_timeout_pulse`. `@M1` Unit test M4 dùng 4 file của nhánh M1 (bản local, không commit).

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt vi kiến trúc đường dữ liệu Flow-Through qua `RegT`, bộ đếm `9-bit` và giao thức bắt tay `req_valid`/`resp_ready` chịu Wait-State tại `docs/spec/03_BUS_AND_HANDSHAKE.md` & `04_MODULE_INTERFACES.md`.
- [x] **[M4-1]** `rtl/datapath.v`: RegA/RegB (`regn` 8-bit), RegT (`clr=load_init`, `en=latch_rdata`), Cnt_i (`counter_n` 9-bit), `more_words`/`last_word` với `len_ext`.
- [x] **[M4-2]** `rtl/Controller.v`: FSM `S_IDLE → S_WAIT_GRANT → S_READ_REQ → S_WRITE_REQ → (S_READ_REQ | S_YIELD_BUS)`; `MEM_TIMEOUT` đếm cạnh stall liên tiếp, ưu tiên `resp_ready` ở cạnh ngưỡng (63 stall → OK, 64 stall → `mem_timeout_pulse`); `bus_timeout_abort` ưu tiên cao nhất → `S_IDLE`; phòng vệ `LEN = 0` (gặp grant → `core_done_pulse`).
- [x] **[M4-3]** `rtl/core.v`: ghép Controller + datapath, `req_addr = req_write ? RegB : RegA`, `req_wdata = RegT`.
- [x] **[M4-4]** `tb/tests/tb_core_wait.v`: tự chấm điểm, có mô hình cấp bus (thay M3) và bộ chèn stall dài (> 15 chu kỳ) cho T14; monitor kiểm tra quyền bus, ổn định wait-state, đúng địa chỉ/dữ liệu từng word, ghi đúng 1 lần, bảo toàn RegA/RegB/Cnt_i/RegT, không ghi muộn.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] Commit chỉ các file M4 (`rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v`, `tb/tests/tb_core_wait.v`, file status này) rồi mở PR vào `main`.
- [ ] Sau khi nhánh M1 + M3 merge: ghép thử với `dma_bus_interface` thật (kiểm tra cùng cạnh `word_done_pulse` ↔ `YIELD_BUS`) và chạy `DMAC_tb.v` của M5.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 4 (Sơ đồ khối Datapath, sơ đồ FSM và giản đồ xung Timing Diagram).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp:** Dùng `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v` và `tb/models/sync_ram_wait.v` của `@M1 (Minh Thúy)` (lấy nguyên bản từ `origin/feat/m1-mem-adapter-ram@2bb2099`, chỉ để local, không commit trên nhánh M4). Unit test M4 chỉ chạy được khi có 4 file này.
- **`@M3`:** Đã đọc `dma_bus_interface` trên nhánh M3: `GRANTED` nhận `word_done_pulse` (steal) → `YIELD_BUS`, `core_done/core_abort` → `FINISH` — khớp với thời điểm xung của Controller.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M4_MANH_CORE_DATAPATH_FSM.md` và khóa giao diện cổng `v1.0`.
- **2026-12-20:** Tạo nhánh `feat/m4-core-waitstate-fsm`; viết `datapath.v`, `Controller.v`, `core.v`, `tb_core_wait.v`; unit test 30/30 PASS (`iverilog 12.0 -g2012 -Wall`, exit 0), mutation 4/4 bị bắt.
