# Hồ sơ Công việc Chi tiết — M1: Nguyễn Thị Minh Thúy

> **Vai trò:** Thiết kế Phần tử Nhớ Cơ sở, Khối Giao tiếp Bus Bộ nhớ (`Memory Adapter`), Mô hình RAM có Độ trễ & Phân tích Hiệu năng Thực nghiệm  
> **File nhật ký AI cá nhân:** `docs/ai/status/M1_thuy.status.md`  
> **Hợp đồng cổng bắt buộc tuân thủ:** `docs/spec/04_MODULE_INTERFACES.md` (Mục 1)

---

## 1. Tổng quan Trách nhiệm của Bạn

Công việc của bạn kết nối trực tiếp lý thuyết nền tảng về **3 đường Bus hệ thống (Address, Data, Control) và Bộ nhớ** ở Chương 1 với phần cứng thực tế và số liệu đánh giá ở Chương 6:

1. **Thiết kế RTL tổng hợp được trong bộ DMAC (`rtl/`):**
   - `rtl/regn.v`: Thanh ghi dữ liệu/địa chỉ `N-bit` chuẩn hóa dùng làm nền tảng cho toàn bộ `datapath.v` (`RegA`, `RegB`, `RegT`).
   - `rtl/counter_n.v`: Bộ đếm lên `N-bit` có nạp giá trị đầu (`load`) và cho phép đếm (`en`), dùng làm bộ đếm word `Cnt_i` (`9-bit`).
   - `rtl/dmac_mem_adapter.v`: Khối cầu nối chuyển đổi yêu cầu đọc/ghi nội bộ từ lõi DMAC (`req_valid`, `req_write`, `req_addr`, `req_wdata`) ra các đường tín hiệu của Bus bộ nhớ hệ thống (`mem_rd_n`, `mem_wr_n`, `mem_addr`, `mem_wdata`, `bus_oe`).
2. **Thiết kế Mô hình Phần cứng Kiểm chứng (`tb/models/` & `tb/tests/`):**
   - `tb/models/sync_ram_wait.v`: Mô hình bộ nhớ RAM đồng bộ `256 x 8-bit` có khả năng cấu hình số chu kỳ trễ (`cfg_latency = 0..15`) và hủy giao dịch treo an toàn.
   - `tb/tests/tb_mem_subsys_unit.v`: Testbench đơn vị tự kiểm tra các module của bạn (đóng góp trực tiếp cho kịch bản `T08`, `T09`, `T10`).
3. **Thực nghiệm & Báo cáo:**
   - `scripts/plot_benchmark.py`: Script Python đọc `results/benchmark/benchmark_results.csv` và vẽ 3 biểu đồ chuẩn.
   - Biên soạn **Chương 1**, **Chương 6**, quản lý từ điển `GLOSSARY.md` và danh mục tài liệu tham khảo học thuật.

---

## 2. Hướng dẫn Thiết kế Kỹ thuật Từng Module Verilog

### 2.1. `rtl/regn.v` và `rtl/counter_n.v`
- Khai báo đúng danh sách cổng tại Mục 1.1 và 1.2 của `docs/spec/04_MODULE_INTERFACES.md`.
- **Thứ tự ưu tiên trong khối `always @(posedge clk or negedge rst_n)`:**
  - Với `regn`: `!rst_n` $\rightarrow$ `q <= {WIDTH{1'b0}}`; `else if (clr)` $\rightarrow$ `q <= {WIDTH{1'b0}}`; `else if (en)` $\rightarrow$ `q <= d`; ngược lại giữ nguyên `q`.
  - Với `counter_n`: `!rst_n` $\rightarrow$ `count <= {WIDTH{1'b0}}`; `else if (load)` $\rightarrow$ `count <= d`; `else if (en)` $\rightarrow$ `count <= count + 1'b1`; ngược lại giữ nguyên `count`.
- **Lưu ý tránh lỗi:** Không dùng hằng số cứng `8'b0` bên trong module có `parameter WIDTH`; luôn dùng `{WIDTH{1'b0}}` để khi `datapath.v` của M4 truyền `WIDTH = 9` cho bộ đếm không bị cảnh báo cắt bit!

### 2.2. `rtl/dmac_mem_adapter.v`
- Nhiệm vụ cốt lõi: Đảm bảo **DMAC tuyệt đối không phát tín hiệu đọc/ghi ra Bus khi chưa được cấp quyền (`bus_granted == 0`)** và chuyển đổi đúng cực tính:
  ```verilog
  wire active_req = bus_granted & req_valid;

  assign bus_oe     = bus_granted;
  assign mem_rd_n   = (active_req && !req_write) ? 1'b0 : 1'b1; // Active-low Read
  assign mem_wr_n   = (active_req &&  req_write) ? 1'b0 : 1'b1; // Active-low Write
  assign mem_addr   = active_req ? req_addr  : {ADDR_WIDTH{1'b0}};
  assign mem_wdata  = active_req ? req_wdata : {DATA_WIDTH{1'b0}};

  assign resp_ready = active_req ? mem_ready : 1'b0;
  assign resp_rdata = mem_rdata;
  ```
- **Vì sao thiết kế này rất sạch?** Tín hiệu nội bộ của Core luôn là active-high (`req_valid`, `req_write`), còn chuyển đổi sang active-low (`mem_rd_n`, `mem_wr_n`) chỉ diễn ra đúng một lần tại module của bạn — không bao giờ xảy ra lỗi đảo cực tính hai lần!

### 2.3. `tb/models/sync_ram_wait.v`
- Khai báo mảng nhớ `reg [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];` (`256 byte`).
- Khi có yêu cầu hợp lệ (`!mem_rd_n || !mem_wr_n`):
  - Nếu `cfg_latency == 0`: `mem_ready` bằng `1` ngay trong chu kỳ đó (`mem_rdata = mem[mem_addr]` tổ hợp để sẵn sàng trước cạnh lên; nếu `!mem_wr_n && mem_ready` thì tại `posedge clk` ghi `mem[mem_addr] <= mem_wdata`).
  - Nếu `cfg_latency > 0`: Dùng bộ đếm `wait_cnt`. Trong các chu kỳ `wait_cnt < cfg_latency`, giữ `mem_ready = 0` và tăng `wait_cnt` ở mỗi `posedge clk`. Khi `wait_cnt == cfg_latency`, bật `mem_ready = 1` trong đúng chu kỳ hoàn tất để commit giao dịch rồi reset `wait_cnt <= 0`.
  - **Quy tắc hủy giao dịch treo (Chống ghi muộn):** Nếu đang đếm dở `wait_cnt` mà cả `mem_rd_n == 1 && mem_wr_n == 1` (do DMAC bị reset hoặc timeout rút yêu cầu), phải lập tức xóa `wait_cnt <= 0` và **không** ghi vào mảng `mem`.

---

## 3. Kiểm thử Đơn vị của Riêng Bạn (`tb/tests/tb_mem_subsys_unit.v`)

Viết một testbench nhỏ nối trực tiếp: tín hiệu giả lập Core $\rightarrow$ `dmac_mem_adapter` $\rightarrow$ `sync_ram_wait`, đồng thời kiểm tra `regn` và `counter_n` (`WIDTH=9` đếm tới `256`):
1. Thử `bus_granted = 0` nhưng `req_valid = 1`: xác nhận `mem_rd_n == 1`, `mem_wr_n == 1`, `resp_ready == 0` và RAM không bị ghi.
2. Thử ghi và đọc lại các mẫu dữ liệu `0x00, 0xFF, 0xAA, 0x55` (`T08`) với `cfg_latency = 0, 2, 7`: xác nhận mỗi lần ghi chỉ commit đúng 1 lần và dữ liệu đọc ra khớp 100%.
3. Thử rút `req_valid = 0` ở chu kỳ chờ thứ 2 khi `cfg_latency = 5`: xác nhận RAM hủy bộ đếm chờ và ô nhớ đích giữ nguyên giá trị cũ.

Lệnh tự kiểm tra trên máy của bạn:
```powershell
New-Item -ItemType Directory -Path build -Force | Out-Null
iverilog -g2012 -Wall -o build/m1_unit.vvp rtl/regn.v rtl/counter_n.v rtl/dmac_mem_adapter.v tb/models/sync_ram_wait.v tb/tests/tb_mem_subsys_unit.v
vvp build/m1_unit.vvp
```

---

## 4. Checklist Tiến độ theo Mốc `M0..M6`

- [ ] **M0:** Đọc kỹ `04_MODULE_INTERFACES.md` (Mục 1) và `GLOSSARY.md`.
- [ ] **M1:** Hoàn thành `rtl/regn.v`, `rtl/counter_n.v`, `rtl/dmac_mem_adapter.v` và `sync_ram_wait.v` cơ bản; bàn giao cho M4 (Mạnh) dùng trong `datapath.v`; viết nháp Chương 1.
- [ ] **M2:** Hoàn thiện tính năng `cfg_latency` (`0..15`) và hủy pending request trong `sync_ram_wait.v`; chạy `PASS` `tb_mem_subsys_unit.v`.
- [ ] **M5:** Viết `scripts/plot_benchmark.py` vẽ 3 biểu đồ từ file CSV của M5 (Huy).
- [ ] **M6:** Hoàn thiện Chương 1, Chương 6 và danh mục Tài liệu tham khảo.

---

## 5. Câu hỏi Chuẩn bị Bảo vệ Trước Giảng viên

1. **Hỏi:** *Trong hệ thống DMAC của nhóm, em thiết kế những module Verilog nào và chúng giải quyết vấn đề gì?*  
   **Gợi ý trả lời:** Em thiết kế các phần tử tuần tự chuẩn hóa (`regn.v`, `counter_n.v` hỗ trợ tham số hóa độ rộng 9-bit chống tràn), khối `dmac_mem_adapter.v` chuyển đổi giao thức bắt tay nội bộ `req_valid`/`resp_ready` ra 3 đường Address/Data/Control Bus hệ thống có khóa bảo vệ theo `bus_granted`, và mô hình `sync_ram_wait.v` tạo độ trễ bộ nhớ khả lập trình để kiểm chứng wait-state.
2. **Hỏi:** *Tại sao cần tách riêng `dmac_mem_adapter` và khóa theo tín hiệu `bus_granted`?*  
   **Gợi ý trả lời:** Vì Bus bộ nhớ dùng chung cho cả CPU và DMAC; khóa `mem_rd_n`/`mem_wr_n` theo `bus_granted` tại adapter đảm bảo DMAC không bao giờ phát nhầm xung điều khiển lên Control Bus khi chưa nhận `HLDA`, đồng thời gom việc chuyển đổi cực tính active-low về một điểm duy nhất.
3. **Hỏi:** *Khi truyền khối dữ liệu rất nhỏ (ví dụ `LEN = 1` hoặc `4` byte), tại sao tốc độ hiệu dụng của DMA chưa vượt xa PIO?*  
   **Gợi ý trả lời:** Vì CPU vẫn mất một số chu kỳ cố định để ghi các thanh ghi cấu hình CSR (`SRC`, `DST`, `LEN`, `MODE`, `START`) và xin quyền bus; chỉ khi `LEN` đủ lớn (ví dụ `16..128` byte), chi phí cấu hình này mới được khấu hao trên nhiều byte dữ liệu (minh họa trực tiếp trên biểu đồ `cycles_per_word` ở Chương 6).
