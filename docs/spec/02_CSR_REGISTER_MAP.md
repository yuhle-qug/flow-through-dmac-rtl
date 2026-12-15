# Đặc tả 02: Bản đồ Thanh ghi Điều khiển & Trạng thái (CSR Register Map)

Khối `Ctrl_reg_file` đóng vai trò là giao diện **Slave** nối với CPU qua bus địa chỉ 4-bit `ain[3:0]`, dữ liệu 8-bit và các tín hiệu điều khiển tích cực thấp `cs_n`, `ior_n`, `iow_n`.

---

## 1. Bảng Ánh xạ Địa chỉ Thanh ghi (`0x0..0xF`)

| Địa chỉ (`ain`) | Tên thanh ghi | Quyền truy cập | Giá trị Reset | Mô tả từng trường bit (`[7:0]`) |
|---|---|---|---|---|
| `4'h0` | **MODE** | R/W *(khi `!BUSY`)* | `8'h00` | `Bit [0]`: Chế độ chiếm bus (`0` = **Burst Mode**, `1` = **Cycle Stealing Mode**).<br>`Bit [7:1]`: Reserved (đọc luôn bằng `0`, ghi bỏ qua). |
| `4'h1` | **SRC** | R/W *(khi `!BUSY`)* | `8'h00` | `Bit [7:0]`: Địa chỉ bắt đầu vùng nhớ nguồn (`0x00..0xFF`). |
| `4'h2` | *RESERVED* | R=0, W bỏ qua | `8'h00` | Dự phòng mở rộng (đọc trả về `8'h00`, ghi không có tác dụng). |
| `4'h3` | **DST** | R/W *(khi `!BUSY`)* | `8'h00` | `Bit [7:0]`: Địa chỉ bắt đầu vùng nhớ đích (`0x00..0xFF`). |
| `4'h4` | **LEN** | R/W *(khi `!BUSY`)* | `8'h00` | `Bit [7:0]`: Số lượng word (byte) cần sao chép (`0..255`). |
| `4'h5` | *RESERVED* | R=0, W bỏ qua | `8'h00` | Dự phòng mở rộng (đọc trả về `8'h00`, ghi không có tác dụng). |
| `4'h6` | **COMMAND** | W *(chỉ khi `!BUSY`)*, R=0 | `8'h00` | `Bit [0]` (**START**): Ghi `1` khi `!BUSY` để phát lệnh khởi chạy tác vụ. Đây là thanh ghi phát xung lệnh, không lưu mức; đọc luôn trả về `8'h00`. |
| `4'h7` | **STATUS** | R / W1C chọn lọc | `8'h00` | `Bit [0]` (**BUSY**): Chỉ đọc (`RO`). Bằng `1` khi tác vụ đang thực thi.<br>`Bit [1]` (**DONE**): Sticky, xóa bằng **W1C** (ghi `1` để xóa về `0`).<br>`Bit [2]` (**ERROR**): Sticky, xóa bằng **W1C** (ghi `1` để xóa về `0`, đồng thời xóa `ERROR_CODE` về `0` khi không có lỗi mới cùng cạnh).<br>`Bit [7:3]`: Reserved (`0`). |
| `4'h8` | **IRQ_ENABLE** | R/W *(khi `!BUSY`)* | `8'h00` | `Bit [0]` (**DONE_IE**): Cho phép phát ngắt khi `DONE == 1`.<br>`Bit [1]` (**ERR_IE**): Cho phép phát ngắt khi `ERROR == 1`.<br>`Bit [7:2]`: Reserved (`0`). |
| `4'h9` | **ERROR_CODE** | RO (Chỉ đọc) | `8'h00` | `Bit [2:0]`: Mã lỗi của tác vụ gần nhất:<br>• `3'd0`: `NONE` (Không có lỗi)<br>• `3'd1`: `RANGE` (Tràn địa chỉ `> 255`)<br>• `3'd2`: `OVERLAP` (Chồng lấn vùng nguồn và đích)<br>• `3'd3`: `BUS_TIMEOUT` (Quá hạn chờ cấp quyền bus `hlda`)<br>• `3'd4`: `MEM_TIMEOUT` (Quá hạn chờ bộ nhớ `resp_ready`)<br>`Bit [7:3]`: Reserved (`0`). |
| `4'hA..4'hF` | *RESERVED* | R=0, W bỏ qua | `8'h00` | Toàn bộ không gian còn lại đọc trả về `8'h00`, ghi không tác dụng. |

---

## 2. Giao thức Đọc/Ghi Thanh ghi từ CPU

- **Thao tác Ghi CSR (CPU Write):** Hợp lệ tại cạnh lên `posedge clk` khi `cs_n == 1'b0 && iow_n == 1'b0` (lúc này `ior_n == 1'b1`). Dữ liệu lấy từ `dbin_in[7:0]`.
- **Thao tác Đọc CSR (CPU Read):** Khi `cs_n == 1'b0 && ior_n == 1'b0` (lúc này `iow_n == 1'b1`), khối CSR bật `dbin_oe = 1'b1` và xuất giá trị thanh ghi tương ứng với `ain` ra `dbin_out[7:0]` bằng **logic tổ hợp** (để CPU có thể chốt dữ liệu ngay ở cạnh lên kế tiếp mà không bị trễ thêm 1 chu kỳ hoặc lệch pha tristate). Khi không đọc (`cs_n == 1'b1 || ior_n == 1'b1`), `dbin_oe = 1'b0`.

---

## 3. Quy tắc Trạng thái, W1C và Ngắt (`IRQ`)

1. **Khi nhận lệnh `COMMAND.START = 1` lúc `BUSY == 0`:**
   - Tự động xóa kết quả cũ (`DONE <= 0`, `ERROR <= 0`, `ERROR_CODE <= 3'd0`) trước khi đánh giá tác vụ mới.
   - Đánh giá tổ hợp qua `dmac_cfg_check`:
     - Nếu `is_zero_len`: đặt ngay `DONE <= 1'b1`, `BUSY <= 1'b0`, không phát `task_start_pulse`.
     - Nếu `err_range`: đặt ngay `ERROR <= 1'b1`, `ERROR_CODE <= 3'd1`, `BUSY <= 1'b0`, không phát `task_start_pulse`.
     - Nếu `err_overlap`: đặt ngay `ERROR <= 1'b1`, `ERROR_CODE <= 3'd2`, `BUSY <= 1'b0`, không phát `task_start_pulse`.
     - Nếu `cfg_valid`: đặt `BUSY <= 1'b1` và phát xung `task_start_pulse <= 1'b1` trong đúng **1 chu kỳ clock** để đánh thức Bus Interface và Core.
2. **Loại trừ lẫn nhau giữa `DONE` và `ERROR`:**
   - Với cùng một tác vụ, `DONE` và `ERROR` không bao giờ cùng bằng `1`. Khi `hw_done_pulse` báo về: `BUSY <= 0`, `DONE <= 1`. Khi `hw_err_pulse` (`bus_timeout_pulse` hoặc `mem_timeout_pulse`) báo về: `BUSY <= 0`, `ERROR <= 1`, `ERROR_CODE <= hw_err_code`.
3. **Quy tắc ưu tiên khi W1C trùng cạnh với sự kiện phần cứng:**
   - Nếu tại cùng một cạnh `posedge clk`, CPU ghi `1` để xóa `STATUS.DONE` (hoặc `STATUS.ERROR`) đúng lúc phần cứng phát `hw_done_pulse` (hoặc `hw_err_pulse`), **sự kiện phần cứng mới luôn được ưu tiên giữ lại (`1'b1`)** để không bao giờ làm mất thông báo hoàn tất/lỗi.
4. **Công thức đường ngắt `irq` (Level-sensitive):**
   ```verilog
   assign irq = (status_done && irq_en_done) || (status_error && irq_en_err);
   ```
   Tín hiệu `irq` giữ mức cao liên tục cho đến khi CPU xóa cờ tương ứng trong `STATUS` bằng thao tác `W1C` (hoặc tắt bit cho phép trong `IRQ_ENABLE`, hoặc reset).
