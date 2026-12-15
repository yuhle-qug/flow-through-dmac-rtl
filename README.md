# Thiết kế và Mô phỏng Bộ điều khiển Truy cập Bộ nhớ Trực tiếp (DMAC)

> **Môn học:** Kiến trúc Máy tính — **Nhóm 8**  
> **Kiến trúc mục tiêu:** Single-Channel Memory-to-Memory Flow-Through DMAC (8-bit Data / 8-bit Address), hỗ trợ bộ nhớ có độ trễ (Wait-State), thanh ghi CSR/W1C/IRQ, phát hiện lỗi biên/timeout và hai chế độ phân xử Bus (**Burst Mode** & **Cycle Stealing Mode**).

---

## 1. Giới thiệu Dự án

Dự án xây dựng hoàn chỉnh từ đầu một bộ điều khiển **DMAC (Direct Memory Access Controller)** bằng ngôn ngữ Verilog/SystemVerilog cùng môi trường kiểm chứng tự động (Self-Checking Testbench, Scoreboard 256-byte, Protocol Monitors) và hệ thống đo kiểm hiệu năng thực nghiệm.

### Các đặc trưng kỹ thuật chính
1. **Đường dữ liệu Flow-Through chuẩn hóa:** Dữ liệu đọc từ nguồn được chốt qua thanh ghi đệm `RegT` trước khi ghi sang đích trên hệ thống Bus dùng chung một cổng.
2. **Giao thức bắt tay chịu độ trễ bộ nhớ (Wait-State):** Lõi DMAC sử dụng giao thức `req_valid` / `resp_ready`, giữ ổn định địa chỉ và dữ liệu qua nhiều chu kỳ stall mà không ghi lặp hoặc nhảy bộ đếm sớm.
3. **Không gian thanh ghi điều khiển & trạng thái (CSR `0x0..0x9`):** Hỗ trợ cấu hình `MODE`, `SRC`, `DST`, `LEN`, xung lệnh `COMMAND.START`, thanh ghi `STATUS` (`BUSY` chỉ đọc, `DONE`/`ERROR` xóa bằng `W1C`), mặt nạ ngắt `IRQ_ENABLE` và mã lỗi `ERROR_CODE`.
4. **Kiểm tra hợp lệ phần cứng & cơ chế bảo vệ:** Tự động phát hiện `LEN = 0` (no-op an toàn), tràn không gian địa chỉ 9-bit (`RANGE`), chồng lấn vùng nhớ nguồn-đích (`OVERLAP`), quá hạn xin bus (`BUS_TIMEOUT`) và quá hạn phản hồi bộ nhớ (`MEM_TIMEOUT`).
5. **Hai chế độ chiếm quyền Bus:**
   - **Burst Mode:** Chiếm bus một lần, truyền trọn khối `LEN` byte rồi giải phóng bus.
   - **Cycle Stealing Mode (1-word):** Truyền đúng 1 byte (1 pha đọc + 1 pha ghi), trả bus để CPU có cơ hội thực thi, bảo toàn toàn bộ ngữ cảnh (`RegA`, `RegB`, `Cnt_i`) cho tới khi hoàn tất khối dữ liệu.

---

## 2. Cấu trúc Thư mục Dự án

```text
DMAC_Project/
├── README.md                          # Tổng quan dự án, cài đặt công cụ và hướng dẫn nhanh
├── AGENTS.md                          # Điểm neo điều phối cho AI Agents (Codex, Antigravity, Cursor)
├── CLAUDE.md                          # Điểm neo điều phối cho Claude Code
├── GLOSSARY.md                        # Từ điển thuật ngữ và quy ước tín hiệu toàn dự án
├── .gitignore                         # Quy tắc loại trừ file build tạm thời
│
├── rtl/                               # Mã nguồn RTL tổng hợp được của bộ DMAC
│   ├── regn.v                         # [M1] Thanh ghi N-bit có reset/clear/enable
│   ├── counter_n.v                    # [M1] Bộ đếm N-bit có reset/load/enable
│   ├── dmac_mem_adapter.v             # [M1] Khối chuyển đổi handshake nội bộ ra System Bus
│   ├── dmac_cfg_check.v               # [M2] Khối kiểm tra tổ hợp LEN=0, RANGE (9-bit), OVERLAP
│   ├── Ctrl_reg_file.v                # [M2] Thanh ghi CSR 0x0..0x9, W1C STATUS, IRQ
│   ├── dma_bus_interface.v            # [M3] FSM xin/nhận/nhả quyền Bus (HRQ/HLDA) & BUS_TIMEOUT
│   ├── datapath.v                     # [M4] Đường dữ liệu RegA, RegB, RegT, Cnt_i, Comparator
│   ├── Controller.v                   # [M4] FSM điều khiển đọc/ghi chịu Wait-State & MEM_TIMEOUT
│   ├── core.v                         # [M4] Khối ghép nối Controller và Datapath
│   └── DMAC.v                         # [M5] Top-level tích hợp toàn bộ hệ thống DMAC
│
├── tb/                                # Môi trường mô phỏng và kiểm chứng tự động
│   ├── models/                        # Các mô hình thành phần hệ thống (System Models)
│   │   ├── sync_ram_wait.v            # [M1] Mô hình RAM 256x8 có wait-state khả lập trình
│   │   ├── bus_arbiter.v              # [M3] Trọng tài & Mux phân xử Bus giữa CPU và DMAC
│   │   └── cpu_bus_master.v           # [M3] Mô hình CPU phát giao dịch Bus & sao chép PIO
│   ├── checkers/                      # Các khối giám sát và chấm điểm tự động
│   │   ├── dmac_scoreboard.v          # [M5] Đối chiếu ảnh chụp RAM 256-byte độc lập
│   │   └── dmac_monitors.v            # [M5] Kiểm tra tự động 7 bất biến giao thức (Invariants)
│   ├── tests/                         # Các kịch bản kiểm thử đơn vị và tích hợp (T01..T20)
│   └── DMAC_tb.v                      # [M5] Testbench tích hợp cấp hệ thống
│
├── scripts/                           # Script biên dịch, chạy regression và vẽ biểu đồ hiệu năng
├── results/
│   ├── regression/                    # Log, manifest kết quả kiểm chứng T01..T20 + random seeds
│   └── benchmark/                     # Dữ liệu CSV và biểu đồ so sánh PIO vs Burst vs Cycle Stealing
│
└── docs/                              # Hệ thống tài liệu kỹ thuật, phân công và điều phối AI
    ├── 00_PROJECT_OVERVIEW.md         # Mục tiêu kiến trúc, phạm vi thiết kế và lộ trình M0..M6
    ├── spec/                          # Đặc tả kỹ thuật khóa cứng (Single Source of Truth)
    ├── verification/                  # Ma trận kiểm thử T01..T20 và thiết kế thực nghiệm
    ├── team/                          # Hồ sơ phân công chi tiết cho từng thành viên M1..M5
    ├── ai/                            # Giao thức giao tiếp đa AI qua GitHub & nhật ký tiến độ
    ├── report/                        # Đề cương báo cáo 6 chương & bảng truy vết yêu cầu
    ├── adr/                           # Hồ sơ quyết định kiến trúc (Architecture Decision Records)
    └── agents/                        # Cấu hình công cụ agent skills nội bộ
```

---

## 3. Đội ngũ Thực hiện (Nhóm 8)

Mỗi thành viên chịu trách nhiệm xuyên suốt từ thiết kế module Verilog, kiểm thử đơn vị đến biên soạn chương báo cáo tương ứng:

| Mã | Thành viên | Vai trò | Module Verilog phụ trách chính | Chương Báo cáo | Hồ sơ chi tiết |
|---|---|---|---|---|---|
| **M1** | Nguyễn Thị Minh Thúy | Bus/Memory Sub-system & Benchmark | `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v`, `tb/models/sync_ram_wait.v` | Chương 1 & Chương 6 | [M1_THUY_BUS_ADAPTER_BENCH.md](./docs/team/M1_THUY_BUS_ADAPTER_BENCH.md) |
| **M2** | Đặng Thị Thùy Dương | CSR, Validation & Interrupts | `rtl/dmac_cfg_check.v`, `rtl/Ctrl_reg_file.v`, `tb/tests/tb_csr_unit.v` | Chương 2 | [M2_DUONG_CSR_VALIDATION.md](./docs/team/M2_DUONG_CSR_VALIDATION.md) |
| **M3** | Nguyễn Đăng Hiếu | Bus Ownership & System Arbiter | `rtl/dma_bus_interface.v`, `tb/models/bus_arbiter.v`, `tb/models/cpu_bus_master.v` | Chương 3 | [M3_HIEU_BUS_INTERFACE_ARB.md](./docs/team/M3_HIEU_BUS_INTERFACE_ARB.md) |
| **M4** | Lê Tất Đức Mạnh | Flow-Through Core & Wait-State FSM | `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v`, `tb/tests/tb_core_wait.v` | Chương 4 | [M4_MANH_CORE_DATAPATH_FSM.md](./docs/team/M4_MANH_CORE_DATAPATH_FSM.md) |
| **M5** | Lê Quang Huy *(Nhóm trưởng)* | Top Integration & Verification Lead | `rtl/DMAC.v`, `tb/checkers/*`, `tb/DMAC_tb.v`, `scripts/*` | Chương 5, Kết luận & Tổng hợp | [M5_HUY_TOP_VERIF_LEAD.md](./docs/team/M5_HUY_TOP_VERIF_LEAD.md) |

---

## 4. Yêu cầu Công cụ, Clone Repo & Lệnh Chạy Chuẩn

### Clone dự án & tạo nhánh cho thành viên Nhóm 8
```powershell
git clone https://github.com/yuhle-qug/flow-through-dmac-rtl.git
cd flow-through-dmac-rtl
git checkout -b feat/m<x>-<ten-module>
```

### Công cụ cần cài đặt
- **Trình mô phỏng RTL:** [Icarus Verilog](https://bleyer.org/icarus/) (`iverilog`, `vvp` hỗ trợ cờ `-g2012 -Wall`).
- **Xem dạng sóng:** GTKWave (đọc file `.vcd`).
- **Xử lý số liệu & Biểu đồ:** PowerShell 7+ và Python 3 (`matplotlib`, `pandas` hoặc thư viện chuẩn `csv`).

Khi các script kiểm thử tại `scripts/` được hoàn tất ở mốc `M1..M5`, toàn bộ hệ thống chạy tự động qua một lệnh duy nhất từ thư mục gốc dự án:

```powershell
# Chạy toàn bộ ma trận kiểm chứng T01..T20 và random seeds
pwsh ./scripts/run_regression.ps1

# Chạy đo kiểm hiệu năng PIO vs Burst vs Cycle Stealing và xuất CSV
pwsh ./scripts/run_benchmark.ps1
```

---

## 5. Dành cho Thành viên Sử dụng AI Hỗ trợ Lập trình

Dự án tích hợp sẵn giao thức đồng bộ trạng thái giữa nhiều AI làm việc trên các nhánh GitHub khác nhau mà không gây xung đột merge (Merge Conflict):
- Đọc ngay **[AGENTS.md](./AGENTS.md)** và **[docs/ai/AI_WORKFLOW_PROTOCOL.md](./docs/ai/AI_WORKFLOW_PROTOCOL.md)** trước khi bắt đầu phiên code.
- Mở [AI_WORKFLOW_PROTOCOL.md](./docs/ai/AI_WORKFLOW_PROTOCOL.md) để lấy câu Prompt khởi động dành riêng cho từng thành viên `M1..M5`.
