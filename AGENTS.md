# Quy tắc Điều phối dành cho AI Agents (Nhóm 8 — Dự án DMAC)

Tài liệu này là điểm neo bắt buộc cho mọi AI Agent (Codex, Antigravity, Claude Code, Cursor, Copilot) khi hỗ trợ 5 thành viên Nhóm 8 làm việc qua GitHub.

## 1. Quy trình Khởi động Phiên (Session Bootstrapping)

Thực hiện đúng thứ tự 4 bước sau ở đầu mỗi phiên làm việc:

1. **Xác định danh tính thành viên (`M1..M5`):** Nếu người dùng chưa nêu rõ mình là ai (`M1` Thúy, `M2` Dương, `M3` Hiếu, `M4` Mạnh, `M5` Huy), hãy hỏi ngay trước khi sửa bất kỳ file nào.
2. **Đọc nhiệm vụ & lịch sử của chính mình:**
   - Hồ sơ phân công cố định: `docs/team/M<x>_*.md`
   - Nhật ký tiến độ cá nhân: `docs/ai/status/M<x>_*.status.md` (nắm rõ *mình đã làm gì, đang dở gì, việc tiếp theo là gì*).
3. **Đồng bộ ngữ cảnh toàn nhóm (chỉ đọc lướt để tiết kiệm context):**
   - Đọc `docs/ai/MILESTONE_BOARD.md` (nhóm đang ở mốc nào trong `M0..M6`).
   - Đọc mục `## 1. Snapshot hiện tại` (15 dòng đầu) của 4 file `docs/ai/status/M*.status.md` còn lại (nắm *người khác đã xong gì, có nhắn `@M<x>` cho mình không*).
   - Đọc `docs/ai/INTERFACE_REQUESTS.md` (kiểm tra có yêu cầu đổi dây tín hiệu nào đang `OPEN` không).
4. **Đọc hợp đồng kỹ thuật liên quan:**
   - Luôn đối chiếu `docs/spec/04_MODULE_INTERFACES.md` và `GLOSSARY.md` trước khi viết hoặc sửa mã Verilog.
   - Khi làm tới phần nào, nạp thêm đúng file đặc tả phần đó: `docs/spec/01_SYSTEM_AND_DATA_RULES.md`, `02_CSR_REGISTER_MAP.md`, `03_BUS_AND_HANDSHAKE.md`, hoặc `docs/verification/01_TEST_MATRIX_T01_T20.md`.

## 2. Ranh giới Sở hữu File (Chống Xung đột Merge trên GitHub)

Mỗi AI chỉ được tạo/sửa file trong phạm vi của thành viên đang điều khiển mình:

| Mã | Thành viên | File Code & Docs được phép sửa trực tiếp | File Nhật ký AI duy nhất được ghi |
|---|---|---|---|
| **M1** | Minh Thúy | `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v`, `tb/models/sync_ram_wait.v`, `tb/tests/tb_mem_subsys_unit.v`, `scripts/plot_benchmark.py`, `GLOSSARY.md` | `docs/ai/status/M1_thuy.status.md` |
| **M2** | Thùy Dương | `rtl/dmac_cfg_check.v`, `rtl/Ctrl_reg_file.v`, `tb/tests/tb_csr_unit.v` | `docs/ai/status/M2_duong.status.md` |
| **M3** | Đăng Hiếu | `rtl/dma_bus_interface.v`, `tb/models/bus_arbiter.v`, `tb/models/cpu_bus_master.v`, `tb/tests/tb_bus_arb_unit.v` | `docs/ai/status/M3_hieu.status.md` |
| **M4** | Đức Mạnh | `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v`, `tb/tests/tb_core_wait.v` | `docs/ai/status/M4_manh.status.md` |
| **M5** | Quang Huy | `rtl/DMAC.v`, `tb/checkers/*`, `tb/DMAC_tb.v`, `tb/tests/tb_top_*.v`, `scripts/run_*.ps1`, `docs/ai/MILESTONE_BOARD.md` | `docs/ai/status/M5_huy.status.md` |

- **Cấm tự ý đổi tên cổng, độ rộng bit hoặc cực tính tín hiệu** đã khóa trong `docs/spec/04_MODULE_INTERFACES.md`. Nếu phát hiện cần thêm/đổi tín hiệu giữa hai khối, hãy ghi đề xuất mới vào `docs/ai/INTERFACE_REQUESTS.md` và gắn thẻ `@M<y>` để chủ module bên kia cùng thống nhất.
- **Cấm ghi vào file `docs/ai/status/M<y>_*.status.md` của thành viên khác** (đảm bảo 5 nhánh mở Pull Request cùng lúc không bao giờ bị Merge Conflict trên file log).

## 3. Bất biến Kỹ thuật & Trung thực Học thuật

1. **Thiết kế nguyên bản từ đầu:** Toàn bộ mã nguồn, testbench, sơ đồ và văn bản báo cáo là sản phẩm thiết kế từ đầu của Nhóm 8 theo đặc tả tại `docs/spec/`.
2. **Chuẩn biên dịch & cực tính:** Biên dịch sạch bằng `iverilog -g2012 -Wall`. Tín hiệu tích cực mức thấp bắt buộc có hậu tố `_n` (`rst_n`, `cs_n`, `ior_n`, `iow_n`, `mem_rd_n`, `mem_wr_n`); mọi tín hiệu điều khiển nội bộ khác tích cực mức cao (`1'b1`).
3. **Tách ngữ cảnh tác vụ khỏi quyền sở hữu bus:** `task_start_pulse` chỉ khởi tạo `RegA`, `RegB`, `Cnt_i` đúng một lần ở đầu tác vụ. Khi nhường bus giữa hai word ở chế độ **Cycle Stealing**, tuyệt đối giữ nguyên địa chỉ hiện tại và bộ đếm còn lại.
4. **Hợp đồng Wait-State:** Giao dịch bộ nhớ chỉ hoàn tất tại cạnh lên `posedge clk` khi `req_valid && resp_ready`. Suốt thời gian `req_valid && !resp_ready`, giữ bất biến loại giao dịch, địa chỉ và dữ liệu ghi.
5. **Trung thực kiểm chứng:** Chỉ ghi trạng thái `PASS` hoặc điền số liệu hiệu năng khi đã thực sự chạy lệnh mô phỏng và có log/CSV xác nhận mã thoát `0`. Không gọi giao diện nội bộ là chuẩn AXI/APB.

## 4. Thủ tục Kết thúc Phiên (Handoff trước khi Commit/Push)

Trước khi kết thúc phiên hoặc tạo Pull Request:
1. Chạy lệnh kiểm thử `iverilog` + `vvp` cho phần việc vừa thực hiện.
2. Cập nhật file `docs/ai/status/M<x>_*.status.md` của thành viên hiện tại theo đúng mẫu trong `docs/ai/AI_WORKFLOW_PROTOCOL.md` (cập nhật khối `Snapshot hiện tại` ở đầu file và ghi thêm mục nhật ký phiên ở cuối file).

## Agent skills

### Issue tracker

Local markdown files under `.scratch/<feature-slug>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.
