# Chương 6. Thực nghiệm Đánh giá Hiệu năng & Thảo luận *(Bản thảo M1)*

> **Phụ trách:** Minh Thúy (`M1`) — Nhóm 8
> **Trạng thái tài liệu:** Bản thảo. Toàn bộ số liệu lấy từ `results/benchmark/benchmark_results.csv` (75 điểm đo, tất cả `pass = 1`), do `scripts/run_benchmark.ps1` sinh ra trên commit `87393bc` bằng Icarus Verilog. Biểu đồ do `scripts/plot_benchmark.py` sinh ra. Đây là số liệu **mô phỏng ở mức chu kỳ**, không phải đo trên phần cứng thật.

---

## 6.1. Mục tiêu thực nghiệm

Chương này trả lời ba câu hỏi nghiên cứu đặt ra ở mục 1.6:

1. **Kích thước khối:** từ giá trị `LEN` nào thì DMA tốn ít chu kỳ hơn PIO?
2. **Chế độ truyền:** Burst và Cycle Stealing đánh đổi thế nào giữa thông lượng của DMA và thời gian CPU phải chờ bus?
3. **Độ trễ bộ nhớ:** số chu kỳ chờ của RAM ảnh hưởng ra sao đến thông lượng của từng chế độ?

---

## 6.2. Thiết lập thí nghiệm

### 6.2.1. Ba cấu hình đối chứng

Cả ba cấu hình chạy trên cùng testbench `tb/DMAC_tb.v`, cùng mô hình bộ nhớ `sync_ram_wait` và cùng bộ phân xử bus `bus_arbiter`:

| Mã | Cấu hình | Cách hoạt động |
|---|---|---|
| `C0` | **PIO** (CPU tự sao chép) | DMAC không hoạt động. Mô hình CPU đọc một byte, ghi một byte, rồi tốn thêm 3 chu kỳ cho lệnh vòng lặp (cập nhật con trỏ, rẽ nhánh). |
| `C1` | **DMAC Burst** (`MODE = 0`) | CPU ghi CSR rồi phát `START`. DMAC xin bus một lần và giữ bus đến khi truyền xong cả khối. |
| `C2` | **DMAC Cycle Stealing** (`MODE = 1`) | CPU ghi CSR rồi phát `START`. DMAC truyền một byte (1 đọc + 1 ghi) rồi trả bus, sau đó xin lại cho byte tiếp theo. |

### 6.2.2. Tham số thay đổi

- **Kích thước khối `LEN`:** `1, 4, 16, 64, 128` byte. Nguồn `SRC = 0x00`, đích `DST = 0x80`, nên không có ca nào tràn địa chỉ hay chồng vùng.
- **Số chu kỳ chờ của RAM `w`:** `0, 1, 3`. Một giao dịch đọc hoặc ghi khi đó mất `1 + w` chu kỳ.
- **Tải bus của CPU** (chỉ áp dụng cho `C1`, `C2`):
  - `SPARSE` (thưa): CPU phát một yêu cầu đọc vùng `0x60..0x7F` cách nhau 8 chu kỳ.
  - `CONTINUOUS` (liên tục): CPU phát yêu cầu liên tục, không nghỉ.

Tổng cộng: `C0` có 5 × 3 = 15 điểm đo; `C1` và `C2` mỗi chế độ có 5 × 3 × 2 = 30 điểm đo.

### 6.2.3. Chỉ số đo

| Chỉ số | Cột CSV | Định nghĩa |
|---|---|---|
| Chu kỳ cấu hình | `cfg_cycles` | Số chu kỳ CPU ghi CSR trước khi phát `START`. |
| Chu kỳ truyền | `dma_task_cycles` | Từ cạnh nhận `START` đến cạnh `STATUS.DONE = 1`. Với `C0` là toàn bộ thời gian vòng lặp sao chép. |
| Chu kỳ trên mỗi byte | `cycles_per_word` | `dma_task_cycles / LEN` |
| Thông lượng | `throughput_bits_per_cyc` | `LEN × 8 / dma_task_cycles` (bit/chu kỳ) |
| Tổng chu kỳ CPU bị chặn | `cpu_bus_stall_cycles` | Số chu kỳ CPU có yêu cầu nhưng chưa được cấp bus. |
| Độ trễ CPU trung bình / lớn nhất | `cpu_req_latency_avg`, `cpu_req_latency_max` | Từ lúc CPU phát yêu cầu đến lúc giao dịch của CPU hoàn tất. |
| Số lần đổi chủ bus | `bus_handover_count` | Số lần quyền bus chuyển giữa CPU và DMAC. |

Ngoài ra, chương này dùng thêm hai đại lượng tính từ CSV:

- **Tổng chu kỳ tính cả cấu hình:** `T_total = cfg_cycles + dma_task_cycles`. Cột `cycles_per_word` trong CSV **không** tính chi phí cấu hình, nên để so sánh công bằng với PIO cần dùng `T_total`.
- **Băng thông quy đổi** ở tần số mô phỏng `f_clk = 50 MHz`: `BW = LEN / dma_task_cycles × 50` (MB/s).

---

## 6.3. Kết quả 1 — Ảnh hưởng của kích thước khối

![Chu kỳ trên mỗi byte theo LEN](../../results/benchmark/fig_cycles_per_word_vs_len.png)

*Hình 6.1. Chu kỳ trên mỗi byte theo `LEN` (`w = 0`; PIO không có tải CPU, DMA với tải `SPARSE`). Không tính chu kỳ cấu hình.*

**Bảng 6.1.** Tổng chu kỳ tính cả cấu hình `T_total` (`w = 0`, tải `SPARSE`)

| `LEN` | PIO | Burst | Cycle Stealing | Nhanh nhất |
|---:|---:|---:|---:|---|
| 1 | **6** | 13 | 13 | PIO |
| 4 | 24 | **19** | 37 | Burst |
| 16 | 96 | **43** | 133 | Burst |
| 64 | 384 | **139** | 517 | Burst |
| 128 | 768 | **267** | 1029 | Burst |

### Nhận xét

**PIO** tốn đúng `2w + 6` chu kỳ cho mỗi byte, không phụ thuộc `LEN`: 6, 8 và 12 chu kỳ/byte tương ứng với `w = 0, 1, 3`.

**Burst** khớp chính xác với công thức sau ở cả 15 điểm đo tải `SPARSE`:

$$T_{Burst} = 2(1 + w) \times LEN + 6$$

Mỗi byte cần đúng một đọc và một ghi (`2(1 + w)` chu kỳ). Hằng số 6 là chi phí xin bus, khởi động và kết thúc tác vụ, chỉ xuất hiện một lần cho cả khối. Vì vậy khi `LEN` tăng, chu kỳ trên mỗi byte giảm dần về `2(1 + w)`: ở `w = 0` giảm từ 8 xuống 2,05.

**Điểm hòa vốn giữa Burst và PIO.** Cộng thêm 5 chu kỳ cấu hình, Burst nhanh hơn PIO khi:

$$5 + 2(1 + w) \cdot LEN + 6 < (2w + 6) \cdot LEN \iff LEN > 2{,}75$$

Thành phần `w` triệt tiêu ở hai vế vì cả hai phương pháp đều cần một đọc và một ghi cho mỗi byte. Điểm hòa vốn vì vậy **không phụ thuộc độ trễ RAM**: PIO tiết kiệm được 11 chu kỳ cố định, còn Burst tiết kiệm 4 chu kỳ cho mỗi byte (phần lệnh vòng lặp của CPU). Số liệu đo xác nhận điều này ở cả ba mức `w`: PIO thắng ở `LEN = 1`, Burst thắng từ `LEN = 4` trở lên. Giá trị `LEN = 3` là suy ra từ công thức; thí nghiệm không đo tại `LEN = 2` hoặc `3`.

**Cycle Stealing** tốn khoảng `2(1 + w) + 6` đến `2(1 + w) + 7` chu kỳ cho mỗi byte (8; ~11; ~15 với `w = 0, 1, 3`), không giảm khi `LEN` tăng. Lý do là mỗi byte đều phải trả bus rồi xin lại, nên chi phí xin bus không được chia đều như Burst. Về thời gian thuần, Cycle Stealing **luôn chậm hơn PIO** trong thí nghiệm này. Ưu điểm của nó nằm ở chỗ khác (mục 6.4).

**Trả lời câu hỏi 1:** Với Burst, DMA tốn ít chu kỳ hơn PIO từ `LEN ≥ 3` (đo được từ `LEN = 4`), ở mọi mức độ trễ RAM. Ở `LEN = 128`, Burst cần 267 chu kỳ so với 768 của PIO, tức **nhanh hơn khoảng 2,9 lần**. Với khối 1 byte, chi phí cấu hình 5 chu kỳ và chi phí khởi động 6 chu kỳ làm DMA chậm hơn PIO hơn 2 lần.

---

## 6.4. Kết quả 2 — Đánh đổi giữa Burst và Cycle Stealing

![Độ trễ CPU lớn nhất theo chế độ](../../results/benchmark/fig_cpu_max_latency_vs_mode.png)

*Hình 6.2. Độ trễ lớn nhất của một yêu cầu CPU (`w = 0`, tải `CONTINUOUS`).*

**Bảng 6.2.** Mức tranh chấp bus khi CPU truy cập liên tục (`LEN = 128`, tải `CONTINUOUS`)

| `w` | Chế độ | Chu kỳ truyền | CPU bị chặn (tổng) | Độ trễ CPU TB | Độ trễ CPU lớn nhất | Số lần đổi chủ bus |
|---:|---|---:|---:|---:|---:|---:|
| 0 | Burst | 262 | 260 | 33,5 | **260** | 2 |
| 0 | Cycle Stealing | 1024 | 641 | 2,6 | **6** | 256 |
| 1 | Burst | 518 | 516 | 131,0 | **517** | 2 |
| 1 | Cycle Stealing | 1407 | 897 | 5,5 | **9** | 256 |
| 3 | Burst | 1032 | 1028 | 4,5 | *5 (xem lưu ý)* | 2 |
| 3 | Cycle Stealing | 1921 | 1409 | 14,8 | **15** | 256 |

### Nhận xét

**Burst giữ bus trọn khối.** Độ trễ lớn nhất của CPU gần bằng toàn bộ thời gian truyền (260/262 chu kỳ ở `w = 0`, 517/518 ở `w = 1`) và tăng tuyến tính theo `LEN` (Hình 6.2: 6 → 12 → 36 → 132 → 260 chu kỳ). Bus chỉ đổi chủ 2 lần: DMAC nhận bus và trả bus.

**Cycle Stealing giới hạn độ trễ CPU.** Độ trễ lớn nhất chỉ 6, 9 và 15 chu kỳ ở `w = 0, 1, 3`, và **không phụ thuộc `LEN`**: CPU không bao giờ phải chờ quá một chu trình đọc–ghi của DMAC cộng chi phí đổi chủ bus. Đổi lại, bus đổi chủ 256 lần cho 128 byte (2 lần mỗi byte).

**Cycle Stealing không làm giảm tổng thời gian CPU bị chặn.** Ở `w = 0`, tổng chu kỳ CPU bị chặn của Cycle Stealing là 641, **lớn hơn** của Burst (260). Cycle Stealing chỉ chia thời gian chặn thành nhiều đoạn ngắn thay vì một đoạn dài. Điều này quan trọng khi CPU cần đáp ứng nhanh (ví dụ phục vụ ngắt), nhưng không giúp CPU hoàn thành tổng khối lượng truy cập bộ nhớ sớm hơn.

> **Lưu ý về điểm đo Burst ở `w = 3`:** CSV ghi độ trễ CPU lớn nhất chỉ 5 chu kỳ, trong khi tổng chu kỳ CPU bị chặn là 1028. Hai số này mâu thuẫn: nếu CPU bị chặn liên tục suốt tác vụ thì phải có một yêu cầu chờ khoảng 1000 chu kỳ. Khả năng cao là yêu cầu bị chặn chỉ hoàn tất sau khi cửa sổ đo đã đóng nên không được ghi nhận. Chương này **không dùng** hai cột độ trễ của các điểm Burst `w = 3`; cần `@M5` kiểm tra lại cách đo trong `tb/DMAC_tb.v` trước bản nộp cuối.

**Trả lời câu hỏi 2:** Burst cho thông lượng cao nhất (gấp khoảng 3,9 lần Cycle Stealing ở `w = 0`, `LEN = 128`) nhưng bắt CPU chờ đến hết khối. Cycle Stealing chậm hơn nhưng giới hạn thời gian CPU chờ ở mức vài chu kỳ, bất kể khối lớn đến đâu.

---

## 6.5. Kết quả 3 — Ảnh hưởng của độ trễ RAM

![Thông lượng theo độ trễ RAM](../../results/benchmark/fig_throughput_vs_ram_wait.png)

*Hình 6.3. Thông lượng theo số chu kỳ chờ của RAM (`LEN = 128`, tải `SPARSE`).*

**Bảng 6.3.** Thông lượng và băng thông quy đổi ở 50 MHz (`LEN = 128`; PIO không tải, DMA tải `SPARSE`)

| `w` | PIO (bit/ck) | Burst (bit/ck) | Cycle Stealing (bit/ck) | PIO (MB/s) | Burst (MB/s) | Cycle Stealing (MB/s) |
|---:|---:|---:|---:|---:|---:|---:|
| 0 | 1,33 | **3,91** | 1,00 | 8,33 | **24,43** | 6,25 |
| 1 | 1,00 | **1,98** | 0,73 | 6,25 | **12,36** | 4,56 |
| 3 | 0,67 | **0,99** | 0,53 | 4,17 | **6,21** | 3,34 |

### Nhận xét

- **Burst nhạy nhất với độ trễ RAM.** Thông lượng giảm khoảng 3,9 lần khi `w` tăng từ 0 lên 3, gần đúng tỉ lệ thời gian một giao dịch tăng từ 1 lên 4 chu kỳ. Lý do là gần như toàn bộ thời gian của Burst là thời gian truy cập RAM, nên RAM chậm bao nhiêu thì Burst chậm bấy nhiêu.
- **Cycle Stealing và PIO ít nhạy hơn** (giảm khoảng 1,9 và 2 lần), vì một phần lớn thời gian của chúng là chi phí cố định (đổi chủ bus, lệnh vòng lặp) không phụ thuộc RAM.
- **Khoảng cách giữa các chế độ thu hẹp khi RAM chậm.** Ở `w = 0`, Burst nhanh gấp 2,9 lần PIO; ở `w = 3` chỉ còn gấp 1,5 lần. Khi bộ nhớ là nút thắt cổ chai, việc bỏ lệnh vòng lặp của CPU đem lại ít lợi ích hơn.

**Trả lời câu hỏi 3:** Độ trễ RAM làm giảm thông lượng của mọi chế độ. Burst giảm mạnh nhất nhưng vẫn luôn nhanh nhất. Ưu thế của DMA so với PIO lớn nhất khi bộ nhớ nhanh.

---

## 6.6. Thảo luận

### 6.6.1. Đối chiếu với mô hình ước lượng ở Chương 1

Mục 1.2 đưa ra mô hình `T_DMA ≈ T_cfg + T_bus + LEN × 2(1 + w)`. Số liệu đo khớp với mô hình này:

- `T_cfg = 5` chu kỳ.
- Với Burst, `T_bus` là hằng số 6 chu kỳ cho cả khối, đúng như dự đoán.
- Với Cycle Stealing, `T_bus` xuất hiện ở từng byte (khoảng 6–7 chu kỳ/byte), đúng như dự đoán rằng chi phí này "tăng theo `LEN`".
- Với PIO, thành phần lệnh vòng lặp `c` tương đương 4 chu kỳ/byte (3 chu kỳ lệnh của mô hình CPU cộng chi phí bắt tay).

### 6.6.2. Khi nào nên dùng chế độ nào

| Tình huống | Lựa chọn phù hợp | Lý do |
|---|---|---|
| Khối rất nhỏ (1–2 byte) | PIO | Chi phí cấu hình và khởi động DMA lớn hơn phần tiết kiệm được. |
| Khối lớn, CPU không cần bus trong lúc truyền | Burst | Thông lượng cao nhất, chi phí xin bus chỉ trả một lần. |
| Khối lớn, CPU cần đáp ứng nhanh (ngắt, tác vụ thời gian thực) | Cycle Stealing | Giới hạn thời gian CPU chờ ở vài chu kỳ, không phụ thuộc kích thước khối. |

Lưu ý rằng ngay cả khi Cycle Stealing chậm hơn PIO về thời gian thuần, DMA vẫn có lợi ích mà bảng chu kỳ không thể hiện: trong PIO, CPU **bận 100%** suốt quá trình sao chép; còn với DMA, CPU chỉ tốn 5 chu kỳ cấu hình và có thể làm việc khác (tính toán trên cache, xử lý thanh ghi) trong lúc DMAC truyền.

### 6.6.3. Giới hạn của thí nghiệm

1. **Mô phỏng, không phải phần cứng thật.** Số liệu là số chu kỳ trong mô phỏng Icarus Verilog; băng thông MB/s chỉ là quy đổi ở tần số giả định 50 MHz, chưa qua tổng hợp FPGA nên chưa biết tần số thực đạt được.
2. **Mô hình CPU đơn giản.** `cpu_bus_master` chỉ phát yêu cầu đọc theo nhịp cố định, không có cache, đường ống lệnh hay chương trình thực. Vì vậy chương này chỉ báo cáo chu kỳ CPU bị chặn và độ trễ yêu cầu, không suy ra phần trăm tăng tốc cho một phần mềm cụ thể.
3. **Hai hằng số là giả định của testbench, không phải số đo:** chi phí lệnh vòng lặp PIO là 3 chu kỳ/byte (`PIO_LOOP_OVERHEAD` trong `tb/DMAC_tb.v`), và `cfg_cycles = 5` được testbench ghi cố định thay vì đếm. Nếu CPU thật tốn nhiều chu kỳ hơn cho vòng lặp, ưu thế của DMA sẽ lớn hơn; nếu ghi CSR tốn nhiều chu kỳ hơn, điểm hòa vốn sẽ dịch lên `LEN` lớn hơn.
4. **Chưa đo hết các hạng mục trong đặc tả thực nghiệm** (`docs/verification/02_BENCHMARK_SPEC.md`): chưa có kịch bản độ trễ RAM ngẫu nhiên, chưa có đường cơ sở `REF_CPU`, và chưa có cột `bandwidth_mbps` trong CSV (bảng 6.3 tự quy đổi).
5. **Phiên bản RTL.** CSV ghi commit `87393bc`; sau đó `main` đã có thêm các thay đổi gia cố (PR #9, #10). Cần chạy lại `run_benchmark.ps1` trên commit cuối cùng trước khi nộp để số liệu khớp với mã nguồn nộp kèm.
6. **Điểm đo bất thường** ở Burst `w = 3` (mục 6.4) cần kiểm tra lại.

---

## 6.7. Tái lập kết quả

```powershell
# 1. Chạy 75 điểm đo, sinh results/benchmark/benchmark_results.csv
powershell -ExecutionPolicy Bypass -File scripts/run_benchmark.ps1

# 2. Vẽ 3 biểu đồ vào results/benchmark/
python scripts/plot_benchmark.py
```

Script `run_benchmark.ps1` dừng với mã thoát khác `0` nếu bất kỳ điểm đo nào sai dữ liệu hoặc vi phạm giao thức; `plot_benchmark.py` từ chối vẽ nếu CSV có dòng `pass = 0`.

---

## 6.8. Kết luận chương

- **Burst** là chế độ nhanh nhất: nhanh hơn PIO khoảng 2,9 lần ở `LEN = 128`, `w = 0`, và vượt PIO từ `LEN ≥ 3` bất kể độ trễ RAM. Cái giá là CPU bị chặn suốt cả khối.
- **Cycle Stealing** chậm hơn cả PIO về thời gian thuần, nhưng giới hạn thời gian CPU chờ bus ở 6–15 chu kỳ, không phụ thuộc kích thước khối.
- **Độ trễ RAM** làm giảm thông lượng mọi chế độ và thu hẹp ưu thế của DMA so với PIO.
- Không có chế độ nào tốt nhất cho mọi trường hợp: chọn chế độ theo kích thước khối và yêu cầu về thời gian đáp ứng của CPU.

> **Việc còn lại trước khi nộp:** chạy lại benchmark trên commit cuối; `@M5` kiểm tra điểm đo Burst `w = 3`; đánh số hình/bảng theo mẫu báo cáo chung của nhóm.
