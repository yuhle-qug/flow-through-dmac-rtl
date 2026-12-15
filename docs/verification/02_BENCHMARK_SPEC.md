# Đặc tả Thực nghiệm & Đo kiểm Hiệu năng Hệ thống (Chương 6)

Tài liệu này định nghĩa phương pháp đo lường định lượng để đánh giá hiệu quả của thiết kế DMAC so với phương pháp sao chép bằng phần mềm của CPU, cũng như sự đánh đổi giữa **Burst Mode** và **Cycle Stealing Mode**.

---

## 1. Các Cấu hình Đối chứng Kiến trúc

Toàn bộ thí nghiệm chạy trên cùng một tần số clock mô phỏng (`50 MHz`, chu kỳ `20 ns`), cùng mô hình `sync_ram_wait` và cùng chính sách Trọng tài Bus (`bus_arbiter`):

1. **`C0 — PIO / CPU Software Copy Model` (Mốc tham chiếu phần mềm):**
   - DMAC không kích hoạt. Mô hình CPU tự thực hiện vòng lặp sao chép `LEN` byte (mỗi byte gồm các chu kỳ nạp/xử lý lệnh vòng lặp + đọc nguồn + ghi đích trên cùng hệ thống RAM).
2. **`C1 — DMAC Burst Mode` (`MODE = 0`):**
   - CPU cấu hình CSR một lần rồi phát `START`; DMAC xin bus một lần và truyền liên tục trọn khối `LEN` byte.
3. **`C2 — DMAC Cycle Stealing Mode` (`MODE = 1`):**
   - CPU cấu hình CSR một lần rồi phát `START`; DMAC truyền từng byte (1 Read + 1 Write) rồi nhả bus để CPU thực thi giao dịch xen kẽ.
4. **`REF_CPU — CPU-Only Background Baseline`:**
   - Chạy riêng tập yêu cầu truy cập bộ nhớ nền của CPU khi không có tác vụ DMA để đo thời gian hoàn tất tự nhiên, làm cơ sở tách chính xác chi phí tranh chấp bus (**CPU Bus-Stall**).

---

## 2. Không gian Tham số Thí nghiệm (Independent Variables)

- **Kích thước khối truyền (`LEN`):** `{1, 4, 16, 64, 128}` byte (chọn `SRC = 0x00`, `DST = 0x80` để không bao giờ tràn hoặc giao nhau ở mọi kích thước).
- **Độ trễ phản hồi RAM (`RAM_LATENCY`):** `{0, 1, 3}` chu kỳ wait-state (tương ứng tổng thời gian phục vụ 1 giao dịch RAM là `1, 2, 4` chu kỳ clock) + 1 kịch bản độ trễ ngẫu nhiên có cố định danh sách `seed`.
- **Mức độ tải truy cập Bus của CPU (`CPU_WORKLOAD`):**
  - `SPARSE` (Thưa): CPU phát 1 yêu cầu đọc vùng nhớ riêng (`0x60..0x7F` đối với `LEN <= 64`, hoặc kịch bản đo chuẩn đã tách vùng an toàn) cách nhau mỗi `8` chu kỳ.
  - `CONTINOUS` (Liên tục / Tranh chấp cao): CPU phát yêu cầu truy cập bus liên tục (`req_gap_cycles = 0`) trong suốt cửa sổ đo.

---

## 3. Công thức Tính 9 Chỉ số Định lượng

| STT | Tên chỉ số | Tên cột CSV | Công thức tính chính xác |
|---|---|---|---|
| 1 | **Thời gian cấu hình CSR** | `cfg_cycles` | Số chu kỳ CPU tiêu tốn để ghi các thanh ghi `MODE, SRC, DST, LEN, COMMAND` (thống kê riêng). |
| 2 | **Tổng chu kỳ hoàn tất DMA** | `dma_task_cycles` | Số chu kỳ tính từ cạnh nhận `COMMAND.START` đến cạnh phần cứng bật `STATUS.DONE = 1`. |
| 3 | **Chi phí chu kỳ trên mỗi byte** | `cycles_per_word` | `dma_task_cycles / LEN` (tính cho `LEN > 0`). |
| 4 | **Thông lượng dữ liệu hữu ích** | `throughput_bits_per_cyc` | `(LEN * 8) / dma_task_cycles` (đơn vị: `bit/cycle`). |
| 5 | **Băng thông truyền theo thời gian** | `bandwidth_mbps` | `(LEN / dma_task_cycles) * f_clk` (quy đổi sang `MB/s` tại `f_clk = 50 MHz`). |
| 6 | **Tổng chu kỳ CPU bị chặn Bus** | `cpu_bus_stall_cycles` | Số chu kỳ `cpu_req == 1 && cpu_grant == 0` do DMAC đang giữ quyền chủ bus (tách biệt khỏi chu kỳ chờ `ram_ready` của bản thân RAM). |
| 7 | **Độ trễ đáp ứng CPU trung bình** | `cpu_req_latency_avg` | Trung bình số chu kỳ từ lúc CPU nâng `cpu_req` đến lúc giao dịch CPU nhận `cpu_ready == 1`. |
| 8 | **Độ trễ đáp ứng CPU cực đại** | `cpu_req_latency_max` | Giá trị lớn nhất của độ trễ một yêu cầu CPU trong suốt phiên truyền DMA (*Worst-case CPU Blocking Time*). |
| 9 | **Số lần chuyển quyền chủ Bus** | `bus_handover_count` | Tổng số lần quyền sở hữu bus chuyển đổi qua lại `CPU <-> DMAC` trong cửa sổ đo. |

> **Giới hạn mô hình cần nêu rõ trong Chương 6:** Mô hình `cpu_bus_master` đo lường trực tiếp chi phí tranh chấp trên Bus hệ thống, không mô phỏng bộ nhớ đệm L1/L2 Cache hay đường ống lệnh (pipeline) của một vi xử lý thực. Do đó, báo cáo phân tích trực tiếp qua `cpu_bus_stall_cycles` và `cpu_req_latency_max` thay vì suy diễn thành phần trăm tăng tốc của một chương trình phần mềm bất kỳ.

---

## 4. Quy chuẩn File CSV và Biểu đồ Đầu ra

Script `scripts/run_benchmark.ps1` xuất kết quả thô ra `results/benchmark/benchmark_results.csv` với dòng tiêu đề chuẩn:

```csv
git_commit,config_id,mode,len,src,dst,ram_wait_cycles,cpu_workload,seed,cfg_cycles,dma_task_cycles,write_commits,cycles_per_word,throughput_bits_per_cyc,cpu_bus_stall_cycles,cpu_req_latency_avg,cpu_req_latency_max,bus_handover_count,pass
```

Từ file CSV này, script `scripts/plot_benchmark.py` (do `M1 Minh Thúy` phụ trách) tự động sinh 3 biểu đồ chuẩn đưa vào Chương 6 và Slide bảo vệ:
1. **`fig_cycles_per_word_vs_len.png`:** So sánh `cycles_per_word` theo `LEN` giữa `PIO`, `Burst Mode` và `Cycle Stealing Mode` (minh họa rõ điểm hòa vốn cấu hình ở khối nhỏ và ưu thế vượt trội của DMA ở khối lớn).
2. **`fig_cpu_max_latency_vs_mode.png`:** So sánh độ trễ chờ bus cực đại của CPU (`cpu_req_latency_max`) giữa `Burst Mode` và `Cycle Stealing Mode` khi tải CPU liên tục.
3. **`fig_throughput_vs_ram_wait.png`:** Ảnh hưởng của độ trễ bộ nhớ (`ram_wait_cycles = 0, 1, 3`) lên thông lượng hữu ích của hai chế độ.
