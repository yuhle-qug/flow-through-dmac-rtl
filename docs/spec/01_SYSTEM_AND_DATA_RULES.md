# Đặc tả 01: Cấu hình Hệ thống, Quy tắc Dữ liệu & Hợp đồng Lỗi

Tài liệu này quy định các tham số kiến trúc, quy tắc kiểm tra hợp lệ của tác vụ truyền và hành vi của bộ DMAC trong các tình huống biên (Reset, Timeout, cấu hình sai).

---

## 1. Cấu hình Hệ thống Chuẩn

| Thuộc tính | Giá trị thiết kế | Giải thích kỹ thuật |
|---|---|---|
| **Miền xung nhịp** | 1 miền clock (`clk`) | CPU model, DMAC, Bus Arbiter và Synchronous RAM hoạt động đồng bộ theo cạnh lên `posedge clk` (chu kỳ mô phỏng chuẩn `20 ns` tương ứng `50 MHz`). |
| **Reset hệ thống** | `rst_n` (Active-low) | Reset tích cực mức thấp (`rst_n == 1'b0`), đưa toàn bộ thanh ghi CSR, FSM và đường yêu cầu bus về trạng thái rảnh xác định. |
| **Độ rộng dữ liệu** | `DATA_WIDTH = 8` | Mỗi đơn vị truyền (`1 word`) rộng `8 bit` (`1 byte`). |
| **Độ rộng địa chỉ** | `ADDR_WIDTH = 8` | Bộ nhớ đánh địa chỉ theo byte từ `0x00` đến `0xFF` (dung lượng `256 byte`). |
| **Độ dài khối truyền** | `LEN_WIDTH = 8` | Số lượng word cần truyền `LEN ∈ [0..255]`. Bộ đếm nội bộ `Cnt_i` dùng **`COUNT_WIDTH = 9` bit** (`0..256`) để tránh tràn số 8-bit. |
| **Bước tăng địa chỉ** | `+1` sau mỗi write commit | Cả địa chỉ nguồn (`RegA`) và địa chỉ đích (`RegB`) chỉ tăng `+1` tại cạnh clock hoàn tất pha ghi của word hiện tại. |
| **Ngưỡng Timeout** | `TIMEOUT_CYCLES = 64` | Tham số hóa được khi biên dịch; áp dụng riêng cho thời gian chờ cấp bus (`BUS_TIMEOUT`) và thời gian chờ bộ nhớ phản hồi (`MEM_TIMEOUT`). |

---

## 2. Quy tắc Kiểm tra Tham số Trước khi Khởi chạy Tác vụ

Khi CPU ghi `COMMAND.START = 1` trong lúc DMAC đang rảnh (`BUSY == 0`), phần cứng thực hiện kiểm tra tham số theo **đúng thứ tự ưu tiên** sau đây trước khi phát bất kỳ yêu cầu chiếm bus nào:

### Bước 1: Kiểm tra `LEN == 0` (No-op hợp lệ)
- **Điều kiện:** `xfer_len == 8'd0`.
- **Hành vi:** Coi là tác vụ rỗng hoàn tất tức thời. DMAC **không** nâng `hreq`, **không** phát giao dịch đọc/ghi RAM, giữ `BUSY = 0`, đặt ngay `STATUS.DONE = 1`, `STATUS.ERROR = 0`, `ERROR_CODE = 3'd0 (NONE)` (và kích hoạt `irq` nếu `IRQ_ENABLE[0] == 1`).

### Bước 2: Kiểm tra Tràn không gian địa chỉ (`ERROR_CODE = 1: RANGE`)
- **Điều kiện (chỉ xét khi `xfer_len > 0`):** Dùng số học **9-bit không dấu** để chống lỗi wrap-around 8-bit:
  ```verilog
  wire [8:0] src_end_plus1 = {1'b0, src_addr} + {1'b0, xfer_len};
  wire [8:0] dst_end_plus1 = {1'b0, dst_addr} + {1'b0, xfer_len};
  wire err_range = (xfer_len != 8'd0) && ((src_end_plus1 > 9'd256) || (dst_end_plus1 > 9'd256));
  ```
- **Hành vi:** Từ chối tác vụ ngay lập tức; không xin bus, không truy cập RAM; giữ `BUSY = 0`, đặt `STATUS.ERROR = 1`, `STATUS.DONE = 0`, `ERROR_CODE = 3'd1 (RANGE)`.

### Bước 3: Kiểm tra Chồng lấn vùng nguồn và vùng đích (`ERROR_CODE = 2: OVERLAP`)
- **Điều kiện (chỉ xét khi `xfer_len > 0` và `!err_range`):** Hai đoạn `[SRC, SRC + LEN - 1]` và `[DST, DST + LEN - 1]` không được giao nhau (bao gồm cả trường hợp `SRC == DST`):
  ```verilog
  wire no_overlap  = (src_end_plus1 <= {1'b0, dst_addr}) || (dst_end_plus1 <= {1'b0, src_addr});
  wire err_overlap = (xfer_len != 8'd0) && !err_range && !no_overlap;
  ```
- **Hành vi:** Từ chối tác vụ ngay lập tức; không xin bus, không sửa RAM; giữ `BUSY = 0`, đặt `STATUS.ERROR = 1`, `STATUS.DONE = 0`, `ERROR_CODE = 3'd2 (OVERLAP)`.

> **Lưu ý thiết kế:** Với không gian RAM 256 byte và yêu cầu hai đoạn nguồn/đích không giao nhau, độ dài tối đa của một ca sao chép hợp lệ là **`LEN = 128`** (ví dụ `SRC = 0`, `DST = 128`, `LEN = 128`). Các giá trị `LEN > 128` tất yếu sẽ rơi vào lỗi `RANGE` hoặc `OVERLAP` và được dùng làm kịch bản kiểm thử bắt lỗi phần cứng.

---

## 3. Quy tắc Bảo vệ Cấu hình Khi Đang Chạy (`BUSY == 1`)

- Khi `BUSY == 1`, các thanh ghi cấu hình tác vụ (`MODE`, `SRC`, `DST`, `LEN`, `IRQ_ENABLE`) bị **khóa ghi**: mọi thao tác ghi của CPU vào các địa chỉ này bị bỏ qua, không làm hỏng cấu hình của tác vụ đang chạy.
- Mọi thao tác ghi `COMMAND.START = 1` khi `BUSY == 1` cũng bị bỏ qua (không khởi động lại bộ đếm hay nạp lại địa chỉ giữa chừng).
- CPU vẫn được phép **đọc** toàn bộ thanh ghi CSR để theo dõi trạng thái khi `BUSY == 1`.

---

## 4. Hợp đồng Reset, Timeout & Chống Ghi Muộn (Late-Commit Prevention)

1. **Reset giữa phiên (`rst_n == 0`):**
   - Ngay lập tức hủy tác vụ hiện tại, hạ `hreq = 0`, hạ `req_valid = 0`, đưa `mem_rd_n = 1`, `mem_wr_n = 1`, xóa toàn bộ thanh ghi CSR và FSM về trạng thái khởi tạo.
   - Các byte đã được commit hợp lệ vào RAM trước thời điểm reset **không** thực hiện hoàn tác (không rollback RAM), nhưng tuyệt đối **không có thêm bất kỳ giao dịch ghi nào** xảy ra tại hoặc sau chu kỳ reset.
2. **Timeout giữa phiên (`BUS_TIMEOUT = 3` hoặc `MEM_TIMEOUT = 4`):**
   - Ngay khi bộ đếm chờ đạt ngưỡng `TIMEOUT_CYCLES` mà chưa nhận được phản hồi hợp lệ (`hlda` hoặc `resp_ready`), DMAC hủy yêu cầu đang treo (`req_valid = 0`, `hreq = 0`), hạ `BUSY = 0`, đặt `STATUS.ERROR = 1` (không bật `DONE`), ghi mã lỗi tương ứng vào `ERROR_CODE`.
   - Mô hình RAM (`sync_ram_wait`) và adapter bắt buộc hủy yêu cầu đang đếm dở ngay khi thấy đường yêu cầu rút về không tích cực, đảm bảo không bao giờ phát sinh **ghi muộn (late commit)** sau khi DMAC đã báo lỗi.
   - Sau khi CPU xóa cờ lỗi bằng `W1C` trên thanh ghi `STATUS`, DMAC sẵn sàng nhận tác vụ mới bình thường mà không cần reset cứng toàn mạch.
