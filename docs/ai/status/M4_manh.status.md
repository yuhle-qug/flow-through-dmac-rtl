# Nhật ký Trạng thái AI — M4: Lê Tất Đức Mạnh

## 1. Snapshot hiện tại *(AI khác đọc khối này)*
- **Thành viên:** `M4` — Lê Tất Đức Mạnh (`Flow-Through Core & Wait-State FSM`)
- **Nhánh đang làm:** `docs/m4-ch4-cycle-count` (tách từ `main@bfb345b`). PR #20 đã merge; RTL của M4 trên `main` không đổi.
- **Mốc hiện tại:** `M6`: đã giải thích xong chênh lệch 261/262 chu kỳ trong Chương 4; bản thảo chờ nhóm review.
- **Module RTL đã sẵn sàng ghép:** `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v` (đã có trên `main`, không đổi trong phiên này, không có IR mới).
- **Trạng thái kiểm thử gần nhất:** `PASS`: `tb_core_wait.v` 32/32 (thêm 2 ca cho `S_YIELD_BUS`), Icarus Verilog 12.0 `-g2012 -Wall`, 0 cảnh báo, exit 0. Regression top 21/21 PASS trên `main@1076b9d` (RTL và testbench top không đổi từ đó).
- **Lời nhắn nhanh cho đồng đội:** `@M5` `@M1` Số chu kỳ DMA do testbench top báo dư đúng 1 chu kỳ quan sát (T05: 262, đo trực tiếp: 261). M4 đề xuất giữ nguyên CSV và thêm một câu ghi chú ở Chương 5, 6, xem Mục 4. `@M5` Unit test M4 nay là 32/32, nhờ cập nhật Chương 5 và `MILESTONE_BOARD.md`.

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
- [x] **[Kiểm tra chéo M5 → M6]** Chạy lại unit test và regression top bằng file chính thức trên `main`; cài lại lỗi vào bản sao `Controller.v` ngoài repo (không commit), kết quả ở Mục 4.
- [x] **[Chương 4]** Mục 4.6: thay ghi chú để ngỏ bằng nguyên nhân chênh lệch 261/262 chu kỳ.
- [x] **[T15]** Thêm vào `tb_core_wait.v` ca reset đúng chu kỳ `S_YIELD_BUS` và ca chạy lại sau đó.

## 3. Việc cần làm tiếp theo (Next Actions cho phiên AI tới)
- [ ] **[Báo cáo]** Chờ `@M5` và `@M1` xác nhận cách ghi chú 1 chu kỳ quan sát ở Chương 5, 6.
- [ ] **[Báo cáo]** Nhận review Chương 4 từ nhóm.

## 4. Phụ thuộc & Nhắn gửi liên thành viên (Handoffs / Blockers)
- **Không bị chặn.** Các file của `@M1` mà unit test M4 cần đã có trên `main`; giao diện với `@M3` không cần đổi.
- **`@M5`: kết quả cài lỗi vào `Controller.v`** (mỗi bản sửa đúng 1 dòng, chạy `DMAC_tb +TEST_ID=0` và `tb_core_wait.v`):

| Lỗi cài vào | Regression top | Bị bắt ở | Unit test M4 |
|---|---|---|---|
| Không nhường bus ở Cycle Stealing | Bắt được | `INV-01` mức lõi | Bắt được |
| `MEM_TIMEOUT` báo ở 63 thay vì 64 | Bắt được | `T14_RD_STALL63_OK` | Bắt được |
| Reset không hủy pha chờ đọc | Bắt được | T15 Read-wait, `INV-01` | Bắt được |
| Reset không hủy pha chờ ghi | Bắt được | T15 Write-wait, `INV-01` | Bắt được |
| Reset không hủy `S_WAIT_GRANT` khi đang nhường bus | Bắt được | T15 CS Yield, `INV-05` | Bắt được |
| Reset không hủy riêng `S_YIELD_BUS` | **Không bắt được** | (không có) | Bắt được (ca mới, 32/32) |

- **Khoảng trống `S_YIELD_BUS`:** ca reset lúc nhường bus ở top rơi vào `S_WAIT_GRANT`, vì `S_YIELD_BUS` chỉ kéo dài 1 chu kỳ. Unit test M4 nay đã phủ trạng thái này. RTL không có lỗi (`rst_n` đưa mọi trạng thái về `S_IDLE`), nên không cần sửa testbench top.
- **`@M5` `@M1`: 1 chu kỳ quan sát của testbench top.** Theo `02_BENCHMARK_SPEC.md`, `dma_task_cycles` tính từ cạnh nhận `START` đến cạnh bật `DONE`. Đo trực tiếp trên `DMAC_tb` được 7, 15, 261 chu kỳ cho T03, T04, T05, còn testbench báo 8, 16, 262. Nguyên nhân: `wait_for_completion` đọc `DONE` ngay tại cạnh clock nên thấy trễ 1 chu kỳ. **Đề xuất (chờ xác nhận):** giữ nguyên CSV, biểu đồ và slide; thêm vào Chương 5, 6 câu: "Số chu kỳ truyền DMA (`dma_task_cycles` của C1, C2) gồm 1 chu kỳ quan sát của testbench; thời gian thực của phần cứng ít hơn 1 chu kỳ."

## 5. Lịch sử phiên (Session Log)
- **Khởi tạo dự án (M0):** Khởi tạo hồ sơ nhiệm vụ `docs/team/M4_MANH_CORE_DATAPATH_FSM.md` và khóa giao diện cổng `v1.0`.
- **2026-12-20:** Tạo nhánh `feat/m4-core-waitstate-fsm`; viết `datapath.v`, `Controller.v`, `core.v`, `tb_core_wait.v`; unit test 30/30 PASS (`iverilog 12.0 -g2012 -Wall`, exit 0), mutation 4/4 bị bắt.
- **2026-12-20 (tối):** PR #5 merge vào `main`. Ghép thử local toàn hệ thống M1..M5 bằng `run_regression.ps1` của M5: directed T01..T20 + 20 seed T11 PASS, exit 0. Mutation trên top: 1/3 lỗi Controller bị bắt → gửi `@M5` 3 đề xuất bổ sung test.
- **2026-12-21:** Viết bản thảo Chương 4; giản đồ xung và Bảng 4.1 lấy từ trace mô phỏng `core` + adapter/RAM (M1) + `dma_bus_interface` (M3), trọng tài 1 chu kỳ.
- **2026-12-22:** Tạo nhánh `docs/m4-recheck-hardening` từ `main@1076b9d`. Unit test 30/30, regression 21/21 PASS (exit 0, chạy trong bản clone ngoài repo để không ghi đè CSV của M5). Cài lại 3 nhóm lỗi: regression top bắt đủ 3/3; ghi nhận thêm khoảng trống test ở `S_YIELD_BUS`.
- **2026-12-22 (tiếp):** PR #20 merge. Nhánh `docs/m4-ch4-cycle-count`: tìm ra nguyên nhân chênh lệch 261/262, sửa Mục 4.6 Chương 4; thêm 2 ca T15 cho `S_YIELD_BUS`, unit test 32/32 PASS, cả 7 lỗi cài vào `Controller.v` đều bị bắt.
