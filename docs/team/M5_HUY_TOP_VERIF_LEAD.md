# Hồ sơ Công việc Chi tiết — M5: Lê Quang Huy (Nhóm trưởng)

> **Vai trò:** Tích hợp Cấp cao (`DMAC.v`), Thiết kế Scoreboard 256-Byte & Protocol Monitors, Tự động hóa Regression/Benchmark & Điều phối Dự án  
> **File nhật ký AI cá nhân:** `docs/ai/status/M5_huy.status.md`  
> **Bảng điều khiển cấp nhóm do bạn quản lý:** `docs/ai/MILESTONE_BOARD.md`  
> **Hợp đồng cổng bắt buộc tuân thủ:** `docs/spec/04_MODULE_INTERFACES.md` (Mục 5) & `docs/verification/01_TEST_MATRIX_T01_T20.md`

---

## 1. Tổng quan Trách nhiệm của Bạn

Với vai trò Nhóm trưởng kiêm Trưởng nhóm Tích hợp & Kiểm chứng, bạn giữ **chốt chặn chất lượng cuối cùng** của toàn bộ hệ thống phần cứng và số liệu báo cáo:

1. **Thiết kế RTL Tích hợp Cấp cao (`rtl/`):**
   - `rtl/DMAC.v`: Ghép nối chính xác tất cả các phân hệ của M1 (`dmac_mem_adapter`), M2 (`Ctrl_reg_file` + `dmac_cfg_check`), M3 (`dma_bus_interface`) và M4 (`core`), xử lý buffer hai chiều `inout dbin` ở biên module và tổng hợp đường báo lỗi `hw_err_pulse` / `hw_err_code`.
2. **Thiết kế Hạ tầng Kiểm chứng Tự động bằng Verilog (`tb/checkers/`, `tb/`):**
   - `tb/checkers/dmac_scoreboard.v`: Mô hình tham chiếu độc lập chụp ảnh toàn bộ `256 byte` RAM trước mỗi tác vụ, tính toán kết quả kỳ vọng và kiểm chứng cả vùng đích lẫn toàn bộ vùng nhớ bảo vệ ngoài đích, kèm bộ đếm số giao dịch Read/Write thực tế.
   - `tb/checkers/dmac_monitors.v`: Khối giám sát liên tục tại mỗi cạnh clock cho **7 bất biến phần cứng (`INV-01..INV-07`)**, bao gồm kiểm tra quyền chủ bus, độ ổn định tín hiệu trong stall và phát hiện lỗi ghi muộn (late-commit) sau reset/timeout.
   - `tb/DMAC_tb.v` & các kịch bản tích hợp cấp hệ thống: Kết nối `DMAC`, `bus_arbiter`, `cpu_bus_master`, `sync_ram_wait`, Scoreboard và Monitors để chạy toàn bộ `T01..T20` cùng 20 random seeds.
3. **Tự động hóa Script & Quản lý Dự án (`scripts/`, Báo cáo & Slide):**
   - `scripts/run_regression.ps1`: Biên dịch và chạy toàn bộ ma trận test bằng 1 lệnh, kiểm tra exit code và xuất `results/regression/regression_summary.csv`.
   - `scripts/run_benchmark.ps1`: Chạy các kịch bản đối chứng `PIO (C0)` vs `Burst (C1)` vs `Cycle Stealing (C2)` trên toàn bộ tổ hợp `LEN`, `RAM_LATENCY`, `CPU_WORKLOAD` và xuất `results/benchmark/benchmark_results.csv` cho M1 (Thúy) vẽ biểu đồ.
   - Biên soạn **Chương 5**, **Kết luận & Phụ lục**; duyệt Pull Request của các thành viên, cập nhật `MILESTONE_BOARD.md`, tổng hợp Báo cáo cuối, Slide Beamer và dẫn dắt Kịch bản Demo 4 tình huống.

---

## 2. Hướng dẫn Thiết kế Kỹ thuật Từng Module Verilog

### 2.1. `rtl/DMAC.v` (Top-Level Clean Wiring)
- Khai báo đúng các cổng hệ thống tại Mục 5.1 của `docs/spec/04_MODULE_INTERFACES.md`.
- Xử lý bus hai chiều `dbin` chỉ ở biên ngoài cùng của `DMAC.v`:
  ```verilog
  wire [DATA_WIDTH-1:0] dbin_in = dbin;
  wire [DATA_WIDTH-1:0] dbin_out;
  wire                  dbin_oe;
  assign dbin = dbin_oe ? dbin_out : {DATA_WIDTH{1'bz}};
  ```
- Tổng hợp tín hiệu kết thúc/lỗi trả về `Ctrl_reg_file`:
  ```verilog
  wire hw_err_pulse       = bus_timeout_pulse | mem_timeout_pulse;
  wire [2:0] hw_err_code  = bus_timeout_pulse ? 3'd3 :
                            (mem_timeout_pulse ? 3'd4 : 3'd0);
  wire core_abort_to_bus  = mem_timeout_pulse;
  wire bus_abort_to_core  = bus_timeout_pulse;
  ```
- Chạy `iverilog -g2012 -Wall` và đảm bảo **0 cảnh báo cổng treo hoặc lệch độ rộng dây nối** trên toàn cây phân cấp `DMAC`.

### 2.2. `tb/checkers/dmac_scoreboard.v` (Kiểm chứng Độc lập 256 Byte)
- Tuyệt đối không chép lại công thức FSM của `Controller.v` vào Scoreboard. Thay vào đó:
  1. Trước khi testbench ghi `COMMAND.START = 1`, gọi task `sb_capture_pre_state(src, dst, len, expected_outcome)` để lưu bản sao `shadow_ram[0:255]` từ mảng nhớ hiện tại của `sync_ram_wait` và xóa `dma_read_commits = 0`, `dma_write_commits = 0`.
  2. Tại mỗi `posedge clk` trong suốt phiên chạy, theo dõi giao diện của DMAC: nếu `hlda && bus_oe && !mem_wr_n && dma_ready`, tăng `dma_write_commits` và kiểm tra ngay xem `mem_addr` có nằm trong `[dst, dst + len - 1]` hay không (`INV-05`).
  3. Khi tác vụ kết thúc:
     - Với tác vụ hợp lệ (`LEN > 0`): Tính `expected_ram` bằng cách chép `shadow_ram[src + k]` sang `expected_ram[dst + k]` (`k = 0..len-1`), giữ nguyên mọi ô khác; so sánh toàn bộ **256 ô nhớ** `0..255` của RAM thực tế với `expected_ram` VÀ xác nhận `dma_read_commits == len && dma_write_commits == len`!
     - Với tác vụ bị từ chối từ đầu (`LEN = 0`, `RANGE`, `OVERLAP`, `BUS_TIMEOUT`): xác nhận `dma_write_commits == 0` và toàn bộ 256 byte khớp 100% với `shadow_ram`.
     - Với tác vụ bị hủy giữa chừng (`MEM_TIMEOUT` hoặc `rst_n` sau khi đã commit `K` word): xác nhận `K` byte đầu tiên `[dst .. dst + K - 1]` mang dữ liệu đúng, các ô `[dst + K .. 255]` cùng toàn bộ vùng ngoài đích không bị thay đổi.

### 2.3. `tb/checkers/dmac_monitors.v` (Giám sát 7 Bất biến & Watchdog)
- Cài đặt các khối kiểm tra liên tục tại `posedge clk` cho `INV-01..INV-07` theo đặc tả tại `docs/verification/01_TEST_MATRIX_T01_T20.md`:
  - Lưu `prev_stalled`, `prev_wr`, `prev_addr`, `prev_wdata`: nếu chu kỳ trước DMAC đang bị stall (`!dma_ready`) và chu kỳ này chưa có `rst_n == 0` hay timeout, mà tín hiệu yêu cầu bị đổi $\rightarrow$ gọi `$fatal(1, "[INV-03 FAIL] Request changed during wait-state!")`.
  - Bật cờ `cancel_guard` ngay sau cạnh `rst_n == 0` hoặc xung timeout cho tới lần `START` mới: nếu phát hiện bất kỳ commit ghi nào từ phía DMAC trong lúc `cancel_guard == 1` $\rightarrow$ gọi `$fatal(1, "[INV-07 FAIL] Late commit detected after abort/reset!")`.
- Mỗi kịch bản test trong `DMAC_tb.v` luôn đặt bộ hẹn giờ **Watchdog** (ví dụ `10_000` chu kỳ cho test đơn lẻ): nếu quá hạn chưa xong thì gọi `$fatal(1, "[WATCHDOG] Simulation hung!")`.

---

## 3. Lệnh Chạy & Quản lý Nhánh Tích hợp

```powershell
# Chạy toàn bộ regression T01..T20 + 20 random seeds
pwsh ./scripts/run_regression.ps1

# Xuất bảng số liệu thực nghiệm CSV cho Chương 6
pwsh ./scripts/run_benchmark.ps1
```

Quy trình duyệt PR của Nhóm trưởng trên GitHub:
1. Kiểm tra PR chỉ sửa đúng các file thuộc quyền sở hữu của thành viên gửi PR và có cập nhật `docs/ai/status/M<x>_*.status.md`.
2. Kéo nhánh về chạy thử unit test tương ứng (và `run_regression.ps1` từ mốc `M4` trở đi).
3. Sau khi merge vào `main`, cập nhật tiến độ chung trên `docs/ai/MILESTONE_BOARD.md`.

---

## 4. Kịch bản Demo 4 Bước Chuẩn bị cho Buổi Bảo vệ

Chuẩn bị sẵn một script `scripts/run_live_demo.ps1` chạy trực tiếp trước giảng viên trong 3 phút:
1. **Bước 1 (Truyền chuẩn & Bảo vệ vùng nhớ):** Chạy sao chép 5 byte (`0x10 -> 0x30`), in bảng đối chiếu RAM trước/sau và chứng minh Scoreboard xác nhận đúng `5` write commits, `0` tác động ngoài vùng đích.
2. **Bước 2 (Chịu độ trễ RAM — Wait-State):** Tăng độ trễ RAM lên `4` chu kỳ stall, mở dạng sóng GTKWave chỉ rõ địa chỉ/dữ liệu giữ phẳng lì trong suốt chu kỳ `mem_ready = 0` và chỉ tăng đếm đúng 1 lần tại cạnh accept.
3. **Bước 3 (Burst vs Cycle Stealing dưới tải CPU cao):** Chạy cùng khối `LEN = 32` byte khi CPU xin bus liên tục ở hai chế độ, in trực tiếp bảng so sánh tốc độ hoàn tất DMA và độ trễ chờ bus cực đại của CPU.
4. **Bước 4 (Bắt lỗi & Phục hồi không cần Reset cứng):** Cố tình gửi cấu hình tràn biên (`RANGE`) và cố tình ngắt `mem_ready` gây `MEM_TIMEOUT` $\rightarrow$ quan sát `ERROR = 1`, `IRQ = 1`, `ERROR_CODE = 4` $\rightarrow$ CPU xóa lỗi bằng `W1C` rồi chạy ngay tác vụ mới thành công `PASS`.

---

## 5. Câu hỏi Chuẩn bị Bảo vệ Trước Giảng viên

1. **Hỏi:** *Tại sao chỉ kiểm tra dữ liệu cuối cùng ở các ô nhớ đích là chưa đủ để kết luận bộ DMAC thiết kế đúng?*  
   **Gợi ý trả lời:** Vì nếu mạch điều khiển bị sai cực tính hoặc nhầm trạng thái, DMAC có thể ghi lặp hàng chục lần vào cùng một ô nhớ trong lúc stall hoặc ghi đè làm hỏng các vùng nhớ khác ngoài vùng đích mà dữ liệu cuối ở 5 ô đích vẫn tình cờ đúng. Do đó Scoreboard của nhóm kiểm tra đồng thời cả 256 byte toàn bộ RAM lẫn tổng số cạnh commit thực tế phải bằng đúng `LEN`.
2. **Hỏi:** *Làm sao nhóm đảm bảo kết quả kiểm chứng không bị "dương tính giả" (test lỗi nhưng script vẫn báo thành công)?*  
   **Gợi ý trả lời:** Mọi lỗi từ Scoreboard, 7 Protocol Monitors hoặc Watchdog đều gọi `$fatal(1, ...)` trả về mã thoát khác `0` cho hệ điều hành; script PowerShell kiểm tra `$LASTEXITCODE` sau từng test và tạo bảng tổng kết tự động từ exit code thực tế.
