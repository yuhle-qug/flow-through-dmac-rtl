# Thiết kế và Mô phỏng Bộ điều khiển Truy cập Bộ nhớ Trực tiếp (DMAC)

> **Môn học:** Kiến trúc Máy tính — **Nhóm 10**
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
└── docs/                              # Tài liệu kỹ thuật và kiểm chứng
    ├── 00_PROJECT_OVERVIEW.md         # Mục tiêu, kiến trúc và phạm vi thiết kế
    ├── spec/                          # Đặc tả kỹ thuật khóa cứng (Single Source of Truth)
    ├── verification/                  # Ma trận kiểm thử T01..T20 và thiết kế thực nghiệm
    └── adr/                           # Hồ sơ quyết định kiến trúc (Architecture Decision Records)
```

---

## 3. Đội ngũ Thực hiện (Nhóm 10)

Mỗi thành viên chịu trách nhiệm xuyên suốt từ thiết kế module Verilog, kiểm thử đơn vị đến biên soạn chương báo cáo tương ứng:

| Mã | Thành viên | Vai trò | Module Verilog phụ trách chính | Chương báo cáo |
|---|---|---|---|---|
| **M1** | Phạm Thị Minh Thúy | Bus/Memory Sub-system & Benchmark | `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v`, `tb/models/sync_ram_wait.v` | Chương 1 & Chương 6 |
| **M2** | Đặng Thị Thùy Dương | CSR, Validation & Interrupts | `rtl/dmac_cfg_check.v`, `rtl/Ctrl_reg_file.v`, `tb/tests/tb_csr_unit.v` | Chương 2 |
| **M3** | Nguyễn Đăng Hiếu | Bus Ownership & System Arbiter | `rtl/dma_bus_interface.v`, `tb/models/bus_arbiter.v`, `tb/models/cpu_bus_master.v` | Chương 3 |
| **M4** | Lê Tất Đức Mạnh | Flow-Through Core & Wait-State FSM | `rtl/datapath.v`, `rtl/Controller.v`, `rtl/core.v`, `tb/tests/tb_core_wait.v` | Chương 4 |
| **M5** | Lê Quang Huy *(Nhóm trưởng)* | Top Integration & Verification Lead | `rtl/DMAC.v`, `tb/checkers/*`, `tb/DMAC_tb.v`, `scripts/*` | Chương 5, Kết luận & Tổng hợp |

---

## 4. Yêu cầu Công cụ, Clone Repo & Lệnh Chạy Chuẩn

### Tải mã nguồn
```powershell
git clone https://github.com/yuhle-qug/flow-through-dmac-rtl.git
cd flow-through-dmac-rtl
```

### Công cụ cần cài đặt
- **Trình mô phỏng RTL:** [Icarus Verilog](https://bleyer.org/icarus/) (`iverilog`, `vvp` hỗ trợ cờ `-g2012 -Wall`).
- **Xem dạng sóng:** GTKWave (đọc file `.vcd`).
- **Xử lý số liệu & Biểu đồ:** PowerShell 7+ và Python 3 (`matplotlib`, `pandas` hoặc thư viện chuẩn `csv`).

Chạy các lệnh sau từ thư mục gốc của dự án:

```powershell
# Chạy toàn bộ ma trận kiểm chứng T01..T20 và random seeds
pwsh ./scripts/run_regression.ps1

# Chạy đo kiểm hiệu năng PIO vs Burst vs Cycle Stealing và xuất CSV
pwsh ./scripts/run_benchmark.ps1
```

---

## 5. Kết quả và cách đối chiếu

- [Hồi quy](results/regression/regression_summary.csv): 21/21 lượt đạt trên `c7e6345`, gồm một lượt T01–T20 và 20 lượt ngẫu nhiên.
- [Benchmark gốc](results/benchmark/benchmark_results.csv): 75 cấu hình trên `e20b65f`, dùng cho các đồ thị trong báo cáo.
- [Benchmark chạy lại](results/benchmark/benchmark_replay_c7e6345.csv): 75 cấu hình trên `c7e6345`, khớp các chỉ số của CSV gốc.
- [Đo bổ sung](results/benchmark/benchmark_len_2_3.csv): 12 điểm cho khối 2 và 3 byte trên `c7e6345`.

Các lệnh chạy mô phỏng có thể ghi đè CSV hồi quy và benchmark gốc trong thư mục làm việc. Dùng một bản sao riêng nếu cần giữ nguyên các tệp đã công bố.
