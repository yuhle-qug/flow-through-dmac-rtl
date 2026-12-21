# Chương 5. Xây dựng Môi trường Kiểm chứng Tự động & Kết quả Mô phỏng *(Bản thảo M5)*

> **Phụ trách:** Lê Quang Huy (`M5`) — Nhóm 8  
> **Trạng thái tài liệu:** Đã hoàn thiện kiến trúc môi trường kiểm chứng và kết quả kiểm chứng hạ tầng `M5` (`dmac_scoreboard`, `dmac_monitors`, `DMAC.v`). Bảng kết quả toàn hệ thống `T01..T20` và 20 seed ngẫu nhiên sẽ được điền số liệu thật sau khi hoàn tất tích hợp với `M1..M4`.

---

## 5.1. Kiến trúc Môi trường Kiểm chứng Tự động (Self-Checking Testbench)

Để tránh hạn chế của phương pháp kiểm chứng thủ công (chỉ quan sát dạng sóng bằng mắt thường hoặc chỉ kiểm tra giá trị cuối cùng tại một vài ô nhớ đích), Nhóm 8 xây dựng môi trường kiểm chứng tự động tại `tb/DMAC_tb.v` kết hợp giữa các mô hình phần cứng ngoại vi (`sync_ram_wait`, `bus_arbiter`, `cpu_bus_master`) và hai khối giám sát độc lập chạy song song tại mọi cạnh xung nhịp (`dmac_scoreboard`, `dmac_monitors`):

```mermaid
flowchart LR
    TB["DMAC_tb Stimulus & Watchdog"] -->|"CSR Config & START"| DUT["DMAC Top-Level (rtl/DMAC.v)"]
    DUT <-->|"HRQ / HLDA & Mem Bus"| ARB["bus_arbiter"]
    CPU["cpu_bus_master"] <-->|"CPU Traffic"| ARB
    ARB <-->|"Wait-State Bus"| RAM["sync_ram_wait (256x8)"]
    DUT -.->|"Bus & Status Tap"| MON["dmac_monitors (INV-01..INV-07)"]
    DUT -.->|"Commit Edge Tap"| SB["dmac_scoreboard (256B Shadow RAM)"]
    MON -->|"Violation -> $fatal(1)"| EXIT["Exit Code != 0"]
    SB -->|"Mismatch -> $fatal(1)"| EXIT
```

### Nguyên tắc thiết kế môi trường kiểm chứng
1. **Độc lập hoàn toàn với DUT:** Khối `dmac_scoreboard` chỉ đọc ảnh chụp RAM trước tác vụ (`pre_ram[0:255]`) và các tham số đầu vào (`SRC`, `DST`, `LEN`), sau đó tự tính toán mảng kỳ vọng `exp_ram[0:255]` theo đúng định nghĩa sao chép khối dữ liệu mà không chia sẻ bất kỳ trạng thái FSM nào của `Controller.v`.
2. **Watchdog chống treo mô phỏng:** Mọi ca kiểm thử chờ hoàn tất tác vụ đều bị ràng buộc bởi bộ đếm chu kỳ tối đa (`max_cycles`); nếu quá hạn vẫn chưa bật `DONE` hoặc `ERROR`, testbench chủ động ngắt bằng `$fatal(1)`.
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
| **INV-01** | DMAC chỉ phát `mem_rd_n = 0` hoặc `mem_wr_n = 0` khi `hlda && bus_oe == 1`, và không đồng thời đọc + ghi. | Xung đột bus hoặc ghi rác khi chưa có quyền bus. |
| **INV-02** | Không bao giờ xảy ra `cpu_grant == 1 && dma_hlda == 1` trong cùng một chu kỳ. | Hai bus master cùng lái đường địa chỉ/dữ liệu xuống RAM. |
| **INV-03** | Trong các chu kỳ stall (`!mem_ready`), `mem_rd_n`, `mem_wr_n`, `mem_addr` và `mem_wdata` giữ nguyên bất biến. | Sai giao thức wait-state, RAM đọc/ghi sai địa chỉ. |
| **INV-04** | Mỗi giao dịch đọc hoàn tất (`read accept`) ghép đúng một giao dịch ghi (`write accept`) theo đúng chu trình Flow-Through. | Mất dữ liệu đệm hoặc ghi lặp một byte nhiều lần. |
| **INV-05** | Địa chỉ ghi commit nằm trong khoảng `[exp_dst, exp_dst + exp_len - 1]`. | Ghi đè ngoài vùng đích làm hỏng dữ liệu hệ thống. |
| **INV-06** | `STATUS.DONE` và `STATUS.ERROR` loại trừ lẫn nhau; khi `DONE` bật lên, số giao dịch ghi đã commit phải bằng đúng `LEN`. | Báo hoàn tất giả khi chưa truyền đủ dữ liệu. |
| **INV-07** | Sau khi kích hoạt `rst_n == 0` hoặc `abort_pulse` (Timeout), tuyệt đối không phát sinh yêu cầu hay ghi muộn (`late commit`) cho tới tác vụ mới. | Dữ liệu bị ghi âm thầm vào RAM sau khi DMAC đã báo lỗi. |

---

## 5.4. Kết quả Kiểm chứng Hạ tầng Kiểm tra (Self-Test đã thực thi)

Trước khi ghép nối các phân hệ của thành viên `M1..M4`, hạ tầng `DMAC.v`, `dmac_scoreboard.v` và `dmac_monitors.v` đã được kiểm chứng độc lập bằng `tb/tests/tb_m5_checkers_self_test.v` trên trình mô phỏng Icarus Verilog (`iverilog -g2012 -Wall`):

- **Biên dịch RTL & Checkers:** `0` lỗi, `0` cảnh báo cổng treo hoặc lệch độ rộng dây.
- **Phần A (Kiểm thử dương — Clean 5-word Wait-State Transfer):** Mô phỏng luồng truyền 5 byte với độ trễ đọc `2` chu kỳ và độ trễ ghi `3` chu kỳ (kèm nhả bus xen kẽ từng word); Scoreboard 256-byte và Monitor xác nhận `0` lỗi (`PASS`).
- **Phần B (Kiểm thử âm — Fault Injection):** Chủ động tiêm lỗi vi phạm từng bất biến `INV-01..INV-07` vào khối giám sát; kết quả bắt chính xác **8/8 lỗi tiêm vào** phủ đủ cả 7 bất biến (`M5 INFRASTRUCTURE SELF-TEST PASS`, mã thoát `0`).

---

## 5.5. Bảng Tổng hợp Kết quả Kiểm thử Hệ thống `T01..T20` & Random Regression *(Chờ Tích hợp `M1..M4`)*

> **Ghi chú trung thực:** Các hàng dưới đây đang ở trạng thái chờ chạy thực tế sau khi gộp PR của `M1..M4`. Số liệu và kết quả `PASS/FAIL` sẽ được điền trực tiếp từ `results/regression/regression_summary.csv`.

| Nhóm Kịch bản | Mã Test | Phạm vi kiểm tra | Kết quả (`main`) | Ghi chú / Commit xác nhận |
|---|---|---|---|---|
| Khởi tạo & CSR | `T01, T02, T16, T18, T20` | Reset, `LEN=0`, khóa `BUSY`, `W1C`/`IRQ`, Reserved CSR | `PENDING (M2 + M5)` | Chờ merge PR từ `M2` |
| Kiểm tra biên lỗi | `T06, T07` | Tràn vùng nhớ 9-bit (`RANGE`), chồng lấn (`OVERLAP`) | `PENDING (M2 + M5)` | Chờ merge PR từ `M2` |
| Truyền dữ liệu chuẩn | `T03, T04, T05, T08, T17` | `LEN = 1, 5, 128`, mẫu bit `00/FF/AA/55`, chạy nối tiếp | `PENDING (M1 + M4 + M5)` | Chờ merge PR từ `M1, M4` |
| Wait-State & Seed | `T09, T10, T11` | Stall `1, 2, 7` chu kỳ; hồi quy 20 seed ngẫu nhiên | `PENDING (M1 + M4 + M5)` | Chờ chạy `run_regression.ps1` |
| Phân xử Bus & Timeout | `T12, T13, T14, T15, T19` | Trễ grant, `BUS_TIMEOUT`, `MEM_TIMEOUT`, `rst_n` giữa phiên, Burst vs Cycle Stealing | `PENDING (M3 + M4 + M5)` | Chờ merge PR từ `M3, M4` |
