# Nhật ký Trạng thái AI — M4: Lê Tất Đức Mạnh

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M4` — Lê Tất Đức Mạnh (`Flow-Through Core & Wait-State FSM`)
- **Nhánh đang làm:** `docs/m4-chapter4-draft` (RTL M4 đã có trên `main` qua PR #5; status ghép thử qua PR #6)
- **Mốc hiện tại:** `M2` xong cho M4; đã ghép thử cấp top; **bản thảo Chương 4** tại `docs/report/CH4_CORE_MICROARCH_DRAFT.md` (chờ nhóm review).
- **Module RTL đã sẵn sàng ghép:** `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v` — **đã có trên `main`**, đúng cổng khóa Mục 4 `04_MODULE_INTERFACES.md`, không có IR mới.
- **Trạng thái kiểm thử gần nhất:** `PASS` — Unit `tb_core_wait.v` 30/30. **Ghép thử cấp top (local, không commit)** M1 `2bb2099` + M2 `e95ad19` + M3 `6ba388a` + M5 `15cdf03` + M4 `main@58830cf`: `run_regression.ps1` → Directed T01..T20 PASS (SB_ERR=0, MON_ERR=0), T11 20/20 seed PASS, `-Wall` 0 cảnh báo, exit 0.
- **Lời nhắn nhanh cho đồng đội:** `@M5` Regression top **bỏ sót 3 chỗ** khi cài lỗi vào Controller (không nhường bus ở CS; `MEM_TIMEOUT` lệch 1 chu kỳ; T15 chưa reset giữa giao dịch) — chi tiết + đề xuất ở Mục 4. `@M3` Thời điểm `word_done_pulse` ↔ `YIELD_BUS` đã khớp với `dma_bus_interface` thật. `@M1` Nhờ merge PR sớm vì `datapath.v` trên `main` phụ thuộc `regn`/`counter_n`.

---

## 2. Việc đã hoàn thành (Done)
- [x] **[M0]** Chốt vi kiến trúc đường dữ liệu Flow-Through qua `RegT`, bộ đếm `9-bit` và giao thức bắt tay `req_valid`/`resp_ready` chịu Wait-State tại `docs/spec/03_BUS_AND_HANDSHAKE.md` & `04_MODULE_INTERFACES.md`.
- [x] **[M4-1]** `rtl/datapath.v`: RegA/RegB (`regn` 8-bit), RegT (`clr=load_init`, `en=latch_rdata`), Cnt_i (`counter_n` 9-bit), `more_words`/`last_word` với `len_ext`.
- [x] **[M4-2]** `rtl/Controller.v`: FSM `S_IDLE → S_WAIT_GRANT → S_READ_REQ → S_WRITE_REQ → (S_READ_REQ | S_YIELD_BUS)`; `MEM_TIMEOUT` đếm cạnh stall liên tiếp, ưu tiên `resp_ready` ở cạnh ngưỡng (63 stall → OK, 64 stall → `mem_timeout_pulse`); `bus_timeout_abort` ưu tiên cao nhất → `S_IDLE`; phòng vệ `LEN = 0` (gặp grant → `core_done_pulse`).
- [x] **[M4-3]** `rtl/core.v`: ghép Controller + datapath, `req_addr = req_write ? RegB : RegA`, `req_wdata = RegT`.
- [x] **[M4-4]** `tb/tests/tb_core_wait.v`: tự chấm điểm, có mô hình cấp bus (thay M3) và bộ chèn stall dài (> 15 chu kỳ) cho T14; monitor kiểm tra quyền bus, ổn định wait-state, đúng địa chỉ/dữ liệu từng word, ghi đúng 1 lần, bảo toàn RegA/RegB/Cnt_i/RegT, không ghi muộn.
- [x] **[PR #5]** Merge `feat/m4-core-waitstate-fsm` vào `main` (`58830cf`).
- [x] **[Chương 4]** Bản thảo `docs/report/CH4_CORE_MICROARCH_DRAFT.md`: sơ đồ phân cấp, datapath, FSM (Mermaid), giản đồ xung sinh từ trace mô phỏng thật (Burst, Wait-State, Cycle Stealing, ranh giới `MEM_TIMEOUT`), công thức chu kỳ `T_Burst = 5 + 2(1+w)·LEN`, `T_CS = T_Burst + 6(LEN−1)` khớp 100% số đo.
- [x] **[Ghép thử M1..M5]** Chạy `scripts/run_regression.ps1` của M5 trên bộ file lấy từ nhánh của cả 5 thành viên (thư mục tạm ngoài repo): PASS toàn bộ. Số chu kỳ top khớp unit (Burst 128 byte: 262 chu kỳ top vs 258 unit, chênh 4 chu kỳ xin bus).

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[Báo cáo]** Nhận review Chương 4 từ nhóm; thống nhất với `@M5` mốc đếm chu kỳ (top T05 = 262 vs đo lõi = 261) trước khi chốt số liệu Chương 6.
- [ ] Khi PR của M1 merge vào `main`: `git pull`, xóa 4 file tạm local của M1, chạy lại `tb_core_wait.v` bằng bản chính thức.
- [ ] Khi M5 bổ sung 3 ca ở Mục 4: chạy lại regression top để xác nhận cả 3 lỗi cài thử đều bị bắt.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Phối hợp `@M1`:** Unit test M4 cần `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v`, `tb/models/sync_ram_wait.v` (đang dùng bản local lấy từ `origin/feat/m1-mem-adapter-ram@2bb2099`, không commit). `main` hiện có `datapath.v` nhưng chưa có `regn`/`counter_n` → `main` chưa tự biên dịch được cho tới khi PR M1 merge.
- **`@M3`:** Đã xác nhận ở cấp top: `GRANTED` nhận `word_done_pulse` (steal) → `YIELD_BUS` cùng cạnh Controller sang `S_YIELD_BUS`; `core_done/core_abort` → `FINISH`. Không cần đổi gì.
- **`@M5` — 3 chỗ regression top còn thiếu** (phát hiện bằng cách cài lỗi cố ý vào `Controller.v` rồi chạy `DMAC_tb +TEST_ID=0`; unit test M4 bắt được cả 3, regression top chỉ bắt được lỗi "ghi khi stall"):
  1. **Không nhường bus ở Cycle Stealing** (cho Controller quay thẳng `S_READ_REQ` thay vì `S_YIELD_BUS`) → top vẫn PASS, exit 0. Lý do: `dmac_mem_adapter` chặn `mem_rd_n/mem_wr_n` khi `bus_granted = 0` nên INV-01 không thấy; nhưng lỗi thật vẫn tồn tại (core giữ `req_valid = 1` khi không có bus, bộ đếm `MEM_TIMEOUT` chạy trong lúc CPU giữ bus → có thể báo lỗi 4 oan). **Đề xuất:** thêm kiểm tra mức core trong `dmac_monitors.v`/`DMAC_tb.v`: `u_dmac.req_valid → u_dmac.bus_granted` tại mọi cạnh lên.
  2. **`MEM_TIMEOUT` lệch 1 chu kỳ** (báo lỗi ở 63 thay vì 64 cạnh stall) → top vẫn PASS. **Đề xuất:** T14 thử đúng biên theo ma trận: giữ `mem_ready = 0` đúng `TIMEOUT_CYCLES-1 = 63` chu kỳ (phải thành công, không lỗi) và `TIMEOUT_CYCLES = 64` chu kỳ (phải `ERROR_CODE = 4`, 0 ghi muộn). Lưu ý `sync_ram_wait.cfg_latency` chỉ tối đa 15 → cần chèn stall bên ngoài RAM (tham khảo bộ chèn stall `hold` trong `tb/tests/tb_core_wait.v`: che `mem_rd_n/mem_wr_n` trước khi vào RAM để RAM không ghi).
  3. **T15 ở top chưa có reset giữa giao dịch** (hiện là "T15..T18 Sequential tasks & IRQ/W1C flow"). **Đề xuất:** kéo `rst_n = 0` lúc đang Read-wait, Write-wait và lúc đang nhường bus ở Cycle Stealing; kiểm tra không ghi muộn (INV-07), RAM giữ nguyên, rồi chạy lại tác vụ mới sạch. Hiện 3 ca này chỉ có ở unit test M4.

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M4_MANH_CORE_DATAPATH_FSM.md` và khóa giao diện cổng `v1.0`.
- **2026-12-20:** Tạo nhánh `feat/m4-core-waitstate-fsm`; viết `datapath.v`, `Controller.v`, `core.v`, `tb_core_wait.v`; unit test 30/30 PASS (`iverilog 12.0 -g2012 -Wall`, exit 0), mutation 4/4 bị bắt.
- **2026-12-20 (tối):** PR #5 merge vào `main`. Ghép thử local toàn hệ thống M1..M5 bằng `run_regression.ps1` của M5: directed T01..T20 + 20 seed T11 PASS, exit 0. Mutation trên top: 1/3 lỗi Controller bị bắt → gửi `@M5` 3 đề xuất bổ sung test.
- **2026-12-21:** Viết bản thảo Chương 4; giản đồ xung và Bảng 4.1 lấy từ trace mô phỏng `core` + adapter/RAM (M1) + `dma_bus_interface` (M3), trọng tài 1 chu kỳ.
