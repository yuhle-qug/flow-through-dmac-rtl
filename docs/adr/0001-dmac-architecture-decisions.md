# ADR-0001: Các Quyết định Kiến trúc Cốt lõi của Hệ thống DMAC

- **Trạng thái:** Đã chấp thuận (Accepted)
- **Tác giả:** Nhóm 10
- **Phạm vi ảnh hưởng:** Toàn bộ các khối `rtl/` và `tb/`

## 1. Ngữ cảnh

Nhóm cần thiết kế từ đầu một bộ điều khiển DMA phục vụ sao chép dữ liệu trên hệ thống máy tính dùng chung Bus bộ nhớ, vừa đảm bảo tính rõ ràng về mặt vi kiến trúc để cả 5 thành viên song song triển khai bằng Verilog, vừa xử lý trọn vẹn các bài toán thực tế của phần cứng đồng bộ (độ trễ bộ nhớ, tranh chấp bus với CPU, bảo vệ biên địa chỉ và phục hồi lỗi).

## 2. Các Quyết định Thiết kế

### Quyết định 1: Lựa chọn kiến trúc Flow-Through qua thanh ghi đệm `RegT`
- Trên hệ thống RAM một cổng dùng chung giữa CPU và DMAC, không thể vừa đặt địa chỉ nguồn vừa đặt địa chỉ đích trên cùng một chu kỳ bus.
- Sử dụng thanh ghi đệm 8-bit `RegT` trong `datapath.v` để tách mỗi word thành hai pha tuần tự (Read vào `RegT` $\rightarrow$ Write từ `RegT` ra đích), giúp đường đi dữ liệu minh bạch, dễ kiểm chứng timing và tránh hoàn toàn xung đột bus.

### Quyết định 2: Giao thức nội bộ `req_valid` / `resp_ready` đi kèm `dmac_mem_adapter`
- Tách lõi điều khiển (`core.v`) khỏi chi tiết cực tính mức thấp của bus hệ thống bằng giao diện bắt tay đơn hướng tích cực cao (`req_valid`, `req_write`, `resp_ready`).
- Mọi chuyển đổi sang tín hiệu điều khiển bộ nhớ tích cực thấp (`mem_rd_n`, `mem_wr_n`) và khóa xuất dữ liệu theo `bus_granted` được gom vào một nơi duy nhất là `dmac_mem_adapter.v`, loại bỏ nguy cơ đảo cực tính chồng chéo giữa các khối.

### Quyết định 3: Tách rời `task_start_pulse` khỏi `bus_granted`
- Tín hiệu khởi tạo tác vụ (`task_start_pulse`) chỉ phát đúng 1 chu kỳ ở đầu phiên truyền hợp lệ để nạp `RegA`, `RegB` và xóa `Cnt_i`.
- Tín hiệu sở hữu bus (`bus_granted`) có thể bật/tắt nhiều lần trong suốt một tác vụ khi chạy **Cycle Stealing Mode** mà không bao giờ làm mất ngữ cảnh địa chỉ và bộ đếm hiện tại.

### Quyết định 4: Sử dụng bộ đếm `COUNT_WIDTH = 9` bit và bộ cộng kiểm tra biên 9-bit
- Với không gian địa chỉ 8-bit (`0..255`) và `LEN` 8-bit, phép cộng `SRC + LEN` trong 8-bit sẽ bị tràn vòng (wrap-around). Việc chuẩn hóa phép kiểm tra biên 9-bit trong `dmac_cfg_check.v` và bộ đếm `9-bit` trong `datapath.v` giúp loại bỏ hoàn toàn lỗi tràn số học ở vùng biên địa chỉ cao.

## 3. Hệ quả

- **Tích cực:** Ranh giới giữa 5 thành viên tách bạch hoàn toàn; các khối có thể viết unit test độc lập trước khi ghép vào `DMAC.v`; hỗ trợ tự nhiên cả bộ nhớ nhanh (0-wait) lẫn bộ nhớ chậm nhiều chu kỳ.
- **Đánh đổi chấp nhận được:** Kiến trúc Flow-Through cần tối thiểu 2 chu kỳ giao dịch bus cho mỗi word (1 Read + 1 Write), chậm hơn kiến trúc Fly-by chuyên dụng có kênh I/O riêng, nhưng phù hợp tuyệt đối với bài toán Memory-to-Memory trên bus bộ nhớ dùng chung.
