# Hồ sơ Công việc Chi tiết — M3: Nguyễn Đăng Hiếu

> **Vai trò:** Thiết kế Giao thức Chiếm/Nhường Quyền Bus (`dma_bus_interface`), Bộ đếm `BUS_TIMEOUT`, Trọng tài Hệ thống (`bus_arbiter`) & Mô hình CPU Tranh chấp Bus  
> **File nhật ký AI cá nhân:** `docs/ai/status/M3_hieu.status.md`  
> **Hợp đồng cổng bắt buộc tuân thủ:** `docs/spec/03_BUS_AND_HANDSHAKE.md` & `docs/spec/04_MODULE_INTERFACES.md` (Mục 3)

---

## 1. Tổng quan Trách nhiệm của Bạn

Bạn nắm giữ **trái tim của cơ chế chia sẻ tài nguyên Bus hệ thống** giữa CPU và DMAC — phần tạo nên sự khác biệt bản chất giữa hai chế độ **Burst Mode** và **Cycle Stealing Mode**:

1. **Thiết kế RTL tổng hợp được trong bộ DMAC (`rtl/`):**
   - `rtl/dma_bus_interface.v`: Máy trạng thái FSM quản lý toàn bộ vòng đời bắt tay Bus (`dreq`, `hreq`, `hlda`, `dack`), tách biệt hoàn toàn trạng thái tác vụ đang chạy (`task_active`) khỏi trạng thái đang nắm bus (`bus_granted`), điều khiển nhả/xin lại bus sau mỗi word ở **Cycle Stealing**, và bảo vệ quá hạn chờ cấp bus (`bus_timeout_pulse` ứng với `ERROR_CODE = 3`).
2. **Thiết kế Mô hình Trọng tài & CPU cho Môi trường Hệ thống (`tb/models/` & `tb/tests/`):**
   - `tb/models/bus_arbiter.v`: Khối trọng tài và ghép kênh (Mux) kết nối CPU và DMAC vào chung một bộ nhớ `sync_ram_wait`, đảm bảo không thu hồi bus giữa chừng và chống đói CPU khi chạy Cycle Stealing.
   - `tb/models/cpu_bus_master.v`: Mô hình CPU phát lưu lượng truy cập RAM (thưa hoặc liên tục), tự động đo đếm `stat_bus_stall_cycles` và `stat_max_req_latency` phục vụ thực nghiệm Chương 6.
   - `tb/tests/tb_bus_arb_unit.v`: Kiểm chứng độc lập các ca `T12`, `T13`, `T19`.
3. **Báo cáo:**
   - Biên soạn **Chương 3** (Phân tích & so sánh các kiến trúc Flow-Through, Fly-by, Scatter-Gather, Smart DMA; cơ sở lựa chọn Flow-Through; thiết kế FSM giao tiếp Bus và chính sách Trọng tài Bus).

---

## 2. Hướng dẫn Thiết kế Kỹ thuật Từng Module Verilog

### 2.1. `rtl/dma_bus_interface.v` (Tách `task_active` khỏi `bus_granted`)
- Khai báo đúng cổng tại Mục 3.1 của `docs/spec/04_MODULE_INTERFACES.md`. *(Lưu ý đặt tên module là `dma_bus_interface` để tránh đụng từ khóa `interface` của SystemVerilog `-g2012`).*
- **Các trạng thái FSM gợi ý:**
  1. `S_IDLE`: Chờ `task_start_pulse == 1'b1`. Khi nhận xung start $\rightarrow$ sang `S_WAIT_DREQ` (bật `task_active = 1`).
  2. `S_WAIT_DREQ`: Nếu `dreq == 1'b1` $\rightarrow$ xóa bộ đếm timeout `to_cnt <= 0`, sang `S_REQ_BUS`.
  3. `S_REQ_BUS`: Giữ `hreq = 1'b1`, `bus_granted = 1'b0`. Tại mỗi `posedge clk`:
     - **Ưu tiên kiểm tra `hlda` trước:** Nếu `hlda == 1'b1` $\rightarrow$ sang `S_GRANTED`, xóa `to_cnt <= 0`.
     - Nếu `hlda == 1'b0`: kiểm tra nếu `to_cnt + 1 == TIMEOUT_CYCLES` $\rightarrow$ phát xung `bus_timeout_pulse` 1 chu kỳ, hạ `hreq = 0`, quay về `S_IDLE`. Ngược lại tăng `to_cnt <= to_cnt + 1`.
  4. `S_GRANTED`: Giữ `hreq = 1'b1`, `bus_granted = 1'b1`, `dack = 1'b1`.
     - Nếu nhận `core_done_pulse` hoặc `core_abort_pulse`: tác vụ đã kết thúc (hoặc lỗi RAM) $\rightarrow$ sang `S_END_WAIT_HLDA_LOW` (hạ `hreq = 0`, chờ `hlda == 0` rồi về `S_IDLE`).
     - Nếu nhận `word_done_pulse` **VÀ** `cfg_mode == 1'b1` (**Cycle Stealing**): cần nhường bus sau 1 word $\rightarrow$ sang `S_YIELD_WAIT_HLDA_LOW` (hạ `hreq = 0`, `bus_granted = 0`, nhưng vẫn giữ `task_active = 1`).
     - Nếu `cfg_mode == 1'b0` (**Burst**): phớt lờ `word_done_pulse`, giữ nguyên `S_GRANTED` cho tới `core_done_pulse`.
  5. `S_YIELD_WAIT_HLDA_LOW`: Giữ `hreq = 0`, chờ tới khi quan sát thấy `hlda == 1'b0` (Arbiter xác nhận đã thu hồi grant và có thể phục vụ CPU) $\rightarrow$ quay lại `S_WAIT_DREQ` để xin bus cho word kế tiếp!
  6. `S_END_WAIT_HLDA_LOW`: Giữ `hreq = 0`, `task_active = 0`; khi `hlda == 1'b0` $\rightarrow$ về `S_IDLE`.

### 2.2. `tb/models/bus_arbiter.v` (Chính sách Công bằng & Không Cướp Bus Giữa Giao dịch)
- **Ba trạng thái chủ Bus:** `ARB_IDLE`, `ARB_CPU`, `ARB_DMA`.
- Khi ở `ARB_CPU`: Giữ `cpu_grant = 1` cho tới khi giao dịch hiện tại của CPU hoàn tất (`(cpu_rd_n && cpu_wr_n) || ram_ready`). Nếu sau đó `dma_hreq == 1` và CPU vừa được phục vụ ít nhất 1 giao dịch (hoặc `!cpu_req`), chuyển sang `ARB_DMA`.
- Khi ở `ARB_DMA`: Giữ `dma_hlda = 1` liên tục chừng nào `dma_hreq == 1` (tuyệt đối không tự thu hồi `dma_hlda` khi `dma_hreq` vẫn bằng `1`). Ngay khi DMAC hạ `dma_hreq == 0`:
  - Nếu `cpu_req == 1`: hạ `dma_hlda = 0` và chuyển sang **`ARB_CPU`** ngay để đảm bảo CPU luôn được thực hiện ít nhất 1 giao dịch đang chờ giữa hai lần Cycle Stealing của DMAC!
  - Nếu `cpu_req == 0`: về `ARB_IDLE`.
- **Ghép kênh đường tín hiệu xuống `sync_ram_wait`:**
  - Khi ở `ARB_DMA` và `dma_bus_oe == 1`: nối `dma_rd_n, dma_wr_n, dma_addr, dma_wdata` xuống RAM; trả `ram_ready` về `dma_ready` (`cpu_ready = 0`).
  - Khi ở `ARB_CPU`: nối `cpu_rd_n, cpu_wr_n, cpu_addr, cpu_wdata` xuống RAM; trả `ram_ready` về `cpu_ready` (`dma_ready = 0`).
  - Khi ở `ARB_IDLE`: `ram_rd_n = 1'b1`, `ram_wr_n = 1'b1`, `cpu_ready = 0`, `dma_ready = 0`.

### 2.3. `tb/models/cpu_bus_master.v`
- Khi `enable_traffic == 1`, phát các yêu cầu đọc tuần hoàn vào vùng địa chỉ an toàn `safe_base_addr` (không trùng vùng đích DMA).
- Trong mỗi chu kỳ mà `cpu_req == 1 && cpu_grant == 0` (chưa được Arbiter cấp bus vì DMAC đang giữ bus): tăng bộ đếm `stat_bus_stall_cycles <= stat_bus_stall_cycles + 1`.
- Đo tổng số chu kỳ từ lúc nâng `cpu_req = 1` tới lúc nhận `cpu_grant && cpu_ready`, cập nhật `stat_max_req_latency` nếu lớn hơn kỷ lục cũ.

---

## 3. Kiểm thử Đơn vị của Riêng Bạn (`tb/tests/tb_bus_arb_unit.v`)

Viết testbench nối `dma_bus_interface` + một bộ giả lập Core đơn giản + `bus_arbiter` + `cpu_bus_master` + `sync_ram_wait`:
1. **T12 (Delayed Grant):** Cho CPU giữ giao dịch trên RAM có độ trễ 5 chu kỳ đúng lúc DMAC xin `hreq` $\rightarrow$ xác nhận `bus_granted` chỉ bật sau khi CPU xong giao dịch, không bao giờ có 2 master đụng nhau.
2. **T13 (BUS_TIMEOUT):** Cố tình kẹp `hlda = 0` trong `64` chu kỳ $\rightarrow$ xác nhận đúng chu kỳ thứ 64 `bus_timeout_pulse` bật lên `1`, `hreq` hạ về `0` và FSM quay về `S_IDLE`. Thử cấp `hlda = 1` ở chu kỳ `63` $\rightarrow$ thành công bình thường, không timeout giả!
3. **T19 (Burst vs Cycle Stealing Contention):** Bật `cpu_bus_master` phát yêu cầu liên tục (`req_gap_cycles = 0`), chạy truyền 8 word ở Burst rồi chạy truyền 8 word ở Cycle Stealing $\rightarrow$ xác nhận ở Burst `stat_max_req_latency` của CPU kéo dài bằng cả khối 8 word, còn ở Cycle Stealing CPU được xen vào phục vụ đều đặn sau từng word!

Lệnh chạy kiểm tra trên máy của bạn:
```powershell
New-Item -ItemType Directory -Path build -Force | Out-Null
iverilog -g2012 -Wall -o build/m3_bus.vvp rtl/dma_bus_interface.v tb/models/bus_arbiter.v tb/models/cpu_bus_master.v tb/models/sync_ram_wait.v tb/tests/tb_bus_arb_unit.v
vvp build/m3_bus.vvp
```

---

## 4. Checklist Tiến độ theo Mốc `M0..M6`

- [ ] **M0:** Nắm vững `03_BUS_AND_HANDSHAKE.md` và cổng module tại Mục 3 của `04_MODULE_INTERFACES.md`.
- [ ] **M1:** Viết xong `dma_bus_interface.v` (chạy được Burst cơ bản trước) để ghép luồng truyền đầu tiên; viết bản nháp Chương 3.
- [ ] **M2–M3:** Hoàn thiện nhánh Cycle Stealing (`S_YIELD_WAIT_HLDA_LOW`) và bộ đếm `BUS_TIMEOUT` trong `dma_bus_interface.v`.
- [ ] **M4:** Hoàn tất `bus_arbiter.v`, `cpu_bus_master.v` và đạt `PASS` toàn bộ `tb_bus_arb_unit.v`; phối hợp cùng M5 ghép lên `DMAC_tb.v`.
- [ ] **M6:** Hoàn thiện Chương 3 (bảng đối sánh các kiến trúc DMAC, sơ đồ FSM giao tiếp Bus và giản đồ bắt tay `HRQ`/`HLDA`).

---

## 5. Câu hỏi Chuẩn bị Bảo vệ Trước Giảng viên

1. **Hỏi:** *Tại sao nhóm chọn kiến trúc Flow-Through thay vì Fly-by?*  
   **Gợi ý trả lời:** Kiến trúc Fly-by đọc và ghi trong cùng một chu kỳ bus nên đòi hỏi thiết bị I/O có kênh DACK điều khiển riêng biệt tách khỏi đường địa chỉ bộ nhớ; trong khi bài toán Memory-to-Memory trên một RAM dùng chung một cổng địa chỉ buộc phải tách thành pha đọc nguồn vào thanh ghi đệm `RegT` rồi pha ghi ra đích theo kiến trúc Flow-Through.
2. **Hỏi:** *Trong chế độ Cycle Stealing, tại sao sau khi hạ `HREQ = 0` module của em phải chờ `HLDA == 0` rồi mới được xin bus lại cho word tiếp theo?*  
   **Gợi ý trả lời:** Nếu nâng lại `HREQ = 1` ngay khi chưa thấy `HLDA` hạ xuống `0`, DMAC có thể hiểu nhầm tín hiệu `HLDA = 1` cũ của vòng trước là grant mới, làm mất cơ hội xen vào của CPU và phá vỡ giao thức bắt tay 4 pha với Trọng tài Bus.
3. **Hỏi:** *Tại sao ở Cycle Stealing ta nhả bus sau mỗi 1 word (1 Read + 1 Write) chứ không nhả ở giữa pha Read và pha Write?*  
   **Gợi ý trả lời:** Hoàn tất trọn vẹn cặp Read-Write của 1 word giúp trạng thái bộ nhớ và ngữ cảnh (`RegA`, `RegB`, `Cnt_i`) tiến lên một bước nguyên tử rõ ràng, giảm một nửa chi phí chuyển quyền bus thừa mà vẫn giới hạn thời gian chờ tối đa của CPU chỉ còn cỡ 2 giao dịch RAM.
