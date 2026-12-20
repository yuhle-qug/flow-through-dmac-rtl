# Chương 1. Đặt vấn đề và Tổng quan Hệ thống *(Bản thảo M1)*

> **Phụ trách:** Minh Thúy (`M1`) — Nhóm 8
> **Trạng thái tài liệu:** Bản thảo. Các công thức ở mục 1.2 là mô hình ước lượng, không phải số liệu đo; kết quả thực nghiệm trình bày ở Chương 6.

---

## 1.1. Giao tiếp giữa CPU, bộ nhớ và thiết bị vào/ra

Trong một hệ thống máy tính, CPU, bộ nhớ chính và các thiết bị vào/ra trao đổi dữ liệu qua bus hệ thống dùng chung. Có ba phương pháp cơ bản để tổ chức việc trao đổi này [1], [2]:

| Phương pháp | Ai chuyển dữ liệu | Cách CPU biết đã xong | Hạn chế chính |
|---|---|---|---|
| Vào/ra bằng chương trình (Programmed I/O, PIO) | CPU | CPU tự kiểm tra trạng thái | CPU bận trong suốt quá trình truyền |
| Vào/ra điều khiển bằng ngắt | CPU | Thiết bị phát ngắt | CPU không phải chờ thiết bị, nhưng vẫn tự chuyển từng phần tử |
| Truy cập bộ nhớ trực tiếp (DMA) | Bộ điều khiển DMA | DMAC phát ngắt hoặc đặt cờ trạng thái | Cần thêm phần cứng và phải chia sẻ bus với CPU |

Điểm khác biệt của DMA là CPU không còn nằm trên đường đi của dữ liệu. Đề tài này xét trường hợp sao chép một khối dữ liệu giữa hai vùng của bộ nhớ (Memory-to-Memory). Phương pháp đối chứng, gọi là PIO trong báo cáo, là CPU tự sao chép bằng phần mềm.

## 1.2. Hạn chế của PIO khi sao chép khối dữ liệu

Để sao chép `LEN` byte, CPU lặp lại các bước sau cho từng byte:

1. Đọc một byte từ địa chỉ nguồn vào thanh ghi của CPU.
2. Ghi byte đó ra địa chỉ đích.
3. Tăng hai địa chỉ, giảm bộ đếm, kiểm tra điều kiện và quay lại đầu vòng lặp.

Gọi `w` là số chu kỳ chờ của bộ nhớ trong mỗi giao dịch. Một giao dịch đọc hoặc ghi khi đó mất `1 + w` chu kỳ. Gọi `c` là số chu kỳ CPU dùng cho các lệnh của vòng lặp ở mỗi byte. Thời gian sao chép bằng PIO xấp xỉ:

$$T_{PIO} \approx LEN \times [\,2(1 + w) + c\,]$$

CPU bận trong toàn bộ khoảng thời gian này. Bộ nhớ càng chậm hoặc khối càng lớn thì CPU càng mất nhiều thời gian cho một công việc không cần tính toán.

Với DMA, CPU chỉ ghi cấu hình một lần, tốn `T_cfg` chu kỳ. Phần cứng thực hiện việc tăng địa chỉ và đếm, nên không còn thành phần `c`:

$$T_{DMA} \approx T_{cfg} + T_{bus} + LEN \times 2(1 + w)$$

Trong đó `T_bus` là chi phí xin và trả quyền bus. Ở chế độ Burst, chi phí này gần như cố định cho cả khối. Ở chế độ Cycle Stealing, nó xuất hiện ở từng byte và tăng theo `LEN`.

Từ hai công thức trên có ba nhận xét:

- **DMA không làm giảm số giao dịch trên bus.** Cả hai phương pháp đều cần một lần đọc và một lần ghi cho mỗi byte. Lợi ích đến từ việc bỏ chi phí lệnh `c` và giải phóng CPU.
- **DMA không phải lúc nào cũng có lợi.** Ở chế độ Burst, DMA chỉ nhanh hơn khi `LEN × c > T_cfg + T_bus`. Với khối rất nhỏ, chi phí cấu hình có thể lớn hơn phần tiết kiệm được.
- **CPU được giải phóng nhưng có thể bị chặn bus.** Trong lúc DMAC giữ bus, CPU không truy cập được bộ nhớ chính. Mức ảnh hưởng phụ thuộc vào chế độ truyền.

Hai nhận xét sau là cơ sở cho các câu hỏi nghiên cứu ở mục 1.6.

## 1.3. Vai trò của DMAC

Bộ điều khiển truy cập bộ nhớ trực tiếp (DMAC) là khối phần cứng thay CPU thực hiện việc truyền dữ liệu. DMAC có hai vai trò trên bus:

- **Slave**, khi CPU đọc hoặc ghi các thanh ghi cấu hình và trạng thái (CSR) của nó.
- **Master**, khi nó tự phát địa chỉ và lệnh đọc/ghi tới bộ nhớ.

Một phiên truyền gồm bốn giai đoạn, được phân tích chi tiết ở Chương 2:

1. CPU ghi địa chỉ nguồn, địa chỉ đích, độ dài, chế độ truyền rồi phát lệnh `START`.
2. DMAC xin quyền sử dụng bus qua `hreq` và chờ trọng tài cấp quyền qua `hlda`.
3. DMAC đọc từng byte từ nguồn vào thanh ghi đệm `RegT`, rồi ghi từ `RegT` ra đích.
4. DMAC trả bus, đặt cờ `DONE` hoặc `ERROR`, và phát ngắt `irq` nếu được cho phép.

## 1.4. Kết nối trên ba đường bus hệ thống

Bus hệ thống gồm ba nhóm đường tín hiệu. Bảng dưới đây liên hệ từng nhóm với tín hiệu phía master của DMAC trong thiết kế:

| Nhóm bus | Chức năng | Tín hiệu trong thiết kế |
|---|---|---|
| **Address Bus** | Chọn ô nhớ cần truy cập | `mem_addr[7:0]` |
| **Data Bus** | Mang dữ liệu đọc hoặc ghi | `mem_rdata[7:0]`, `mem_wdata[7:0]` |
| **Control Bus** | Xác định loại giao dịch, thời điểm hoàn tất và quyền dùng bus | `mem_rd_n`, `mem_wr_n`, `mem_ready`, `hreq`, `hlda` |

Trong mô hình, dữ liệu đọc và dữ liệu ghi dùng hai đường một chiều riêng. Các tín hiệu có hậu tố `_n` tích cực ở mức thấp.

```mermaid
flowchart LR
    CPU["CPU"] -->|"ghi/đọc CSR"| DMAC["DMAC"]
    DMAC -->|"irq"| CPU
    CPU <-->|"địa chỉ, dữ liệu, điều khiển"| ARB["Trọng tài và bộ ghép kênh bus"]
    DMAC <-->|"hreq / hlda"| ARB
    DMAC <-->|"địa chỉ, dữ liệu, điều khiển"| ARB
    ARB <-->|"bus dùng chung"| RAM["RAM 256 x 8 bit"]
```

*Hình 1.1. Vị trí của DMAC trong hệ thống.*

Vì CPU và DMAC dùng chung đường tới RAM, tại mỗi thời điểm chỉ một bên được phép điều khiển bus. Trọng tài bus quyết định bên nào có quyền. Ở phía DMAC, khối `dmac_mem_adapter` chỉ phát `mem_rd_n` hoặc `mem_wr_n` khi `bus_granted = 1`, nên DMAC không phát lệnh đọc/ghi khi chưa được cấp bus.

RAM có thể cần thêm thời gian để phản hồi. Khi `mem_ready = 0`, DMAC giữ nguyên địa chỉ, dữ liệu và loại giao dịch. Giao dịch chỉ hoàn tất tại cạnh lên của `clk` khi `mem_ready = 1`.

## 1.5. Mục tiêu và phạm vi thiết kế

### Mục tiêu

Nhóm thiết kế bằng Verilog và kiểm chứng bằng mô phỏng một DMAC đáp ứng năm yêu cầu:

| Mã | Yêu cầu |
|---|---|
| **RQ01** | Sao chép đúng `LEN` byte và không làm thay đổi vùng nhớ ngoài đích |
| **RQ02** | Hoạt động đúng với bộ nhớ có độ trễ, không mất và không ghi lặp dữ liệu |
| **RQ03** | Kiểm tra tham số, xử lý timeout và reset an toàn, báo kết quả qua cờ trạng thái và ngắt |
| **RQ04** | Chia sẻ bus theo hai chế độ Burst và Cycle Stealing |
| **RQ05** | Tái lập được kết quả kiểm chứng và số liệu hiệu năng bằng script tự động |

### Phạm vi

| Thuộc tính | Giá trị |
|---|---|
| Kênh truyền | 1 kênh, Memory-to-Memory |
| Kiến trúc | Flow-Through, đệm qua thanh ghi `RegT` |
| Độ rộng dữ liệu | 8 bit (1 word = 1 byte) |
| Không gian địa chỉ | 8 bit, 256 byte |
| Độ dài khối hợp lệ lớn nhất | 128 byte, do hai vùng nguồn và đích không được chồng lấn |
| Chế độ truyền | Burst và Cycle Stealing |
| Xung nhịp mô phỏng | Một miền clock, 50 MHz |
| Ngưỡng timeout mặc định | 64 chu kỳ |

Các chủ đề Scatter-Gather, nhiều kênh ưu tiên, AXI4 và nhất quán cache (cache coherency) nằm ngoài phạm vi hiện thực. Mô hình CPU trong đề tài chỉ tạo các giao dịch trên bus, không mô phỏng cache hay pipeline. Vì vậy kết quả đo phản ánh chi phí trên bus, không phải mức tăng tốc của một chương trình thực.

## 1.6. Câu hỏi nghiên cứu

Phần thực nghiệm ở Chương 6 trả lời ba câu hỏi:

1. **Kích thước khối:** từ giá trị `LEN` nào thì DMA có số chu kỳ trên mỗi byte thấp hơn PIO?
2. **Chế độ truyền:** Burst và Cycle Stealing đánh đổi thế nào giữa thông lượng của DMA và thời gian CPU phải chờ bus?
3. **Độ trễ bộ nhớ:** số chu kỳ chờ của RAM ảnh hưởng ra sao đến thông lượng của từng chế độ?

## 1.7. Cấu trúc báo cáo

- **Chương 2** trình bày nguyên lý hoạt động, các chế độ truyền và thiết kế thanh ghi CSR.
- **Chương 3** so sánh các kiến trúc DMAC và mô tả giao thức phân xử bus.
- **Chương 4** mô tả vi kiến trúc phần lõi.
- **Chương 5** trình bày môi trường kiểm chứng và kết quả mô phỏng.
- **Chương 6** đánh giá hiệu năng và thảo luận.

---

## Tài liệu tham khảo của chương

[1] D. A. Patterson và J. L. Hennessy, *Computer Organization and Design: The Hardware/Software Interface*, Morgan Kaufmann.

[2] W. Stallings, *Computer Organization and Architecture: Designing for Performance*, Pearson.

> **Việc còn lại trước khi nộp:** bổ sung lần xuất bản, năm và số trang theo đúng cuốn sách nhóm sử dụng; đối chiếu lại mục 1.1 với sách.
