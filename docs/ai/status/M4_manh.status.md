# Nhật ký Trạng thái AI — M4: Lê Tất Đức Mạnh

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M4` — Lê Tất Đức Mạnh (`Flow-Through Core & Wait-State FSM`)
- **Nhánh đang làm:** `chưa tạo nhánh (chuẩn bị feat/m4-core-waitstate-fsm)`
- **Mốc hiện tại:** `M1 -> M2` (Thiết kế `datapath.v`, `Controller.v`, `core.v`)
- **Module RTL đã sẵn sàng ghép:** *(Chưa có — chuẩn bị viết `datapath.v`, `Controller.v`, `core.v`)*
- **Trạng thái kiểm thử gần nhất:** `NOT_RUN`
- **Lời nhắn nhanh cho đồng đội:** `@M1` Mình sẽ gọi đúng cổng `regn` và `counter_n` (`WIDTH=9` cho `Cnt_i`). `@M3` Xung `word_done_pulse` sẽ phát đúng 1 chu kỳ tại cạnh write commit khi vẫn còn word tiếp theo.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt vi kiến trúc đường dữ liệu Flow-Through qua `RegT`, bộ đếm `9-bit` và giao thức bắt tay `req_valid`/`resp_ready` chịu Wait-State tại `docs/spec/03_BUS_AND_HANDSHAKE.md` & `04_MODULE_INTERFACES.md`.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[M4-1]** Viết `rtl/datapath.v` tách chuẩn `ADDR_WIDTH=8`, `DATA_WIDTH=8`, `COUNT_WIDTH=9`, bảo toàn ngữ cảnh khi stall/nhường bus.
- [ ] **[M4-2]** Viết `rtl/Controller.v` xử lý `S_WAIT_GRANT`, `S_READ_REQ`, `S_WRITE_REQ` theo `resp_ready`, trạng thái `S_YIELD_BUS` cho Cycle Stealing và bộ đếm `MEM_TIMEOUT`.
- [ ] **[M4-3]** Viết `rtl/core.v` đóng gói `Controller` + `datapath`.
- [ ] **[M4-4]** Viết `tb/tests/tb_core_wait.v` kiểm chứng tự động các ca `T03, T04, T05, T09, T10, T14, T15`.
- [ ] **[Báo cáo]** Soạn bản thảo Chương 4 (Sơ đồ khối Datapath, sơ đồ FSM và giản đồ xung Timing Diagram).

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp:** Dùng `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v` và `tb/models/sync_ram_wait.v` của `@M1 (Minh Thúy)` khi chạy `tb_core_wait.v` (nếu nhánh M1 chưa merge thì có thể tạo bản tạm local không commit đè lên file của M1).

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M4_MANH_CORE_DATAPATH_FSM.md` và khóa giao diện cổng `v1.0`.
