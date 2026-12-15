# Từ điển Thuật ngữ & Quy ước Tín hiệu (GLOSSARY)

Tài liệu này định nghĩa thống nhất các thuật ngữ kỹ thuật dùng chung trong mã nguồn Verilog, comment, testbench và báo cáo 6 chương của Nhóm 8. Mọi thành viên và AI sử dụng đúng các thuật ngữ dưới đây, tránh tự đặt từ đồng nghĩa gây nhầm lẫn.

## 1. Thuật ngữ Kiến trúc & Dữ liệu

| Thuật ngữ chuẩn | Tên trong RTL / Báo cáo | Định nghĩa chính xác trong phạm vi dự án | Thuật ngữ tránh dùng lẫn |
|---|---|---|---|
| **Word (Đơn vị truyền)** | `word`, `DATA_WIDTH = 8` | Đơn vị dữ liệu của một chu trình đọc-ghi DMA. Trong cấu hình chuẩn của dự án, `1 word = 8 bit = 1 byte`, địa chỉ tăng `+1` sau mỗi word hoàn tất. | Không mặc định `word = 32-bit` trừ khi xét mục mở rộng tham số hóa. |
| **Flow-Through DMA** | Kiến trúc truyền qua đệm (`RegT`) | Kiến trúc DMAC thực hiện 2 pha tách biệt trên bus dùng chung: Pha 1 đọc dữ liệu từ nguồn vào thanh ghi đệm nội bộ `RegT`; Pha 2 xuất dữ liệu từ `RegT` ghi sang địa chỉ đích. | Không nhầm với *Fly-by (Single-cycle)* truyền trực tiếp nguồn-đích trong 1 chu kỳ bus. |
| **Programmed I/O / CPU Copy** | `PIO` / `C0 Model` | Phương pháp đối chứng trong đó CPU trực tiếp thực hiện vòng lặp đọc dữ liệu từ nguồn vào thanh ghi CPU rồi ghi ra đích, tiêu tốn chu kỳ xử lý của CPU. | — |
| **Burst Mode** | `cfg_mode = 1'b0` | Chế độ DMAC xin quyền bus một lần, giữ `hreq = 1` liên tục để truyền hết toàn bộ `LEN` word của tác vụ rồi mới trả bus cho CPU. | *Block Transfer Mode* (chỉ ghi chú mở ngoặc khi giới thiệu lý thuyết Chương 2). |
| **Cycle Stealing Mode** | `cfg_mode = 1'b1` | Chế độ DMAC xin bus, truyền trọn vẹn đúng **1 word** (1 pha đọc + 1 pha ghi hoàn tất), sau đó hạ `hreq = 0` trả bus cho CPU rồi mới xin lại cho word kế tiếp. | Không nhả bus ở giữa pha đọc và pha ghi của cùng một word. |
| **Transparent Mode** | Chế độ trong suốt *(chỉ phân tích lý thuyết)* | Chế độ DMAC chỉ truyền khi phát hiện CPU không sử dụng bus. Nêu trong bảng so sánh lý thuyết Chương 2, không nằm trong 2 mode thực thi phần cứng. | — |

## 2. Thuật ngữ Trạng thái, Bắt tay & Quyền Bus

| Thuật ngữ chuẩn | Tín hiệu chuẩn | Định nghĩa chính xác trong phạm vi dự án | Lưu ý thiết kế quan trọng |
|---|---|---|---|
| **Task Start** | `task_start_pulse` | Xung 1 chu kỳ clock phát ra từ khối CSR khi CPU ghi `COMMAND.START = 1` lúc DMAC rảnh và cấu hình hợp lệ (`LEN > 0`, không lỗi biên/chồng lấn). | Chỉ xuất hiện 1 lần ở đầu tác vụ để nạp `RegA`, `RegB`, xóa `Cnt_i`. |
| **Task Active / Busy** | `task_active` / `busy` | Trạng thái mức cao xuyên suốt từ lúc tác vụ bắt đầu tới khi truyền đủ `LEN` word, gặp lỗi timeout hoặc bị reset. | Vẫn giữ mức `1` ngay cả trong khoảng thời gian DMAC tạm nhường bus ở Cycle Stealing. |
| **Bus Ownership / Granted** | `bus_granted` | Trạng thái mức cao khi DMAC đã phát `hreq = 1` và nhận được `hlda = 1` từ Trọng tài Bus (`bus_arbiter`). | DMAC chỉ được phép kích hoạt `mem_rd_n` / `mem_wr_n` khi `bus_granted == 1`. |
| **Wait-State (Stall)** | `req_valid && !resp_ready` | Chu kỳ clock mà DMAC đã đặt yêu cầu đọc/ghi hợp lệ nhưng bộ nhớ RAM chưa sẵn sàng hoàn tất (`resp_ready = 0`). | Phải giữ nguyên `req_write`, `req_addr`, `req_wdata` và không tăng `Cnt_i`. |
| **Commit Edge (Accept Edge)** | `posedge clk` khi `req_valid && resp_ready` | Cạnh lên duy nhất xác nhận một giao dịch đọc hoặc ghi hoàn tất. Đọc: chốt `resp_rdata` vào `RegT`. Ghi: RAM lưu dữ liệu, DMAC tăng `RegA`, `RegB`, `Cnt_i`. | Không đếm số lần giao dịch bằng số lần chuyển mức của dây `mem_wr_n`. |
| **Sticky Status & W1C** | `STATUS.DONE`, `STATUS.ERROR` | Cờ trạng thái tự giữ mức `1` sau khi sự kiện kết thúc/lỗi xảy ra cho tới khi CPU chủ động ghi bit `1` vào vị trí tương ứng (*Write-1-to-Clear*) hoặc reset. | Nếu sự kiện phần cứng mới trùng cạnh clock với lệnh ghi `W1C`, ưu tiên giữ cờ mức `1`. |
| **Late Commit** | Ghi muộn sau hủy *(Lỗi cấm kỵ)* | Hiện tượng giao dịch treo của bộ nhớ vẫn ghi vào RAM sau khi DMAC đã hủy `req_valid` do reset hoặc timeout. | Mô hình RAM và adapter bắt buộc hủy yêu cầu treo ngay khi `req_valid` hạ về `0`. |
| **CPU Bus-Stall** | `cpu_stall_cycles` | Số chu kỳ clock mà mô hình CPU có yêu cầu truy cập RAM đang chờ nhưng chưa được cấp bus vì DMAC đang nắm quyền sở hữu bus. | Tách riêng với độ trễ nội tại của bản thân RAM (`RAM_LATENCY`). |

## 3. Quy ước Đặt tên Tín hiệu Verilog

- **Clock & Reset:** Thống nhất dùng `clk` (cạnh lên `posedge clk`) và `rst_n` (tích cực mức thấp).
- **Hậu tố mức tích cực thấp:** Mọi tín hiệu active-low bắt buộc kết thúc bằng `_n` (`rst_n`, `cs_n`, `ior_n`, `iow_n`, `mem_rd_n`, `mem_wr_n`).
- **Tín hiệu nội bộ:** Mọi tín hiệu trạng thái, xung điều khiển và bắt tay nội bộ (`req_valid`, `resp_ready`, `bus_granted`, `task_start_pulse`, `word_done_pulse`, `irq`) đều tích cực mức cao (`1'b1`).
