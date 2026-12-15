# Hồ sơ Công việc Chi tiết — M4: Lê Tất Đức Mạnh

> **Vai trò:** Thiết kế Vi kiến trúc Phần Lõi Flow-Through (`datapath`, `Controller`, `core`), Giao thức Wait-State & Bảo toàn Ngữ cảnh  
> **File nhật ký AI cá nhân:** `docs/ai/status/M4_manh.status.md`  
> **Hợp đồng cổng bắt buộc tuân thủ:** `docs/spec/03_BUS_AND_HANDSHAKE.md` & `docs/spec/04_MODULE_INTERFACES.md` (Mục 4)

---

## 1. Tổng quan Trách nhiệm của Bạn

Bạn thiết kế **động cơ xử lý trung tâm của bộ DMAC** — nơi trực tiếp điều khiển dòng chảy của từng byte dữ liệu từ nguồn qua thanh ghi đệm `RegT` tới đích, chịu được độ trễ bộ nhớ bất kỳ và bảo toàn tuyệt đối ngữ cảnh khi nhường bus:

1. **Thiết kế RTL tổng hợp được trong bộ DMAC (`rtl/`):**
   - `rtl/datapath.v`: Quản lý thanh ghi địa chỉ nguồn `RegA` (`8-bit`), địa chỉ đích `RegB` (`8-bit`), thanh ghi đệm dữ liệu `RegT` (`8-bit`), bộ đếm word hoàn tất `Cnt_i` (`9-bit` để không bao giờ tràn 8-bit), mạch cộng `+1` và các bộ so sánh `more_words`, `last_word`. *(Sử dụng các khối `regn` và `counter_n` do M1 Minh Thúy thiết kế).*
   - `rtl/Controller.v`: Máy trạng thái hữu hạn (FSM) điều khiển tuần tự các pha chờ grant, đọc có wait-state, ghi có wait-state, kiểm tra kết thúc hoặc tạm nhường bus ở Cycle Stealing, tích hợp bộ đếm bảo vệ **`MEM_TIMEOUT`** (`ERROR_CODE = 4`).
   - `rtl/core.v`: Module tích hợp `Controller` và `datapath`, định tuyến địa chỉ đọc/ghi (`req_addr`) và dữ liệu ghi (`req_wdata`) sang `dmac_mem_adapter`.
2. **Thiết kế Kiểm thử Đơn vị (`tb/tests/`):**
   - `tb/tests/tb_core_wait.v`: Kiểm chứng độc lập toàn bộ hoạt động của phần lõi dưới các kịch bản `T03`, `T04`, `T05`, `T09`, `T10`, `T14`, `T15`.
3. **Báo cáo:**
   - Biên soạn **Chương 4** (Kiến trúc phân cấp RTL, thiết kế chi tiết Datapath và vai trò của `RegT`, sơ đồ chuyển trạng thái FSM chịu Wait-State & Cycle Stealing, giản đồ xung Timing Diagram).

---

## 2. Hướng dẫn Thiết kế Kỹ thuật Từng Module Verilog

### 2.1. `rtl/datapath.v` (Tách độ rộng tham số & Bảo toàn ngữ cảnh)
- Khai báo đúng các cổng tại Mục 4.1 của `docs/spec/04_MODULE_INTERFACES.md`.
- **Tách bạch tham số độ rộng:**
  - `RegA` và `RegB` khởi tạo từ `regn #(.WIDTH(ADDR_WIDTH))` (`8-bit`). Khi `load_init == 1`, nạp `cfg_src` / `cfg_dst`; khi `commit_word == 1`, nạp `curr_src_addr + 1'b1` / `curr_dst_addr + 1'b1`; các chu kỳ còn lại (`en = 0`) giữ nguyên tuyệt đối địa chỉ!
  - `RegT` khởi tạo từ `regn #(.WIDTH(DATA_WIDTH))` (`8-bit`), nối `.clr(load_init)`, `.en(latch_rdata)`, `.d(resp_rdata)`, `.q(buf_wdata)`.
  - `Cnt_i` khởi tạo từ `counter_n #(.WIDTH(COUNT_WIDTH))` (**`9-bit`**), nối `.load(load_init)`, `.d(9'd0)`, `.en(commit_word)`, `.count(words_done)`.
- **Mạch so sánh kết thúc chính xác:**
  ```verilog
  wire [COUNT_WIDTH-1:0] len_ext = {{(COUNT_WIDTH-LEN_WIDTH){1'b0}}, cfg_len};
  assign more_words = (words_done < len_ext);
  assign last_word  = ((words_done + 9'd1) == len_ext);
  ```

### 2.2. `rtl/Controller.v` (FSM chịu Wait-State & `MEM_TIMEOUT`)
- **Lưu ý sống còn:** Nếu bất kỳ lúc nào `bus_timeout_abort == 1'b1` (do M3 báo quá hạn xin bus), FSM của bạn phải lập tức hủy về `S_IDLE` và xóa bộ đếm timeout bộ nhớ.
- **Các trạng thái FSM chuẩn:**
  1. `S_IDLE`: Khi `task_start_pulse == 1'b1`: bật `load_init = 1` (tổ hợp hoặc chuyển qua trạng thái nạp 1 chu kỳ sao cho `RegA`, `RegB`, `Cnt_i` nạp đúng `cfg_src`, `cfg_dst`, `0`), rồi chuyển sang `S_WAIT_GRANT`.
  2. `S_WAIT_GRANT`: Không phát yêu cầu bộ nhớ (`req_valid = 0`). Đợi tới khi `bus_granted == 1'b1` $\rightarrow$ xóa `mem_to_cnt <= 0`, sang `S_READ_REQ`.
  3. `S_READ_REQ`: Giữ `req_valid = 1'b1`, `req_write = 1'b0` (địa chỉ nối với `curr_src_addr`). Tại mỗi `posedge clk`:
     - Nếu `resp_ready == 1'b1`: bật `latch_rdata = 1'b1` để chốt ngay `resp_rdata` vào `RegT`, xóa `mem_to_cnt <= 0`, chuyển sang **`S_WRITE_REQ`**.
     - Nếu `resp_ready == 1'b0`: giữ nguyên trạng thái `S_READ_REQ` (địa chỉ tự động giữ bất biến!); nếu `mem_to_cnt + 1 == TIMEOUT_CYCLES` $\rightarrow$ phát xung `mem_timeout_pulse` 1 chu kỳ và về `S_IDLE`, ngược lại tăng `mem_to_cnt <= mem_to_cnt + 1`.
  4. `S_WRITE_REQ`: Giữ `req_valid = 1'b1`, `req_write = 1'b1` (địa chỉ nối với `curr_dst_addr`, dữ liệu nối với `buf_wdata` từ `RegT`). Tại mỗi `posedge clk`:
     - Nếu `resp_ready == 1'b1`: bật `commit_word = 1'b1` (tăng `RegA`, `RegB`, `Cnt_i` đúng 1 lần!), xóa `mem_to_cnt <= 0`:
       - Nếu `last_word == 1'b1` (vừa ghi xong byte cuối cùng của tác vụ!): phát xung `core_done_pulse` 1 chu kỳ (hoặc qua trạng thái `S_DONE` 1 chu kỳ) và về `S_IDLE`.
       - Ngược lại (còn byte tiếp theo): phát xung `word_done_pulse` 1 chu kỳ. Nếu `cfg_mode == 1'b0` (**Burst**) $\rightarrow$ quay thẳng lại `S_READ_REQ` cho byte tiếp theo! Nếu `cfg_mode == 1'b1` (**Cycle Stealing**) $\rightarrow$ chuyển sang **`S_YIELD_BUS`**.
     - Nếu `resp_ready == 1'b0`: giữ nguyên `S_WRITE_REQ`; kiểm tra `mem_to_cnt` tương tự pha đọc để phát `mem_timeout_pulse` nếu chạm `TIMEOUT_CYCLES`.
  5. `S_YIELD_BUS`: Giữ `req_valid = 0`. Đợi quan sát thấy `bus_granted == 1'b0` (xác nhận `dma_bus_interface` của M3 đã thực sự nhả bus cho CPU) $\rightarrow$ chuyển sang `S_WAIT_GRANT` để chờ lần cấp bus tiếp theo mà **không** đi qua `load_init`!

### 2.3. `rtl/core.v`
- Nối `Controller` và `datapath`, đồng thời chọn địa chỉ ra `req_addr`:
  ```verilog
  assign req_addr  = req_write ? curr_dst_addr : curr_src_addr;
  assign req_wdata = buf_wdata;
  ```

---

## 3. Kiểm thử Đơn vị của Riêng Bạn (`tb/tests/tb_core_wait.v`)

Trong `tb_core_wait.v`, nối `core` + `dmac_mem_adapter` (của M1, hoặc stub đơn giản nếu test sớm) + `sync_ram_wait`:
1. **T03, T04, T05:** Chạy `LEN = 1`, `LEN = 5` và `LEN = 128` (`SRC=0, DST=128`) $\rightarrow$ đếm chính xác số xung `req_valid && req_write && resp_ready` bằng đúng `1`, `5`, `128`; kiểm tra toàn bộ 256 byte của RAM.
2. **T09 & T10 (Read/Write Stall 1, 2, 7 chu kỳ):** Xác nhận trong suốt các chu kỳ `resp_ready == 0`, `req_addr` và `req_wdata` không hề nhúc nhích, `words_done` không tăng sớm và không có ô RAM nào bị ghi 2 lần.
3. **Cycle Stealing Context Test:** Giả lập `bus_granted` hạ xuống `0` trong 5 chu kỳ sau mỗi `word_done_pulse` rồi bật lại `1` $\rightarrow$ xác nhận `RegA`, `RegB`, `Cnt_i` tiếp tục nối tiếp chính xác từ địa chỉ đang dở!
4. **T14 & T15 (MEM_TIMEOUT & Mid-transfer Reset):** Thử stall `63` chu kỳ (vẫn thành công) và `64` chu kỳ (phát `mem_timeout_pulse`, hủy `req_valid = 0`); thử kéo `rst_n = 0` giữa pha Write-stall rồi khởi động tác vụ mới $\rightarrow$ chạy sạch 100%.

Lệnh chạy kiểm tra trên máy của bạn:
```powershell
New-Item -ItemType Directory -Path build -Force | Out-Null
iverilog -g2012 -Wall -o build/m4_core.vvp rtl/regn.v rtl/counter_n.v rtl/datapath.v rtl/Controller.v rtl/core.v rtl/dmac_mem_adapter.v tb/models/sync_ram_wait.v tb/tests/tb_core_wait.v
vvp build/m4_core.vvp
```

---

## 4. Checklist Tiến độ theo Mốc `M0..M6`

- [ ] **M0:** Nắm vững `03_BUS_AND_HANDSHAKE.md` và cổng module tại Mục 4 của `04_MODULE_INTERFACES.md`.
- [ ] **M1:** Viết xong `datapath.v`, `Controller.v`, `core.v` chạy đúng truyền `1` và `5` byte ở 0-wait; ghép thử cùng nhóm.
- [ ] **M2:** Hoàn thiện toàn bộ cơ chế chịu Wait-State, `S_YIELD_BUS` cho Cycle Stealing và bộ đếm `MEM_TIMEOUT`; đạt `PASS` toàn bộ `tb_core_wait.v`.
- [ ] **M4–M5:** Phối hợp cùng M3 (Hiếu) và M5 (Huy) khi tích hợp lên `DMAC.v`, đảm bảo các xung `word_done_pulse` / `core_done_pulse` khớp từng chu kỳ clock.
- [ ] **M6:** Hoàn thiện Chương 4 (sơ đồ khối Datapath, sơ đồ trạng thái FSM và các giản đồ xung Timing Diagram minh họa).

---

## 5. Câu hỏi Chuẩn bị Bảo vệ Trước Giảng viên

1. **Hỏi:** *Khi bộ nhớ RAM bị chậm (`resp_ready = 0` trong nhiều chu kỳ), Datapath và Controller của em làm thế nào để không bị mất dữ liệu hoặc tăng địa chỉ sớm?*  
   **Gợi ý trả lời:** Trong `Controller.v`, tín hiệu `latch_rdata` (nạp `RegT`) chỉ bật tại cạnh clock thỏa mãn `req_valid && !req_write && resp_ready`, còn `commit_word` (tăng `RegA`, `RegB`, `Cnt_i`) chỉ bật khi `req_valid && req_write && resp_ready`. Khi `resp_ready == 0`, tất cả các đường enable của thanh ghi đều bằng `0` nên địa chỉ và dữ liệu ghi giữ nguyên tuyệt đối trên bus.
2. **Hỏi:** *Làm sao lõi DMAC nhớ được đang truyền tới byte thứ mấy khi nhường bus cho CPU trong Cycle Stealing?*  
   **Gợi ý trả lời:** Tín hiệu nạp cấu hình ban đầu `load_init` chỉ kích hoạt đúng 1 lần khi nhận xung `task_start_pulse` ở đầu tác vụ. Khi tạm nhường bus ở trạng thái `S_YIELD_BUS` và chờ cấp lại ở `S_WAIT_GRANT`, `load_init` luôn bằng `0` nên các thanh ghi tuần tự `RegA`, `RegB` và `Cnt_i` bảo toàn nguyên vẹn địa chỉ và số đếm của word kế tiếp.
3. **Hỏi:** *Vì sao bộ đếm `Cnt_i` trong `datapath.v` được thiết kế rộng 9 bit trong khi `LEN` chỉ rộng 8 bit?*  
   **Gợi ý trả lời:** Để biểu diễn an toàn mọi giá trị đếm lên tới `255` hoặc `256` mà không bị tràn vòng về `0` khi so sánh điều kiện dừng `words_done < cfg_len`.
