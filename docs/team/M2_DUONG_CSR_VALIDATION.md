# Hồ sơ Công việc Chi tiết — M2: Đặng Thị Thùy Dương

> **Vai trò:** Thiết kế Khối Thanh ghi Điều khiển/Trạng thái (`CSR`), Mạch Kiểm tra Hợp lệ Tham số 9-bit & Hệ thống Ngắt (`W1C` / `IRQ`)  
> **File nhật ký AI cá nhân:** `docs/ai/status/M2_duong.status.md`  
> **Hợp đồng cổng bắt buộc tuân thủ:** `docs/spec/02_CSR_REGISTER_MAP.md` & `docs/spec/04_MODULE_INTERFACES.md` (Mục 2)

---

## 1. Tổng quan Trách nhiệm của Bạn

Bạn phụ trách toàn bộ **"bộ mặt giao tiếp giữa CPU và DMAC"** — nơi CPU lập trình cấu hình, phát lệnh chạy, kiểm tra lỗi tham số ngay từ cửa vào và nhận thông báo hoàn tất qua cờ trạng thái hoặc ngắt phần cứng:

1. **Thiết kế RTL tổng hợp được trong bộ DMAC (`rtl/`):**
   - `rtl/dmac_cfg_check.v`: Mạch tổ hợp kiểm tra hợp lệ tác vụ bằng số học 9-bit (`is_zero_len`, `err_range`, `err_overlap`, `cfg_valid`).
   - `rtl/Ctrl_reg_file.v`: Không gian thanh ghi `0x0..0x9` (`MODE`, `SRC`, `DST`, `LEN`, `COMMAND.START`, `STATUS` có `W1C`, `IRQ_ENABLE`, `ERROR_CODE`), khóa bảo vệ cấu hình khi `busy == 1` và tạo tín hiệu ngắt `irq`.
2. **Thiết kế Kiểm thử Đơn vị (`tb/tests/`):**
   - `tb/tests/tb_csr_unit.v`: Kiểm chứng toàn diện 7 kịch bản hướng đích thuộc phạm vi CSR (`T01`, `T02`, `T06`, `T07`, `T16`, `T18`, `T20`).
3. **Báo cáo:**
   - Biên soạn **Chương 2** (Nguyên lý hoạt động 4 giai đoạn của DMAC, phân tích và so sánh các chế độ truyền Burst / Cycle Stealing / Transparent, thiết kế bảng Register Map và cơ chế trạng thái W1C/IRQ).

---

## 2. Hướng dẫn Thiết kế Kỹ thuật Từng Module Verilog

### 2.1. `rtl/dmac_cfg_check.v` (Kiểm tra tham số bằng số học 9-bit)
- Tuân thủ đúng thứ tự ưu tiên tại `docs/spec/01_SYSTEM_AND_DATA_RULES.md`:
  1. `is_zero_len = (xfer_len == 8'd0);`
  2. Mở rộng 9-bit để cộng không bị tràn vòng:
     - `src_end = {1'b0, src_addr} + {1'b0, xfer_len};`
     - `dst_end = {1'b0, dst_addr} + {1'b0, xfer_len};`
     - `err_range = !is_zero_len && ((src_end > 9'd256) || (dst_end > 9'd256));`
  3. Kiểm tra chồng lấn chỉ khi `!is_zero_len && !err_range`:
     - Hai đoạn không giao nhau khi `src_end <= {1'b0, dst_addr}` HOẶC `dst_end <= {1'b0, src_addr}`.
     - Ngược lại thì `err_overlap = 1'b1` (bao gồm cả trường hợp `src_addr == dst_addr` với `xfer_len > 0`).
  4. `cfg_valid = !is_zero_len && !err_range && !err_overlap;`

### 2.2. `rtl/Ctrl_reg_file.v`
- **Tín hiệu đọc/ghi từ CPU:**
  - `wire cpu_wr = (!cs_n && !iow_n && ior_n);`
  - `wire cpu_rd = (!cs_n && !ior_n && iow_n);`
  - `assign dbin_oe = cpu_rd;`
  - Xuất `dbin_out` bằng khối tổ hợp `always @(*)` dựa theo `ain[3:0]`: các địa chỉ `0x2, 0x5, 0x6 (COMMAND), 0xA..0xF` luôn trả về `8'h00`; các bit dự phòng của `MODE`, `STATUS`, `IRQ_ENABLE`, `ERROR_CODE` luôn ghép `0`.
- **Khóa ghi khi `busy == 1`:**
  - Chỉ cho phép CPU ghi `MODE (0x0)`, `SRC (0x1)`, `DST (0x3)`, `LEN (0x4)`, `IRQ_ENABLE (0x8)` và `COMMAND (0x6)` khi `!busy`. Nếu `busy == 1`, bỏ qua hoàn toàn các lệnh ghi này.
- **Xử lý lệnh `COMMAND.START` (`cpu_wr && ain == 4'h6 && dbin_in[0] == 1'b1 && !busy`):**
  - Mặc định ở đầu mỗi cạnh clock: `task_start_pulse <= 1'b0;` (đảm bảo luôn là xung rộng đúng 1 chu kỳ).
  - Khi nhận lệnh `START` hợp lệ lúc `!busy`:
    - Nếu `is_zero_len`: `done <= 1'b1; error <= 1'b0; error_code <= 3'd0; busy <= 1'b0;` (không phát `task_start_pulse`).
    - Nếu `err_range`: `done <= 1'b0; error <= 1'b1; error_code <= 3'd1; busy <= 1'b0;`
    - Nếu `err_overlap`: `done <= 1'b0; error <= 1'b1; error_code <= 3'd2; busy <= 1'b0;`
    - Nếu `cfg_valid`: `done <= 1'b0; error <= 1'b0; error_code <= 3'd0; busy <= 1'b1; task_start_pulse <= 1'b1;`
- **Xử lý `STATUS` (`0x7`) kiểu W1C & Ưu tiên sự kiện phần cứng cùng cạnh:**
  - Khi CPU ghi vào `0x7` với `dbin_in[1] == 1'b1`, xóa `done <= 1'b0` **TRỪ KHI** `hw_done_pulse == 1'b1` tại đúng cạnh đó (ưu tiên phần cứng: `done <= 1'b1`).
  - Tương tự, khi CPU ghi vào `0x7` với `dbin_in[2] == 1'b1`, xóa `error <= 1'b0` và `error_code <= 3'd0` **TRỪ KHI** `hw_err_pulse == 1'b1` tại đúng cạnh đó (`error <= 1'b1`, `error_code <= hw_err_code`).
  - Khi `hw_done_pulse` hoặc `hw_err_pulse` bằng `1`, hạ `busy <= 1'b0`.
- **Đường ngắt `irq`:**
  - `assign irq = (done & irq_en[0]) | (error & irq_en[1]);`

---

## 3. Kiểm thử Đơn vị của Riêng Bạn (`tb/tests/tb_csr_unit.v`)

Trong `tb_csr_unit.v`, bạn nối `Ctrl_reg_file` (bên trong gọi `dmac_cfg_check`) và viết các task `csr_write(addr, data)`, `csr_read(addr, expected)` để kiểm tra tự động:
1. **T01 & T20:** Reset xong đọc cả 16 địa chỉ `0x0..0xF` đều ra `0x00`; ghi `0xFF` vào các thanh ghi và kiểm tra các bit reserved vẫn đọc ra `0`.
2. **T02:** Cấu hình `LEN = 0`, ghi `START = 1` $\rightarrow$ `task_start_pulse` không lên `1`, `STATUS` báo `DONE = 1, BUSY = 0`.
3. **T06:** Cấu hình `SRC = 250, LEN = 10` $\rightarrow$ ghi `START = 1` $\rightarrow$ `STATUS.ERROR = 1`, `ERROR_CODE = 1`. Kiểm tra biên hợp lệ sát nút `SRC = 0, DST = 128, LEN = 128` $\rightarrow$ `task_start_pulse` bật `1`, `BUSY = 1`.
4. **T07:** Cấu hình `SRC = 32, DST = 40, LEN = 16` (giao nhau) và `SRC = 50, DST = 50, LEN = 1` $\rightarrow$ `ERROR = 1`, `ERROR_CODE = 2`.
5. **T16:** Khi `BUSY = 1`, thử ghi đổi `SRC, DST, LEN, MODE` và ghi lại `START = 1` $\rightarrow$ xác nhận `cfg_src/dst/len/mode` không hề nhúc nhích và không phát thêm `task_start_pulse`.
6. **T18:** Bật `IRQ_ENABLE`, mô phỏng `hw_done_pulse` $\rightarrow$ `irq == 1` $\rightarrow$ ghi `W1C` vào `STATUS` $\rightarrow$ `irq == 0`; thử phát `hw_done_pulse` đúng vào cạnh CPU ghi `W1C` $\rightarrow$ xác nhận `DONE` vẫn bằng `1`!

Lệnh chạy kiểm tra trên máy của bạn:
```powershell
New-Item -ItemType Directory -Path build -Force | Out-Null
iverilog -g2012 -Wall -o build/m2_csr.vvp rtl/dmac_cfg_check.v rtl/Ctrl_reg_file.v tb/tests/tb_csr_unit.v
vvp build/m2_csr.vvp
```

---

## 4. Checklist Tiến độ theo Mốc `M0..M6`

- [ ] **M0:** Nắm vững `02_CSR_REGISTER_MAP.md` và cổng module tại Mục 2 của `04_MODULE_INTERFACES.md`.
- [ ] **M1:** Viết xong `dmac_cfg_check.v` và khung đọc/ghi cơ bản của `Ctrl_reg_file.v` để ghép truyền thử cùng nhóm; viết bản nháp Chương 2.
- [ ] **M3:** Hoàn tất toàn bộ logic `W1C`, `IRQ`, khóa `BUSY`, ưu tiên cạnh trùng và vượt qua 100% bài test trong `tb_csr_unit.v`.
- [ ] **M4–M5:** Phối hợp cùng M5 (Huy) khi chạy tích hợp `T01, T02, T06, T07, T16, T18, T20` ở cấp hệ thống `DMAC.v`.
- [ ] **M6:** Hoàn thiện Chương 2 (bảng Register Map, sơ đồ khối CSR và so sánh các chế độ truyền).

---

## 5. Câu hỏi Chuẩn bị Bảo vệ Trước Giảng viên

1. **Hỏi:** *Tại sao thanh ghi `COMMAND.START` được thiết kế dạng xung lệnh đọc về `0` còn `STATUS.DONE` lại là dạng sticky `W1C`?*  
   **Gợi ý trả lời:** Nếu `START` giữ mức `1`, ngay khi tác vụ vừa xong (`BUSY` hạ xuống `0`) mạch sẽ tự chạy lặp lại ngoài ý muốn của CPU. Ngược lại, `DONE` và `ERROR` phải tự giữ mức (`sticky`) để CPU dùng polling hay xử lý ngắt đều không bị lỡ sự kiện; cơ chế `Write-1-to-Clear` cho phép CPU xóa chính xác từng cờ mà không vô tình xóa nhầm cờ khác như khi ghi đè thông thường.
2. **Hỏi:** *Tại sao mạch kiểm tra `RANGE` của em phải mở rộng lên 9 bit?*  
   **Gợi ý trả lời:** Vì `SRC` và `LEN` đều rộng 8 bit (`0..255`). Nếu cộng trong 8 bit, `250 + 10 = 260` sẽ bị tràn mất bit nhớ thành `4` (`< 255`), làm mạch tưởng nhầm là hợp lệ và ghi vòng lại đầu RAM gây hỏng dữ liệu.
3. **Hỏi:** *Chuyện gì xảy ra nếu CPU ghi `1` xóa cờ `DONE` đúng vào cạnh clock mà phần cứng báo hoàn tất một tác vụ?*  
   **Gợi ý trả lời:** Trong `Ctrl_reg_file.v`, em thiết kế ưu tiên sự kiện phần cứng (`hw_done_pulse` / `hw_err_pulse`) cao hơn thao tác xóa `W1C` cùng cạnh, đảm bảo thông báo của sự kiện mới không bao giờ bị nuốt mất.
