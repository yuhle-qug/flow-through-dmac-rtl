# Tổng quan Kiến trúc & Lộ trình Phát triển Dự án DMAC

> **Đề tài:** Thiết kế và mô phỏng Bộ điều khiển Truy cập Bộ nhớ Trực tiếp (DMAC)  
> **Đơn vị thực hiện:** Nhóm 8 — Môn Kiến trúc Máy tính

---

## 1. Bài toán Thiết kế & Mục tiêu Kiến trúc

Trong hệ thống máy tính dùng chung Bus bộ nhớ, nếu CPU trực tiếp thực hiện sao chép khối dữ liệu theo cơ chế **Programmed I/O (PIO)**, CPU phải lặp lại chu trình đọc từng phần tử vào thanh ghi nội bộ rồi ghi sang địa chỉ đích, gây lãng phí chu kỳ xử lý và làm nghẽn khả năng tính toán song song.

Nhóm 8 thiết kế từ đầu một bộ điều khiển **DMAC (Direct Memory Access Controller)** hoàn chỉnh với mục tiêu:
1. Giải phóng CPU khỏi vòng lặp sao chép dữ liệu: CPU chỉ cấu hình một lần qua các thanh ghi điều khiển (**CSR**) rồi nhận thông báo kết thúc qua cờ trạng thái hoặc tín hiệu ngắt (**IRQ**).
2. Vận hành tin cậy trên hệ thống bộ nhớ có độ trễ biến thiên (**Wait-State**) nhờ giao thức bắt tay `req_valid` / `resp_ready`, kèm cơ chế bảo vệ quá hạn (**Timeout**) và kiểm tra hợp lệ tham số bằng phần cứng.
3. Cho phép lựa chọn linh hoạt giữa tối ưu thông lượng truyền (**Burst Mode**) và tối ưu độ phản hồi của CPU (**Cycle Stealing Mode**), đồng thời lượng hóa sự đánh đổi này bằng mô phỏng thực nghiệm có kiểm chứng tự động.

---

## 2. Sơ đồ Kiến trúc Hệ thống Tổng thể

```mermaid
flowchart LR
    CPU["CPU Bus Master Model"] -->|"Slave I/O: cs_n, ior_n, iow_n, ain, dbin"| CSR["CSR & Config Validator (M2)"]
    CSR -->|"irq"| CPU
    CSR -->|"cfg_*, task_start_pulse"| IFACE["DMA Bus Interface (M3)"]
    CSR -->|"cfg_*, task_start_pulse"| CORE["Flow-Through Core: Controller + Datapath (M4)"]
    IFACE <-->|"hreq / hlda"| ARB["System Bus Arbiter & Mux (M3)"]
    IFACE -->|"bus_granted"| CORE
    IFACE -->|"bus_granted"| ADAPT["Memory Bus Adapter (M1)"]
    CORE <-->|"req_valid, req_write, resp_ready"| ADAPT
    CPU <-->|"cpu_mem_*"| ARB
    ADAPT <-->|"mem_rd_n, mem_wr_n, mem_addr, mem_data"| ARB
    ARB <-->|"shared bus"| RAM["Synchronous RAM 256x8 + Wait-State (M1)"]
```

---

## 3. Phạm vi Thiết kế Chính thức

### 3.1. Phạm vi cốt lõi bắt buộc (Core Target Scope)
- **Kênh truyền:** 1 kênh DMA Memory-to-Memory (M2M), một miền xung nhịp đồng bộ (`clk`), dữ liệu `8-bit`, địa chỉ `8-bit` (không gian RAM `256 byte`), địa chỉ nguồn và đích tự tăng `+1` sau mỗi byte ghi thành công.
- **Đường dữ liệu Flow-Through:** Tách rõ pha đọc nguồn vào thanh ghi đệm `RegT` và pha ghi từ `RegT` ra đích để tương thích hoàn toàn với RAM một cổng dùng chung.
- **Chịu độ trễ bộ nhớ (Wait-State) & Timeout:** Hỗ trợ RAM phản hồi trễ từ `0` đến nhiều chu kỳ; tự động báo lỗi `MEM_TIMEOUT` hoặc `BUS_TIMEOUT` khi vượt ngưỡng `TIMEOUT_CYCLES`.
- **Không gian CSR `0x0..0x9`:** Đầy đủ cấu hình `MODE`, `SRC`, `DST`, `LEN`, xung lệnh `COMMAND.START`, trạng thái `STATUS` (`BUSY` chỉ đọc, `DONE`/`ERROR` kiểu `W1C`), `IRQ_ENABLE` và `ERROR_CODE` (`RANGE`, `OVERLAP`, `BUS_TIMEOUT`, `MEM_TIMEOUT`).
- **Hai chế độ phân xử Bus:** **Burst Mode** (truyền hết khối `LEN` mới nhả bus) và **Cycle Stealing Mode** (truyền trọn 1 word gồm 1 read + 1 write rồi nhả bus cho CPU).
- **Kiểm chứng & Thực nghiệm:** Bộ tự kiểm tra Scoreboard 256-byte, 7 bất biến giao thức, 20 kịch bản kiểm thử hướng đích (`T01..T20`), 20 random seeds và bộ đo hiệu năng xuất CSV/biểu đồ (**PIO vs Burst vs Cycle Stealing**).

### 3.2. Phạm vi mở rộng tùy chọn (chỉ mở khi toàn bộ `T01..T20` đã đạt `PASS`)
- Tổng hợp thử nghiệm trên FPGA để thu thập số liệu tài nguyên (LUT/FF) và tần số cực đại (`Fmax`), hoặc mở rộng tham số hóa `DATA_WIDTH = 16/32-bit`.
- Các chủ đề nâng cao (Scatter-Gather DMA, đa kênh ưu tiên động, AXI4 đầy đủ, Cache Coherency/IOMMU) được phân tích ở phần tổng quan lý thuyết và hướng phát triển, không ghi nhận thành tính năng RTL nếu chưa có module và testbench kiểm chứng.

---

## 4. Lộ trình Phát triển 7 Mốc Kỹ thuật (`M0..M6`)

Dự án phát triển tuần tự từ gốc lên ngọn; mỗi mốc đều có điều kiện nghiệm thu rõ ràng trước khi chuyển sang mốc kế tiếp:

| Mốc | Tên giai đoạn | Sản phẩm bàn giao chính | Điều kiện nghiệm thu qua mốc (Exit Criteria) |
|---|---|---|---|
| **M0** | Kiến trúc & Khóa giao diện | Đặc tả `docs/spec/01..04`, hồ sơ `M1..M5`, khởi tạo repo GitHub | 5 thành viên thống nhất 100% tên cổng, độ rộng bit và cực tính trong `04_MODULE_INTERFACES.md` |
| **M1** | Khối cơ sở & Truyền cơ bản | `regn`, `counter_n`, `dmac_mem_adapter`, `sync_ram_wait` (0-wait), luồng truyền cơ bản của Core | Truyền đúng 1 byte và 5 byte ở điều kiện không stall; biên dịch sạch với `iverilog -g2012 -Wall` |
| **M2** | Giao thức Wait-State & Timeout | FSM `Controller` + `datapath` hoàn chỉnh handshake `req_valid`/`resp_ready` và `MEM_TIMEOUT` | Unit test lõi đạt `PASS` với read/write stall `1, 2, 7` chu kỳ và ca quá hạn `MEM_TIMEOUT` |
| **M3** | Thanh ghi CSR, Bảo vệ biên & IRQ | `dmac_cfg_check`, `Ctrl_reg_file` (`0x0..0x9`, `W1C`, `IRQ`, khóa ghi khi `BUSY`) | Unit test CSR đạt `PASS` các ca `LEN=0`, `RANGE`, `OVERLAP`, `W1C` trùng cạnh và khóa `BUSY` |
| **M4** | Phân xử Bus & Hai chế độ truyền | `dma_bus_interface`, `bus_arbiter`, `cpu_bus_master`, ghép `DMAC.v` cấp hệ thống | Burst và Cycle Stealing cho kết quả RAM giống hệt nhau; monitor xác nhận lịch nhường bus đúng đặc tả |
| **M5** | Kiểm chứng hồi quy & Thực nghiệm | `dmac_scoreboard`, `dmac_monitors`, regression `T01..T20` + 20 seeds, benchmark CSV & biểu đồ | 1 lệnh `run_regression.ps1` đạt `100% PASS`; sinh đủ bảng CSV và biểu đồ thực nghiệm thật |
| **M6** | Tổng hợp Báo cáo, Slide & Demo | Báo cáo hoàn chỉnh 6 chương, Slide thuyết trình Beamer, kịch bản Demo 4 tình huống | Mọi số liệu/biểu đồ trong báo cáo truy vết được về lệnh chạy và commit trên nhánh `main` |

---

## 5. Nguyên tắc Chất lượng & Nghiệm thu Nội bộ

1. **Độc lập giữa Thiết kế và Kiểm chứng:** Scoreboard tính toán trạng thái RAM kỳ vọng độc lập hoàn toàn với FSM bên trong DMAC; mỗi PR sửa RTL cần một thành viên khác review.
2. **Kiểm tra toàn vẹn không gian nhớ:** Một ca sao chép `LEN` byte chỉ được tính là đúng khi **(a)** `LEN` byte vùng đích mang giá trị đúng, **(b)** toàn bộ `256 - LEN` byte còn lại trong RAM không bị ghi đè, và **(c)** tổng số giao dịch ghi được commit bằng đúng `LEN`.
3. **Nhất quán giữa Thực tế và Báo cáo:** Mọi bảng biểu, giản đồ xung và nhận xét định lượng trong báo cáo chỉ được xuất bản từ kết quả chạy thật của phiên bản mã nguồn trên nhánh `main`.
