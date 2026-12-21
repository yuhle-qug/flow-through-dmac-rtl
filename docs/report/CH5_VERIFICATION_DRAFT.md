# Chương 5. Xây dựng Môi trường Kiểm chứng Tự động & Kết quả Mô phỏng *(Bản thảo M5)*

> **Phụ trách:** Lê Quang Huy (`M5`) — Nhóm 8  
> **Trạng thái tài liệu:** Đã chạy tích hợp toàn hệ thống `M1..M5` trên commit nền `87393bc` (kèm hardening 3 điểm phản hồi từ `M4` trên nhánh `feat/m5-hardening-benchmark-handoff`) bằng `Icarus Verilog version 12.0 (devel) (s20150603-1110-g18392a46)` với cờ `-g2012 -Wall` (`0` cảnh báo). Mục duy nhất còn mở là cơ chế **`STATUS W1C`** trong `Ctrl_reg_file.v` (`M2`) cho ca `T18` và Bước 4 của Demo trực tiếp.

---

## 5.1. Kiến trúc Môi trường Kiểm chứng Tự động (Self-Checking Testbench)

Để tránh hạn chế của phương pháp kiểm chứng thủ công (chỉ quan sát dạng sóng bằng mắt thường hoặc chỉ kiểm tra giá trị cuối cùng tại một vài ô nhớ đích), Nhóm 8 xây dựng môi trường kiểm chứng tự động tại `tb/DMAC_tb.v` kết hợp giữa các mô hình phần cứng ngoại vi (`sync_ram_wait`, `bus_arbiter`, `cpu_bus_master`) và hai khối giám sát độc lập chạy song song tại mọi cạnh xung nhịp (`dmac_scoreboard`, `dmac_monitors`):

```mermaid
flowchart LR
    TB["DMAC_tb Stimulus & Watchdog"] -->|"CSR Config & START"| DUT["DMAC Top-Level (rtl/DMAC.v)"]
    DUT <-->|"HRQ / HLDA & Mem Bus"| ARB["bus_arbiter"]
    CPU["cpu_bus_master"] <-->|"CPU Traffic"| ARB
    ARB <-->|"Wait-State Bus + Stall Injector"| RAM["sync_ram_wait (256x8)"]
    DUT -.->|"Bus, Core & Status Tap"| MON["dmac_monitors (INV-01..INV-07)"]
    DUT -.->|"Commit Edge Tap"| SB["dmac_scoreboard (256B Shadow RAM)"]
    MON -->|"Violation -> $fatal(1)"| EXIT["Exit Code != 0"]
    SB -->|"Mismatch -> $fatal(1)"| EXIT
```

### Nguyên tắc thiết kế môi trường kiểm chứng
1. **Độc lập hoàn toàn với DUT:** Khối `dmac_scoreboard` chỉ đọc ảnh chụp RAM trước tác vụ (`pre_ram[0:255]`) và các tham số đầu vào (`SRC`, `DST`, `LEN`), sau đó tự tính toán mảng kỳ vọng `exp_ram[0:255]` theo đúng định nghĩa sao chép khối dữ liệu mà không chia sẻ bất kỳ trạng thái FSM nào của `Controller.v`.
2. **Watchdog & Bộ chèn stall ngoài RAM:** Mọi ca kiểm thử chờ hoàn tất tác vụ đều bị ràng buộc bởi bộ đếm chu kỳ tối đa (`max_cycles`). Để kiểm tra chính xác biên `MEM_TIMEOUT = 64` chu kỳ (vượt quá giới hạn `cfg_latency <= 15` của `sync_ram_wait`), `DMAC_tb.v` tích hợp bộ chèn stall bên ngoài RAM che `mem_rd_n/mem_wr_n` trước khi vào RAM.
3. **Kỷ luật mã thoát (Exit Code Discipline):** Bất kỳ sai lệch dữ liệu, số lần commit hay vi phạm giao thức nào đều trả về mã thoát khác `0` cho `scripts/run_regression.ps1`, loại bỏ hoàn toàn hiện tượng "dương tính giả".

---

## 5.2. Cơ chế Đối chiếu 256-Byte Scoreboard (`dmac_scoreboard.v`)

Trước mỗi lần kích hoạt `COMMAND.START = 1`, testbench nạp toàn bộ 256 ô nhớ của `sync_ram_wait` vào mảng tham chiếu `pre_ram`. Trong quá trình DMAC vận hành, Scoreboard theo dõi các giao dịch hoàn tất tại đúng cạnh lên `posedge clk` thỏa mãn `hlda && bus_oe && mem_ready`:
- **Kiểm tra vùng hợp lệ trực tiếp (Live Bounds Check):** Mọi giao dịch ghi được commit cho tác vụ hợp lệ phải nằm trọn trong `[DST, DST + LEN - 1]`. Nếu tác vụ đã bị từ chối (`LEN = 0`, `RANGE`, `OVERLAP`) mà vẫn xuất hiện giao dịch ghi, Scoreboard báo lỗi ngay lập tức.
- **Kiểm tra hậu kiểm toàn bộ không gian 256 byte:** Khi tác vụ kết thúc, Scoreboard đối chiếu cả `LEN` byte vùng đích lẫn toàn bộ `256 - LEN` byte vùng nhớ bảo vệ ngoài đích, đồng thời yêu cầu `dma_read_commits == LEN` và `dma_write_commits == LEN`. Đối với trường hợp hủy giữa phiên (`MEM_TIMEOUT` hoặc `rst_n`), Scoreboard chỉ cho phép đúng phần tiền tố `K` byte đã commit (`K <= LEN`) thay đổi khớp với nguồn và phần còn lại phải giữ nguyên tuyệt đối.

---

## 5.3. Giám sát 7 Bất biến Giao thức Liên tục (`dmac_monitors.v`)

Khối `dmac_monitors` chạy nền ở mọi cạnh `posedge clk` để kiểm chứng 7 bất biến phần cứng cốt lõi:

| Mã Bất biến | Nội dung kiểm tra tại cạnh xung nhịp | Hậu quả nếu vi phạm |
|---|---|---|
| **INV-01** | DMAC chỉ phát `mem_rd_n = 0` hoặc `mem_wr_n = 0` khi `hlda && bus_oe == 1`, không đồng thời đọc + ghi; **và ở mức core**: `req_valid == 1` bắt buộc `bus_granted == 1`. | Xung đột bus, ghi rác, hoặc core không nhường bus khi Cycle Stealing làm `MEM_TIMEOUT` đếm oan trong lúc CPU giữ bus. |
| **INV-02** | Không bao giờ xảy ra `cpu_grant == 1 && dma_hlda == 1` trong cùng một chu kỳ. | Hai bus master cùng lái đường địa chỉ/dữ liệu xuống RAM. |
| **INV-03** | Trong các chu kỳ stall (`!mem_ready`), `mem_rd_n`, `mem_wr_n`, `mem_addr` và `mem_wdata` giữ nguyên bất biến. | Sai giao thức wait-state, RAM đọc/ghi sai địa chỉ. |
| **INV-04** | Mỗi giao dịch đọc hoàn tất (`read accept`) ghép đúng một giao dịch ghi (`write accept`) theo đúng chu trình Flow-Through. | Mất dữ liệu đệm hoặc ghi lặp một byte nhiều lần. |
| **INV-05** | Địa chỉ ghi commit nằm trong khoảng `[exp_dst, exp_dst + exp_len - 1]`. | Ghi đè ngoài vùng đích làm hỏng dữ liệu hệ thống. |
| **INV-06** | `STATUS.DONE` và `STATUS.ERROR` loại trừ lẫn nhau; khi `DONE` bật lên, số giao dịch ghi đã commit phải bằng đúng `LEN`. | Báo hoàn tất giả khi chưa truyền đủ dữ liệu. |
| **INV-07** | Sau khi kích hoạt `rst_n == 0` hoặc `abort_pulse` (Timeout), tuyệt đối không phát sinh yêu cầu hay ghi muộn (`late commit`) cho tới tác vụ mới. | Dữ liệu bị ghi âm thầm vào RAM sau khi DMAC đã báo lỗi. |

---

## 5.4. Kết quả Tự kiểm tra Hạ tầng & Gia cố theo Phản hồi `M4`

1. **Self-test hạ tầng (`tb/tests/tb_m5_checkers_self_test.v`):**
   - **Biên dịch RTL & Checkers:** `iverilog -g2012 -Wall` đạt `0` lỗi, `0` cảnh báo.
   - **Phần A (Positive Check):** Truyền 5 byte với độ trễ đọc `2` chu kỳ và độ trễ ghi `3` chu kỳ (kèm nhả bus xen kẽ); `0` lỗi Scoreboard & Monitor.
   - **Phần B (Fault Injection):** Tiêm lỗi phủ toàn bộ `INV-01..INV-07` — bao gồm cả lỗi **core-level `INV-01`** (`req_valid=1` khi `bus_granted=0` dù `dmac_mem_adapter` đã che bus). Kết quả bắt chính xác **9/9 phát hiện lỗi** (`M5 INFRASTRUCTURE SELF-TEST PASS`, mã thoát `0`).
2. **Ba điểm gia cố cấp hệ thống từ mutation testing của `M4`:**
   - **Core-level `INV-01`:** Thêm cổng `core_req_valid`, `core_bus_granted` vào `dmac_monitors.v`, nối trực tiếp tới `u_dmac.req_valid` và `u_dmac.bus_granted` trong `DMAC_tb.v`.
   - **Biên `MEM_TIMEOUT` (`T14`):** Kiểm tra chính xác `63` chu kỳ stall phải **PASS** (`75` chu kỳ tổng, cả đọc và ghi) và `64` chu kỳ stall phải báo **`ERROR_CODE = 4`** (đọc: `R=0, W=0`; ghi: `R=1, W=0`), không ghi muộn sau 6 chu kỳ quan sát và phục hồi sạch (`12` chu kỳ).
   - **Reset giữa giao dịch (`T15`):** Kích hoạt `rst_n = 0` tại 3 điểm: `Read-wait` (`writes_before_rst = 0`), `Write-wait` (`writes_before_rst = 0`), và `Cycle Stealing Yield-bus` (`writes_before_rst = 1`), quan sát 10 chu kỳ kiểm tra `INV-07`, xác nhận `STATUS = 0x00`, kiểm tra ảnh RAM 256 byte theo chế độ `SB_PARTIAL_ABORT`, sau đó chạy lại tác vụ phục hồi (`14` chu kỳ).

---

## 5.5. Bảng Tổng hợp Kết quả Kiểm thử Hệ thống `T01..T20` & Random Regression

> **Nguồn số liệu:** `results/regression/regression_summary.csv` (21/21 dòng `PASS`, exit code `0`, `SB_ERR=0, MON_ERR=0`).  
> **Công cụ & Commit nền:** `Icarus Verilog 12.0 -g2012 -Wall` trên commit `87393bc` + hardening trên nhánh `feat/m5-hardening-benchmark-handoff`.

| Nhóm Kịch bản | Mã Test | Kết quả thực đo | Trạng thái | Ghi chú |
|---|---|---|---|---|
| Khởi tạo & Reserved CSR | `T01, T20` | Reset toàn bộ CSR = `0x00`; ghi `RES2`/`0xA` đọc vẫn `0x00` | `PASS` | `tb_csr_unit.v` của `M2` đang chờ bổ sung |
| `LEN = 0` No-op | `T02` | `DONE=1, BUSY=0`, 0 giao dịch RAM | `PASS` | 256B bảo toàn tuyệt đối |
| Truyền dữ liệu chuẩn | `T03, T04, T05` | `LEN=1`: `8 cyc`; `LEN=5`: `16 cyc`; `LEN=128`: `262 cyc` | `PASS` | `wait=0, Burst` |
| Kiểm tra biên lỗi 9-bit | `T06, T07` | `RANGE`: `ERR=1`; `OVERLAP`: `ERR=2`; 0 giao dịch RAM | `PASS` | `dmac_cfg_check.v` (`M2`) |
| Mẫu dữ liệu bit | `T08` | `ALT_BITS (0x55/0xAA)`: `38 cyc`; `ALL01 (0x00/0xFF)`: `128 cyc (CS)` | `PASS` | Khớp từng byte vùng đích & ngoài đích |
| Wait-State cố định | `T09, T10` | `wait=1`: `38 cyc`; `wait=2`: `54 cyc`; `wait=7 (CS)`: `132 cyc` | `PASS` | `INV-03` giữ nguyên tín hiệu suốt stall |
| Random Wait-State | `T11` | **20/20** fixed seeds (`202601..202620`), `wait ∈ [0..7]`, có CPU nền | `PASS` | Tất cả `exit_code = 0` |
| Phân xử Bus & `BUS_TIMEOUT` | `T12, T13, T19` | `T19`: Burst `70 cyc` vs CS `175 cyc` (`LEN=16`); `T13`: `ERR=3`, 0 giao dịch | `PASS` | Đã kiểm chứng với `bus_arbiter` thật |
| Biên `MEM_TIMEOUT` (`63` vs `64`) | `T14` | RD/WR stall `63`: `PASS (75 cyc)`; RD stall `64`: `ERR=4, R=0, W=0`; WR stall `64`: `ERR=4, R=1, W=0`; recover `12 cyc` | `PASS` | Hardened theo phản hồi `M4` |
| Reset giữa giao dịch | `T15` | `RD_WAIT (w=0)`, `WR_WAIT (w=0)`, `CS_YIELD (w=1)` → `INV-07` sạch, recover `14 cyc` | `PASS` | Hardened theo phản hồi `M4` |
| Tuần tự & `IRQ`/`W1C` | `T16, T17, T18` | `T17_BACK2BACK_A`: `42 cyc`; `B`: `70 cyc`. **Mở:** `DEMO S4` dừng tại `IRQ did not clear after W1C` | `PARTIAL` | Chờ `M2` hoàn thiện `STATUS W1C` trong `Ctrl_reg_file.v` |

### Kết quả kiểm thử Unit Test độc lập trên `main` (`87393bc`)
- `tb/tests/tb_mem_subsys_unit.v` (`M1`): **PASS** (`3386 check`, exit `0`).
- `tb/tests/tb_bus_arb_unit.v` (`M3`): **PASS** (`T12, T13, T19`, exit `0`).
- `tb/tests/tb_core_wait.v` (`M4`): **PASS** (`30/30 tests`, exit `0`).

### Điểm mở đã ghi nhận trung thực từ `run_live_demo.ps1`
- Bước 1 (`5-word copy`), Bước 2 (`wait=4`), Bước 3 (`Burst 134 cyc / cpu_max_lat=133` vs `Cycle Stealing 351 cyc / cpu_max_lat=9`) đều **PASS**.
- Bước 4 bắt đúng `RANGE (ERR=1, IRQ=1)` và `MEM_TIMEOUT (ERR=4, IRQ=1)`, nhưng dừng ở kiểm tra xóa cờ bằng `W1C` (`[DEMO S4 FAIL] IRQ did not clear after W1C`, exit `1`) do `rtl/Ctrl_reg_file.v` của `M2` hiện còn chú thích `// STATUS W1C will be implemented in B6.`.

---

## 5.6. Số liệu Thực nghiệm Tiêu biểu (`results/benchmark/benchmark_results.csv`)

Bộ kịch bản `scripts/run_benchmark.ps1` đã chạy hoàn tất **75/75 điểm đo** (`15` điểm `C0_PIO` + `30` điểm `C1_BURST` + `30` điểm `C2_CYCLE_STEAL`, exit `0`). Bảng trích dẫn tại `ram_wait_cycles = 1` và CPU phát yêu cầu liên tục (`CONTINUOUS`):

| Cấu hình | `LEN` | `dma_task_cycles` | `cycles/word` | Throughput (`bits/cyc`) | `cpu_stall` | `cpu_lat_avg` | `cpu_lat_max` | `handovers` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `C0_PIO` | `1` | `8` | `8.00` | `1.00` | `0` | — | — | `0` |
| `C1_BURST` | `1` | `10` | `10.00` | `0.80` | `8` | `4.00` | `9` | `2` |
| `C2_CYCLE_STEAL` | `1` | `10` | `10.00` | `0.80` | `8` | `4.00` | `9` | `2` |
| `C0_PIO` | `16` | `128` | `8.00` | `1.00` | `0` | — | — | `0` |
| `C1_BURST` | `16` | `70` | `4.38` | `1.83` | `68` | `19.00` | `69` | `2` |
| `C2_CYCLE_STEAL` | `16` | `175` | `10.94` | `0.73` | `113` | `5.32` | `9` | `32` |
| `C0_PIO` | `128` | `1024` | `8.00` | `1.00` | `0` | — | — | `0` |
| `C1_BURST` | `128` | `518` | `4.05` | `1.98` | `516` | `131.00` | `517` | `2` |
| `C2_CYCLE_STEAL` | `128` | `1407` | `10.99` | `0.73` | `897` | `5.48` | `9` | `256` |

> **Nhận xét sơ bộ (sẽ phân tích sâu kèm 3 biểu đồ của `M1` ở Chương 6):**  
> Ở khối siêu nhỏ (`LEN = 1`), chi phí cấu hình/phân xử bus làm `DMAC` (`10 cyc`) chậm hơn `PIO` (`8 cyc`). Khi `LEN` tăng lên `128`, **Burst Mode** đạt tốc độ gần gấp đôi `PIO` (`518` vs `1024 cyc`), nhưng chặn CPU tối đa tới `517` chu kỳ. Ngược lại, **Cycle Stealing** chấp nhận tổng thời gian truyền dài hơn (`1407 cyc`) để khống chế độ trễ chờ bus cực đại của CPU cố định ở **`9` chu kỳ** (giảm **57.4 lần** so với Burst).
