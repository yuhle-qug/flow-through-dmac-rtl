# Đề cương Báo cáo Chi tiết 6 Chương & Bảng Truy vết Yêu cầu

> **Tên đề tài:** Thiết kế và mô phỏng Bộ điều khiển Truy cập Bộ nhớ Trực tiếp (DMAC)  
> **Nhóm thực hiện:** Nhóm 8 — Môn Kiến trúc Máy tính

---

## 1. Cấu trúc Báo cáo Hoàn chỉnh (Phân công theo 5 Thành viên)

### Chương 1. Đặt vấn đề và Tổng quan Hệ thống *(2–3 trang — Phụ trách: M1 Minh Thúy)*
- Tổng quan giao tiếp Bộ nhớ - Vào/Ra trong kiến trúc máy tính; phân tích hạn chế của phương pháp **Programmed I/O (PIO)** khi sao chép khối dữ liệu.
- Vai trò của bộ điều khiển **DMAC** và cấu trúc kết nối trên 3 đường Bus hệ thống (**Address Bus**, **Data Bus**, **Control Bus**).
- Mục tiêu thiết kế, phạm vi kỹ thuật của hệ thống DMAC Nhóm 8 và các câu hỏi nghiên cứu cần giải đáp bằng thực nghiệm.

### Chương 2. Nguyên lý Hoạt động, Chế độ Truyền & Thiết kế Thanh ghi CSR *(4–5 trang — Phụ trách: M2 Thùy Dương)*
- Chu trình hoạt động 4 giai đoạn của một phiên truyền DMA (Khởi tạo cấu hình $\rightarrow$ Xin quyền Bus $\rightarrow$ Truyền dữ liệu $\rightarrow$ Kết thúc & phát Ngắt).
- Phân tích và lập bảng so sánh các chế độ truyền (**Burst Mode**, **Cycle Stealing Mode**, **Transparent Mode**) cùng các hướng truyền dữ liệu.
- Thiết kế chi tiết không gian thanh ghi **CSR (`0x0..0x9`)**, cơ chế xung lệnh `COMMAND.START`, cờ trạng thái sticky xóa bằng `W1C`, đường ngắt `IRQ` và mạch kiểm tra hợp lệ tham số 9-bit (`LEN=0`, `RANGE`, `OVERLAP`).

### Chương 3. Lựa chọn Kiến trúc DMAC & Giao thức Phân xử Quyền Bus *(4–5 trang — Phụ trách: M3 Đăng Hiếu)*
- Khảo sát và đối sánh các kiến trúc phần cứng DMAC: **Flow-Through**, **Fly-by**, **Descriptor-based (Scatter-Gather)** và **Smart DMA**; cơ sở lựa chọn kiến trúc **Flow-Through** cho hệ thống Bus bộ nhớ dùng chung một cổng.
- Thiết kế khối giao tiếp quyền Bus (`dma_bus_interface`): bắt tay 4 pha `HREQ`/`HLDA`, nguyên tắc tách bạch ngữ cảnh tác vụ (`task_active`) khỏi quyền nắm bus (`bus_granted`), và cơ chế bảo vệ `BUS_TIMEOUT`.
- Thiết kế chính sách Trọng tài Bus (`bus_arbiter`) đảm bảo không thu hồi quyền giữa giao dịch và chống đói CPU trong chế độ Cycle Stealing.

### Chương 4. Thiết kế Chi tiết Vi kiến trúc Phần Lõi DMAC *(6–8 trang — Phụ trách: M4 Đức Mạnh)*
- Kiến trúc phân cấp RTL toàn hệ thống (`DMAC.v` và sự phối hợp giữa 5 phân hệ).
- Thiết kế đường dữ liệu (`datapath.v`): cấu trúc `RegA`, `RegB`, thanh ghi đệm `RegT`, bộ đếm `9-bit` `Cnt_i`, mạch so sánh và cơ chế bảo toàn ngữ cảnh xuyên qua các chu kỳ stall/nhường bus.
- Thiết kế máy trạng thái hữu hạn (`Controller.v`) và khối giao tiếp bộ nhớ (`dmac_mem_adapter.v`): giao thức `req_valid`/`resp_ready` chịu Wait-State, quy tắc chốt dữ liệu đọc, quy tắc commit pha ghi và bộ đếm `MEM_TIMEOUT`.
- Giản đồ xung (Timing Diagrams) minh họa chu trình truyền có Wait-State và chu trình nhả/xin lại bus giữa 2 word.

### Chương 5. Xây dựng Môi trường Kiểm chứng Tự động & Kết quả Mô phỏng *(5–7 trang — Phụ trách: M5 Quang Huy)*
- Kiến trúc môi trường kiểm chứng tự động (Self-Checking Verification Environment): mô hình `sync_ram_wait`, `cpu_bus_master`, `bus_arbiter`, bộ đối chiếu độc lập **Scoreboard 256-byte** và khối giám sát **7 bất biến giao thức**.
- Kết quả thực thi ma trận 20 ca kiểm thử hướng đích (`T01..T20`) và 20 seed ngẫu nhiên.
- Phân tích chi tiết các dạng sóng tiêu biểu (truyền chuẩn, wait-state kéo dài, bắt lỗi biên `RANGE`/`OVERLAP`, xử lý `TIMEOUT` không gây ghi muộn và xử lý ngắt `W1C`).

### Chương 6. Thực nghiệm Đánh giá Hiệu năng & Thảo luận *(4–6 trang — Phụ trách: M1 Minh Thúy & M5 Quang Huy)*
- Thiết lập thí nghiệm đối chứng giữa **PIO Model (`C0`)**, **DMAC Burst Mode (`C1`)** và **DMAC Cycle Stealing Mode (`C2`)**; định nghĩa 9 chỉ số đo lường.
- Phân tích bảng số liệu và 3 biểu đồ thực nghiệm theo kích thước khối `LEN`, độ trễ RAM và mức tranh chấp bus của CPU.
- Thảo luận ngưỡng kích thước khối hiệu quả (overhead cấu hình ở khối nhỏ) và quy luật đánh đổi giữa thông lượng truyền DMA với thời gian chờ bus cực đại của CPU.

### Kết luận, Tài liệu Tham khảo & Phụ lục *(2–3 trang — Phụ trách: M5 Quang Huy & M1 Minh Thúy)*
- Tổng kết mức độ hoàn thành các yêu cầu thiết kế `RQ01..RQ05`, giới hạn hiện tại của mô hình và hướng phát triển tiếp theo (FPGA synthesis, đa kênh ưu tiên, Scatter-Gather).
- Phụ lục: Bảng tổng hợp CSR, hướng dẫn biên dịch/tái lập kết quả bằng 1 lệnh, bảng phân công đóng góp thực tế của 5 thành viên Nhóm 8.

---

## 2. Bảng Truy vết Yêu cầu Thiết kế (`RQ01..RQ05`)

Mọi nhận định trong báo cáo phải nối trực tiếp được từ Yêu cầu $\rightarrow$ Khối RTL $\rightarrow$ Bài Test $\rightarrow$ Minh chứng trong báo cáo:

| Mã Yêu cầu | Nội dung Yêu cầu Kỹ thuật | Module RTL chịu trách nhiệm | Kịch bản Test xác nhận | Vị trí trình bày trong Báo cáo |
|---|---|---|---|---|
| **RQ01** | Sao chép chính xác `LEN` byte, bảo toàn tuyệt đối vùng nhớ ngoài đích | `datapath`, `Controller`, `dmac_mem_adapter`, `regn`, `counter_n` | `T03`, `T04`, `T05`, `T08`, `T17` | Thiết kế Chương 4; Bảng kết quả Chương 5 |
| **RQ02** | Chịu được bộ nhớ chậm (Wait-State) bất kỳ mà không mất hoặc ghi lặp dữ liệu | `Controller`, `dmac_mem_adapter` | `T09`, `T10`, `T11` | FSM & Timing Chương 4; Dạng sóng stall Chương 5 |
| **RQ03** | Kiểm tra hợp lệ tham số, xử lý Timeout/Reset an toàn (không ghi muộn) và phát IRQ chuẩn W1C | `dmac_cfg_check`, `Ctrl_reg_file`, `dma_bus_interface`, `Controller` | `T01`, `T02`, `T06`, `T07`, `T13`..`T16`, `T18`, `T20` | Đặc tả CSR Chương 2; Kết quả test biên Chương 5 |
| **RQ04** | Chia sẻ Bus chính xác theo 2 chế độ Burst và Cycle Stealing, bảo toàn ngữ cảnh khi trả bus | `dma_bus_interface`, `Controller`, `datapath` | `T12`, `T19` | Giao thức Bus Chương 3; So sánh thực nghiệm Chương 6 |
| **RQ05** | Toàn bộ kết quả kiểm chứng và số liệu hiệu năng tái lập tự động từ mã nguồn bằng 1 lệnh | `scripts/*`, `tb/checkers/*`, `DMAC_tb.v` | Toàn bộ `T01..T20` + 20 seeds + Benchmark CSV | Phương pháp kiểm chứng Chương 5; Biểu đồ Chương 6 & Phụ lục |

---

## 3. Tài liệu Tham khảo Học thuật Gợi ý cho Báo cáo

1. David A. Patterson, John L. Hennessy, *Computer Organization and Design: The Hardware/Software Interface*, Morgan Kaufmann (Chương I/O và Bus Arbitration).
2. William Stallings, *Computer Organization and Architecture: Designing for Performance*, Pearson (Chương Input/Output — Direct Memory Access).
3. IEEE Std 1364-2005 / IEEE Std 1800-2012, *IEEE Standard for Verilog / SystemVerilog Hardware Description Language*.
4. Clifford E. Cummings, *Synthesizable Finite State Machine Design Techniques Using SystemVerilog*, SNUG Papers.
