# Giao thức Phối hợp Đa AI qua GitHub (Zero-Conflict Multi-Agent Protocol)

Tài liệu này giúp **5 thành viên Nhóm 8** cùng sử dụng các trợ lý AI (Claude Code, Codex, Antigravity, Cursor, GitHub Copilot) trên các nhánh Git khác nhau mà:
1. **AI luôn biết người khác đã làm gì, mình đã làm gì và mình cần làm gì tiếp theo** ngay sau khi `git pull`.
2. **0% xung đột Merge (Zero Merge-Conflict)** trên các file theo dõi tiến độ khi mở nhiều Pull Request song song.
3. **0% lệch dây nối Verilog** giữa các module khi tích hợp vào `DMAC.v`.

---

## 1. Kiến trúc Trạng thái Phân tán cho AI

| File | Ai được phép ghi? | Các AI khác đọc như thế nào? | Mục đích |
|---|---|---|---|
| `docs/ai/status/M1_thuy.status.md` | **Chỉ M1 (Thúy) & AI của M1** | Chỉ đọc `## 1. Snapshot` (15 dòng đầu) | Trạng thái riêng của M1 (`regn`, `counter_n`, `dmac_mem_adapter`, `sync_ram_wait`, biểu đồ) |
| `docs/ai/status/M2_duong.status.md` | **Chỉ M2 (Dương) & AI của M2** | Chỉ đọc `## 1. Snapshot` (15 dòng đầu) | Trạng thái riêng của M2 (`dmac_cfg_check`, `Ctrl_reg_file`, unit test CSR) |
| `docs/ai/status/M3_hieu.status.md` | **Chỉ M3 (Hiếu) & AI của M3** | Chỉ đọc `## 1. Snapshot` (15 dòng đầu) | Trạng thái riêng của M3 (`dma_bus_interface`, `bus_arbiter`, `cpu_bus_master`) |
| `docs/ai/status/M4_manh.status.md` | **Chỉ M4 (Mạnh) & AI của M4** | Chỉ đọc `## 1. Snapshot` (15 dòng đầu) | Trạng thái riêng của M4 (`datapath`, `Controller`, `core`, unit test lõi) |
| `docs/ai/status/M5_huy.status.md` | **Chỉ M5 (Huy) & AI của M5** | Chỉ đọc `## 1. Snapshot` (15 dòng đầu) | Trạng thái riêng của M5 (`DMAC.v`, `scoreboard`, `monitors`, regression) |
| `docs/ai/MILESTONE_BOARD.md` | **Chỉ M5 (Nhóm trưởng)** khi merge PR vào `main` | Mọi AI đọc ở đầu phiên | Bảng mốc `M0..M6` và bảng xanh/đỏ của `T01..T20` trên nhánh `main` |
| `docs/ai/INTERFACE_REQUESTS.md` | Bất kỳ AI nào *(chỉ ghi nối thêm dòng mới ở cuối bảng)* | Mọi AI đọc ở đầu phiên | Đề xuất đổi/thêm cổng tín hiệu giữa 2 thành viên (`@M1..@M5`) |

---

## 2. Quy trình 4 Bước Bắt buộc cho Mọi AI trong Mỗi Phiên Làm việc

### Bước 1: Đồng bộ & Định vị (Orient — Đầu phiên)
1. Kiểm tra nhánh Git hiện tại (`git status`, nhắc người dùng `git pull origin main` nếu đang bắt đầu đợt việc mới).
2. Đọc toàn bộ `docs/team/M<x>_*.md` và `docs/ai/status/M<x>_*.status.md` của thành viên hiện tại (`M<x>`).
3. Đọc `docs/ai/MILESTONE_BOARD.md`, `docs/ai/INTERFACE_REQUESTS.md`, và **15 dòng đầu (`## 1. Snapshot hiện tại`)** của 4 file `docs/ai/status/M*.status.md` còn lại.
4. Tóm tắt ngắn gọn 4 gạch đầu dòng báo cho sinh viên trước khi code:
   - *Nhóm đang ở mốc nào?*
   - *Đồng đội có tin nhắn `@M<x>` hay cập nhật gì liên quan tới module của mình không?*
   - *Phiên trước mình đã dừng ở đâu?*
   - *Mục tiêu cụ thể mình sẽ làm và test trong phiên này là gì?*

### Bước 2: Đối chiếu Hợp đồng Cổng (Contract Check — Trước khi viết RTL)
- Mở `docs/spec/04_MODULE_INTERFACES.md`, đối chiếu từng ký tự tên module, `parameter`, tên cổng, độ rộng bit và cực tính (`_n` cho active-low).
- Nếu thực sự bắt buộc phải đổi cổng giao tiếp với thành viên khác: **dừng việc tự đổi cổng**, ghi một dòng đề xuất `[IR-xx]` trạng thái `OPEN` vào `docs/ai/INTERFACE_REQUESTS.md` và báo cho người dùng trao đổi trên PR GitHub.

### Bước 3: Triển khai & Chạy Mô phỏng Thực tế (Implement & Verify)
- Chỉ tạo/sửa các file thuộc quyền sở hữu của `M<x>` (xem bảng tại `AGENTS.md`).
- Luôn chạy biên dịch và mô phỏng bằng Icarus Verilog (`iverilog -g2012 -Wall ...` và `vvp ...`).
- Nếu chưa cài `iverilog` trên máy hiện tại hoặc test còn lỗi, ghi trung thực trạng thái là `DRAFT / UNVERIFIED` hoặc `FAIL`, tuyệt đối không ghi `PASS`.

### Bước 4: Ghi Bàn giao Phiên (Handoff Log — Cuối phiên trước khi Commit)
Cập nhật **duy nhất file `docs/ai/status/M<x>_*.status.md`** của thành viên hiện tại:
1. Cập nhật khối **`## 1. Snapshot hiện tại`** ở ngay đầu file (để AI của 4 bạn kia chỉ cần đọc 15 dòng đầu là nắm hết tình hình mới nhất của bạn!).
2. Cập nhật danh sách **`## 2. Việc đã hoàn thành`**, **`## 3. Việc cần làm tiếp theo`**, **`## 4. Nhắn gửi & Phụ thuộc liên thành viên (@My)`**.
3. Ghi nối thêm một dòng tóm tắt ngắn vào **`## 5. Lịch sử phiên (Session Log)`** ở cuối file.

---

## 3. Mẫu Câu Lệnh (Prompt) Copy-Paste Dành cho 5 Thành viên

Khi mở Claude Code, Codex, Antigravity hoặc Cursor sau khi pull repo từ GitHub về, từng bạn chỉ cần copy đúng câu của mình dán vào khung chat:

- **Dành cho M1 (Minh Thúy):**
  > `Tôi là M1 (Nguyễn Thị Minh Thúy). Hãy đọc AGENTS.md, thực hiện đúng quy trình khởi động phiên cho M1, kiểm tra tiến độ của cả nhóm rồi báo cho tôi việc tiếp theo chúng ta cần làm hôm nay.`

- **Dành cho M2 (Thùy Dương):**
  > `Tôi là M2 (Đặng Thị Thùy Dương). Hãy đọc AGENTS.md, thực hiện đúng quy trình khởi động phiên cho M2, kiểm tra tiến độ của cả nhóm rồi báo cho tôi việc tiếp theo chúng ta cần làm hôm nay.`

- **Dành cho M3 (Đăng Hiếu):**
  > `Tôi là M3 (Nguyễn Đăng Hiếu). Hãy đọc AGENTS.md, thực hiện đúng quy trình khởi động phiên cho M3, kiểm tra tiến độ của cả nhóm rồi báo cho tôi việc tiếp theo chúng ta cần làm hôm nay.`

- **Dành cho M4 (Đức Mạnh):**
  > `Tôi là M4 (Lê Tất Đức Mạnh). Hãy đọc AGENTS.md, thực hiện đúng quy trình khởi động phiên cho M4, kiểm tra tiến độ của cả nhóm rồi báo cho tôi việc tiếp theo chúng ta cần làm hôm nay.`

- **Dành cho M5 (Quang Huy - Nhóm trưởng):**
  > `Tôi là M5 (Lê Quang Huy - Nhóm trưởng). Hãy đọc AGENTS.md, tổng hợp Snapshot của cả 5 thành viên trong docs/ai/status/, kiểm tra MILESTONE_BOARD.md và INTERFACE_REQUESTS.md rồi đề xuất bước tích hợp/kiểm chứng tiếp theo.`
