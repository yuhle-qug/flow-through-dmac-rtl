# Đặc tả 04: Hợp đồng Cổng Tín hiệu Verilog Giữa Các Module (Interface Lock)

> **TRẠNG THÁI: KHÓA CỨNG (LOCKED CHO M0..M6).**  
> Mọi thành viên (`M1..M5`) và các AI hỗ trợ bắt buộc khai báo đúng tên module, tên tham số (`parameter`), tên cổng, chiều tín hiệu và độ rộng bit dưới đây.  
> Nếu cần đề xuất thay đổi bất kỳ dây tín hiệu nào, không được tự ý sửa âm thầm mà phải tạo yêu cầu trong `docs/ai/INTERFACE_REQUESTS.md`.

---

## 1. Các Khối Cơ sở & Memory Adapter — Phụ trách: `M1 (Minh Thúy)`

### 1.1. `rtl/regn.v` — Thanh ghi N-bit chuẩn hóa
```verilog
module regn #(
    parameter WIDTH = 8
) (
    input  wire             clk,
    input  wire             rst_n,   // Active-low async reset -> q <= 0
    input  wire             clr,     // Active-high sync clear -> q <= 0 (ưu tiên hơn en)
    input  wire             en,      // Active-high write enable -> q <= d
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] q
);
```

### 1.2. `rtl/counter_n.v` — Bộ đếm lên N-bit chuẩn hóa
```verilog
module counter_n #(
    parameter WIDTH = 9
) (
    input  wire             clk,
    input  wire             rst_n,   // Active-low async reset -> count <= 0
    input  wire             load,    // Active-high sync load -> count <= d (ưu tiên hơn en)
    input  wire             en,      // Active-high increment -> count <= count + 1'b1
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] count
);
```

### 1.3. `rtl/dmac_mem_adapter.v` — Khối Giao tiếp Bus Bộ nhớ
Chuyển đổi giao thức bắt tay nội bộ của Core ra các đường Address/Data/Control Bus hệ thống, có khóa an toàn theo `bus_granted`.
```verilog
module dmac_mem_adapter #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  bus_granted, // Chỉ phát lệnh ra bus khi == 1'b1

    // Phía Core (M4)
    input  wire                  req_valid,
    input  wire                  req_write,   // 0: Read, 1: Write
    input  wire [ADDR_WIDTH-1:0] req_addr,
    input  wire [DATA_WIDTH-1:0] req_wdata,
    output wire                  resp_ready,
    output wire [DATA_WIDTH-1:0] resp_rdata,

    // Phía System Memory Bus (nối ra Top DMAC -> Bus Arbiter/RAM)
    output wire                  bus_oe,      // 1 khi bus_granted == 1
    output wire                  mem_rd_n,    // Active-low: 0 khi bus_granted && req_valid && !req_write
    output wire                  mem_wr_n,    // Active-low: 0 khi bus_granted && req_valid && req_write
    output wire [ADDR_WIDTH-1:0] mem_addr,
    output wire [DATA_WIDTH-1:0] mem_wdata,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready
);
```

### 1.4. `tb/models/sync_ram_wait.v` — Mô hình RAM Đồng bộ có Wait-State
```verilog
module sync_ram_wait #(
    parameter ADDR_WIDTH      = 8,
    parameter DATA_WIDTH      = 8,
    parameter DEFAULT_LATENCY = 1   // Số chu kỳ stall mặc định trước khi bật mem_ready
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [3:0]            cfg_latency, // Cho phép testbench đổi số chu kỳ wait động (0..15)
    input  wire                  mem_rd_n,    // Active-low read request
    input  wire                  mem_wr_n,    // Active-low write request
    input  wire [ADDR_WIDTH-1:0] mem_addr,
    input  wire [DATA_WIDTH-1:0] mem_wdata,
    output wire [DATA_WIDTH-1:0] mem_rdata,
    output wire                  mem_ready
);
```

---

## 2. Khối Kiểm tra Tham số & Thanh ghi CSR — Phụ trách: `M2 (Thùy Dương)`

### 2.1. `rtl/dmac_cfg_check.v` — Khối Kiểm tra Hợp lệ Tổ hợp
```verilog
module dmac_cfg_check #(
    parameter ADDR_WIDTH = 8,
    parameter LEN_WIDTH  = 8
) (
    input  wire [ADDR_WIDTH-1:0] src_addr,
    input  wire [ADDR_WIDTH-1:0] dst_addr,
    input  wire [LEN_WIDTH-1:0]  xfer_len,
    output wire                  is_zero_len, // 1 khi xfer_len == 0
    output wire                  err_range,   // 1 khi vượt quá 256 byte (tính bằng 9-bit)
    output wire                  err_overlap, // 1 khi hai đoạn giao nhau (chỉ xét khi !is_zero_len && !err_range)
    output wire                  cfg_valid    // 1 khi !is_zero_len && !err_range && !err_overlap
);
```

### 2.2. `rtl/Ctrl_reg_file.v` — Khối Thanh ghi Điều khiển & Trạng thái (`0x0..0x9`)
```verilog
module Ctrl_reg_file #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8,
    parameter LEN_WIDTH  = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // Giao diện CPU Slave
    input  wire                  cs_n,
    input  wire                  ior_n,
    input  wire                  iow_n,
    input  wire [3:0]            ain,
    input  wire [DATA_WIDTH-1:0] dbin_in,
    output wire [DATA_WIDTH-1:0] dbin_out,
    output wire                  dbin_oe,     // 1 khi (!cs_n && !ior_n)

    // Cấu hình đã chốt xuất sang Bus Interface (M3) & Core (M4)
    output reg                   cfg_mode,    // 0: Burst, 1: Cycle Stealing
    output reg  [ADDR_WIDTH-1:0] cfg_src,
    output reg  [ADDR_WIDTH-1:0] cfg_dst,
    output reg  [LEN_WIDTH-1:0]  cfg_len,
    output reg                   task_start_pulse, // Xung 1 chu kỳ phát động tác vụ hợp lệ

    // Tín hiệu kết thúc / lỗi từ Bus Interface (M3) & Core (M4) trả về
    input  wire                  hw_done_pulse,
    input  wire                  hw_err_pulse,
    input  wire [2:0]            hw_err_code, // 3: BUS_TIMEOUT, 4: MEM_TIMEOUT

    // Trạng thái & Ngắt xuất ra hệ thống
    output reg                   busy,
    output reg                   done,
    output reg                   error,
    output reg  [2:0]            error_code,  // 0:NONE, 1:RANGE, 2:OVERLAP, 3:BUS_TO, 4:MEM_TO
    output wire                  irq
);
```

---

## 3. Khối Giao diện Quyền Bus & Trọng tài Hệ thống — Phụ trách: `M3 (Đăng Hiếu)`

> **Ghi chú ngôn ngữ:** Đặt tên module là `dma_bus_interface` thay vì `interface` vì `interface` là từ khóa bảo lưu của chuẩn SystemVerilog IEEE 1800-2012 (`iverilog -g2012`).

### 3.1. `rtl/dma_bus_interface.v` — Quản lý Bắt tay Bus (`HRQ`/`HLDA`) & `BUS_TIMEOUT`
```verilog
module dma_bus_interface #(
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire clk,
    input  wire rst_n,

    // Tín hiệu ngoại vi & Trọng tài Bus bên ngoài
    input  wire dreq,              // Cho phép yêu cầu DMA (mức 1 trong M2M chuẩn)
    input  wire hlda,              // Hold Acknowledge từ Arbiter
    output wire hreq,              // Hold Request gửi tới Arbiter
    output wire dack,              // DMA Acknowledge

    // Điều khiển tác vụ nội bộ (nối với M2 & M4)
    input  wire task_start_pulse,  // Bắt đầu phiên tác vụ mới từ CSR
    input  wire cfg_mode,          // 0: Burst, 1: Cycle Stealing (1-word)
    input  wire word_done_pulse,   // Xung báo xong 1 word từ Core (còn word tiếp theo)
    input  wire core_done_pulse,   // Xung báo xong toàn bộ LEN word từ Core
    input  wire core_abort_pulse,  // Xung hủy do MEM_TIMEOUT từ Core

    output wire task_active,       // 1 xuyên suốt phiên tác vụ
    output wire bus_granted,       // 1 khi DMAC thực sự nắm quyền phát giao dịch lên Bus
    output wire bus_timeout_pulse  // Xung 1 chu kỳ khi chờ hlda chạm TIMEOUT_CYCLES (mã lỗi 3)
);
```

### 3.2. `tb/models/bus_arbiter.v` — Trọng tài & Bộ ghép kênh Bus Dùng chung
```verilog
module bus_arbiter #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // Giao diện phía CPU Bus Master
    input  wire                  cpu_req,
    output wire                  cpu_grant,
    input  wire                  cpu_rd_n,
    input  wire                  cpu_wr_n,
    input  wire [ADDR_WIDTH-1:0] cpu_addr,
    input  wire [DATA_WIDTH-1:0] cpu_wdata,
    output wire [DATA_WIDTH-1:0] cpu_rdata,
    output wire                  cpu_ready,

    // Giao diện phía DMAC Master
    input  wire                  dma_hreq,
    output wire                  dma_hlda,
    input  wire                  dma_bus_oe,
    input  wire                  dma_rd_n,
    input  wire                  dma_wr_n,
    input  wire [ADDR_WIDTH-1:0] dma_addr,
    input  wire [DATA_WIDTH-1:0] dma_wdata,
    output wire [DATA_WIDTH-1:0] dma_rdata,
    output wire                  dma_ready,

    // Giao diện nối xuống Shared RAM (sync_ram_wait)
    output wire                  ram_rd_n,
    output wire                  ram_wr_n,
    output wire [ADDR_WIDTH-1:0] ram_addr,
    output wire [DATA_WIDTH-1:0] ram_wdata,
    input  wire [DATA_WIDTH-1:0] ram_rdata,
    input  wire                  ram_ready
);
```

### 3.3. `tb/models/cpu_bus_master.v` — Mô hình CPU Tranh chấp Bus & Đo Stall
```verilog
module cpu_bus_master #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  enable_traffic,
    input  wire [3:0]            req_gap_cycles,  // 0: liên tục, >0: thưa theo chu kỳ nghỉ
    input  wire [ADDR_WIDTH-1:0] safe_base_addr,  // Vùng địa chỉ đọc/ghi không đụng vùng đích DMA

    output reg                   cpu_req,
    input  wire                  cpu_grant,
    output wire                  cpu_rd_n,
    output wire                  cpu_wr_n,
    output reg  [ADDR_WIDTH-1:0] cpu_addr,
    output reg  [DATA_WIDTH-1:0] cpu_wdata,
    input  wire [DATA_WIDTH-1:0] cpu_rdata,
    input  wire                  cpu_ready,

    // Thống kê phục vụ Thực nghiệm Chương 6
    output reg  [31:0]           stat_done_reqs,
    output reg  [31:0]           stat_bus_stall_cycles,
    output reg  [31:0]           stat_max_req_latency
);
```

---

## 4. Phần Lõi Flow-Through (Datapath, Controller, Core) — Phụ trách: `M4 (Đức Mạnh)`

### 4.1. `rtl/datapath.v` — Đường dữ liệu bảo toàn ngữ cảnh
```verilog
module datapath #(
    parameter ADDR_WIDTH  = 8,
    parameter DATA_WIDTH  = 8,
    parameter LEN_WIDTH   = 8,
    parameter COUNT_WIDTH = 9
) (
    input  wire                   clk,
    input  wire                   rst_n,

    // Cấu hình đầu vào từ CSR
    input  wire [ADDR_WIDTH-1:0]  cfg_src,
    input  wire [ADDR_WIDTH-1:0]  cfg_dst,
    input  wire [LEN_WIDTH-1:0]   cfg_len,

    // Xung điều khiển từ Controller
    input  wire                   load_init,    // Nạp cfg_src->RegA, cfg_dst->RegB, 0->Cnt_i, xóa RegT
    input  wire                   latch_rdata,  // Chốt resp_rdata vào thanh ghi đệm RegT
    input  wire                   commit_word,  // Tăng RegA+1, RegB+1, Cnt_i+1 khi write hoàn tất

    // Dữ liệu đọc từ Memory Adapter
    input  wire [DATA_WIDTH-1:0]  resp_rdata,

    // Ngõ ra địa chỉ, dữ liệu đệm và cờ so sánh
    output wire [ADDR_WIDTH-1:0]  curr_src_addr,
    output wire [ADDR_WIDTH-1:0]  curr_dst_addr,
    output wire [DATA_WIDTH-1:0]  buf_wdata,
    output wire [COUNT_WIDTH-1:0] words_done,
    output wire                   more_words,   // 1 khi words_done < cfg_len
    output wire                   last_word     // 1 khi (words_done + 1) == cfg_len
);
```

### 4.2. `rtl/Controller.v` — Máy trạng thái FSM chịu Wait-State & `MEM_TIMEOUT`
```verilog
module Controller #(
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire clk,
    input  wire rst_n,

    // Phối hợp tác vụ & quyền Bus
    input  wire task_start_pulse,
    input  wire cfg_mode,           // 0: Burst, 1: Cycle Stealing
    input  wire bus_granted,
    input  wire bus_timeout_abort,  // Nối từ bus_timeout_pulse của M3 để hủy về IDLE

    // Cờ trạng thái từ Datapath
    input  wire more_words,
    input  wire last_word,

    // Điều khiển sang Datapath
    output wire load_init,
    output wire latch_rdata,
    output wire commit_word,

    // Handshake bộ nhớ sang Memory Adapter
    output wire req_valid,
    output wire req_write,          // 0: Read, 1: Write
    input  wire resp_ready,

    // Phản hồi kết quả sang Bus Interface & CSR
    output wire word_done_pulse,    // Xung 1 chu kỳ khi xong 1 word nhưng vẫn còn word kế tiếp
    output wire core_done_pulse,    // Xung 1 chu kỳ khi hoàn tất toàn bộ LEN word
    output wire mem_timeout_pulse   // Xung 1 chu kỳ khi chờ resp_ready chạm TIMEOUT_CYCLES (mã lỗi 4)
);
```

### 4.3. `rtl/core.v` — Khối Đóng gói Controller + Datapath
```verilog
module core #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter COUNT_WIDTH    = 9,
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire                  task_start_pulse,
    input  wire                  cfg_mode,
    input  wire [ADDR_WIDTH-1:0] cfg_src,
    input  wire [ADDR_WIDTH-1:0] cfg_dst,
    input  wire [LEN_WIDTH-1:0]  cfg_len,

    input  wire                  bus_granted,
    input  wire                  bus_timeout_abort,

    // Handshake sang Memory Adapter (M1)
    output wire                  req_valid,
    output wire                  req_write,
    output wire [ADDR_WIDTH-1:0] req_addr,
    output wire [DATA_WIDTH-1:0] req_wdata,
    input  wire                  resp_ready,
    input  wire [DATA_WIDTH-1:0] resp_rdata,

    // Xung trạng thái ra ngoài
    output wire                  word_done_pulse,
    output wire                  core_done_pulse,
    output wire                  mem_timeout_pulse
);
```

---

## 5. Module Tích hợp Cấp Cao (Top-Level) — Phụ trách: `M5 (Quang Huy)`

### 5.1. `rtl/DMAC.v` — Cổng Giao tiếp Chuẩn Cấp Hệ thống
```verilog
module DMAC #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // 1. Giao diện CPU Slave cấu hình CSR
    input  wire                  cs_n,
    input  wire                  ior_n,
    input  wire                  iow_n,
    input  wire [3:0]            ain,
    inout  wire [DATA_WIDTH-1:0] dbin,        // Gán: dbin = dbin_oe ? dbin_out : {DATA_WIDTH{1'bz}}
    output wire                  irq,

    // 2. Giao diện Bắt tay Ngoại vi & Trọng tài Bus
    input  wire                  dreq,
    output wire                  hreq,
    input  wire                  hlda,
    output wire                  dack,

    // 3. Giao diện Master trên System Memory Bus
    output wire                  bus_oe,
    output wire                  mem_rd_n,
    output wire                  mem_wr_n,
    output wire [ADDR_WIDTH-1:0] mem_addr,
    output wire [DATA_WIDTH-1:0] mem_wdata,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready
);
```

> **Quy tắc gộp tín hiệu lỗi tại `DMAC.v` gửi vào `Ctrl_reg_file`:**
> - `hw_done_pulse = core_done_pulse;`
> - `hw_err_pulse  = bus_timeout_pulse | mem_timeout_pulse;`
> - `hw_err_code   = bus_timeout_pulse ? 3'd3 : (mem_timeout_pulse ? 3'd4 : 3'd0);`
