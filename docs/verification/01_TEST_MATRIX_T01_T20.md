# Kế hoạch Kiểm chứng Tự động & Ma trận Kiểm thử (`T01..T20`)

Tài liệu này quy định tiêu chuẩn kiểm chứng chức năng cho toàn bộ hệ thống DMAC. Mọi kịch bản kiểm thử phải tự động chấm điểm (**Self-Checking**) bằng Scoreboard và Monitors; không chấp nhận việc chỉ nhìn dạng sóng bằng mắt thường để kết luận `PASS`.

---

## 1. Bảy Bất biến Phần cứng Bắt buộc (Mandatory Protocol Invariants)

Khối `tb/checkers/dmac_monitors.v` chạy nền ở mọi cạnh lên `posedge clk` trong tất cả các bài test để giám sát 7 bất biến sau. Vi phạm bất kỳ điều nào phải gọi `$fatal(1, ...)` ngay lập tức:

1. **INV-01 (Quyền truy cập Bus):** DMAC chỉ được kích hoạt `mem_rd_n == 0` hoặc `mem_wr_n == 0` khi đang được cấp quyền sở hữu bus (`hlda == 1 && bus_oe == 1`).
2. **INV-02 (Độc quyền chủ Bus):** Tại mọi chu kỳ clock, tối đa chỉ có một chủ bus (`CPU` hoặc `DMAC`) được cấp quyền truy cập vào `sync_ram_wait`.
3. **INV-03 (Ổn định trong Wait-State):** Khi yêu cầu đọc/ghi đang bị stall (`(!mem_rd_n || !mem_wr_n) && !mem_ready`), loại giao dịch, `mem_addr` và `mem_wdata` phải giữ nguyên ở chu kỳ kế tiếp (trừ khi hủy do `rst_n == 0` hoặc timeout).
4. **INV-04 (Bảo toàn cặp Read-Write & Bộ đếm):** Mỗi giao dịch đọc hoàn tất sinh ra đúng một giao dịch ghi tương ứng (trừ khi bị hủy giữa chừng); bộ đếm word chỉ tăng đúng `+1` tại cạnh hoàn tất pha ghi.
5. **INV-05 (Bảo vệ không gian nhớ ngoài đích):** Với mọi tác vụ hợp lệ, không được phép có bất kỳ giao dịch ghi nào chạm vào địa chỉ nằm ngoài đoạn `[DST, DST + LEN - 1]`.
6. **INV-06 (Tính xác định của Trạng thái kết thúc):** `STATUS.DONE` chỉ bật lên `1` sau đúng `LEN` lần ghi RAM hoàn tất (hoặc `0` lần ghi đối với no-op `LEN = 0`); `DONE` và `ERROR` không bao giờ đồng thời bằng `1`.
7. **INV-07 (Không ghi muộn — Zero Late-Commit):** Kể từ cạnh clock sau khi `rst_n == 0` hoặc sau khi phát xung `BUS_TIMEOUT`/`MEM_TIMEOUT`, không được có bất kỳ giao dịch ghi nào commit vào RAM cho tới khi CPU khởi động tác vụ mới.

---

## 2. Ma trận 20 Kịch bản Kiểm thử Bắt buộc (`T01..T20`)

Mỗi ca kiểm thử được gán cho một thành viên viết kiểm thử đơn vị (Unit Test) và được tích hợp vào bộ hồi quy cấp hệ thống của `M5 (Quang Huy)`:

| Mã Test | Mô tả kịch bản kiểm thử | Kết quả kỳ vọng (Expected Behavior) | Chủ Unit Test | Tích hợp Top |
|---|---|---|---|---|
| **T01** | Reset ban đầu & đọc toàn bộ CSR `0x0..0xF` | Toàn bộ CSR đọc bằng `0x00`; `hreq=0`, `irq=0`, không có giao dịch RAM | M2 (Dương) | M5 (Huy) |
| **T02** | Khởi chạy `LEN = 0` ở cả Burst và Cycle Stealing | `DONE=1`, `BUSY=0`, `ERROR=0`, không nâng `hreq`, `0` read / `0` write | M2 (Dương) | M5 (Huy) |
| **T03** | Sao chép tối thiểu `LEN = 1` (`SRC=0x10`, `DST=0x80`) | Đúng `1` read, `1` write; RAM đích khớp, 255 byte còn lại giữ nguyên | M4 (Mạnh) | M5 (Huy) |
| **T04** | Sao chép khối nhỏ `LEN = 5` (`SRC=0x10`, `DST=0x30`) | Đúng `5` read, `5` write; Scoreboard 256-byte khớp 100% | M4 (Mạnh) | M5 (Huy) |
| **T05** | Sao chép khối tối đa chạm biên (`SRC=0`, `DST=128`, `LEN=128`) | Truyền đúng 128 byte tới sát địa chỉ `255`, không báo lỗi tràn giả | M4 (Mạnh) | M5 (Huy) |
| **T06** | Cấu hình vượt biên 9-bit (`SRC=250, LEN=10` và `DST=200, LEN=60`) | Từ chối ngay: `ERROR=1`, `ERROR_CODE=1 (RANGE)`, không nâng `hreq`, RAM nguyên vẹn | M2 (Dương) | M5 (Huy) |
| **T07** | Vùng nguồn và đích chồng lấn (`SRC=DST`, giao đầu, giao đuôi) | Từ chối ngay: `ERROR=1`, `ERROR_CODE=2 (OVERLAP)`, không sửa RAM | M2 (Dương) | M5 (Huy) |
| **T08** | Kiểm thử mẫu dữ liệu đặc biệt (`0x00`, `0xFF`, `0xAA`, `0x55`, theo địa chỉ) | Không kẹt bit hoặc đảo bit trên đường `RegT` và `dmac_mem_adapter` | M1 (Thúy) | M5 (Huy) |
| **T09** | Bộ nhớ trễ pha Đọc (`Read Stall = 1, 2, 7` chu kỳ) | Địa chỉ đọc giữ ổn định, `RegT` chốt đúng byte mới, không tăng đếm sớm | M1 & M4 | M5 (Huy) |
| **T10** | Bộ nhớ trễ pha Ghi (`Write Stall = 1, 2, 7` chu kỳ) | Địa chỉ/dữ liệu ghi giữ ổn định, RAM chỉ commit đúng `1` lần mỗi word | M1 & M4 | M5 (Huy) |
| **T11** | Độ trễ RAM ngẫu nhiên tái lập theo Seed | Đúng toàn bộ dữ liệu và số lần commit trên 20 seed cố định | M5 (Huy) | M5 (Huy) |
| **T12** | Trọng tài cấp `hlda` trễ nhiều chu kỳ do CPU đang bận | DMAC chờ kiên nhẫn, tuyệt đối không phát lệnh RAM trước khi `hlda == 1` | M3 (Hiếu) | M5 (Huy) |
| **T13** | Trọng tài giữ `hlda = 0` vượt ngưỡng `TIMEOUT_CYCLES` | Hạ `hreq=0`, `BUSY=0`, `ERROR=1`, `ERROR_CODE=3 (BUS_TIMEOUT)`, `0` RAM write | M3 (Hiếu) | M5 (Huy) |
| **T14** | RAM giữ `mem_ready = 0` sát ngưỡng (`N-1`) và chạm ngưỡng (`N`) | `N-1` chu kỳ vẫn thành công; `N` chu kỳ báo `ERROR_CODE=4 (MEM_TIMEOUT)`, không ghi muộn | M4 (Mạnh) | M5 (Huy) |
| **T15** | Kích hoạt `rst_n = 0` giữa lúc đang Read-wait, Write-wait và Yield-bus | Hủy sạch giao dịch treo, không phát sinh late-commit, khởi chạy lại tác vụ mới bình thường | M4 (Mạnh) | M5 (Huy) |
| **T16** | CPU ghi đè `SRC/DST/LEN/MODE` và `COMMAND.START` khi `BUSY == 1` | Mọi lệnh ghi bị bỏ qua; tác vụ hiện tại về đích đúng theo cấu hình ban đầu | M2 (Dương) | M5 (Huy) |
| **T17** | Chạy 2 tác vụ liên tiếp có `SRC/DST/LEN/MODE` hoàn toàn khác nhau | Tác vụ thứ 2 không bị dính bộ đếm cũ, địa chỉ cũ hay cờ `DONE` cũ | M5 (Huy) | M5 (Huy) |
| **T18** | Kiểm thử đường `IRQ`, mặt nạ `IRQ_ENABLE`, xóa `W1C` & trùng cạnh `W1C` | `irq` bật/tắt đúng mặt nạ; khi sự kiện mới trùng cạnh `W1C`, cờ trạng thái vẫn giữ mức `1` | M2 (Dương) | M5 (Huy) |
| **T19** | Đối chiếu Burst vs Cycle Stealing khi CPU liên tục phát yêu cầu Bus | Hai mode ra kết quả RAM giống hệt nhau; Cycle Stealing xen kẽ lượt CPU sau mỗi word | M3 (Hiếu) | M5 (Huy) |
| **T20** | Ghi/đọc các địa chỉ CSR Reserved (`0x2`, `0x5`, `0xA..0xF`) & bit dự phòng | Các ô/bit dự phòng luôn đọc ra `0`, thao tác ghi không gây tác dụng phụ | M2 (Dương) | M5 (Huy) |

---

## 3. Tiêu chuẩn Nghiệm thu Cấp Hệ thống (Regression Gate)

1. Toàn bộ `T01..T20` thực thi tự động qua `pwsh ./scripts/run_regression.ps1`, mỗi test có bộ hẹn giờ bảo vệ (**Watchdog**) chống treo vòng lặp vô hạn.
2. Random regression chạy tối thiểu **20 seed cố định** (ghi rõ danh sách seed trong log để bất kỳ máy nào cũng tái lập đúng 100% chuỗi kích thích).
3. Mọi lỗi từ Scoreboard hoặc Monitor phải làm tiến trình mô phỏng trả về **exit code khác `0`** để script tổng hợp đánh dấu `FAIL` chính xác.
4. Kết quả mỗi đợt chạy lưu tự động tại `results/regression/regression_summary.csv` kèm thông tin commit Git, phiên bản `iverilog` và thời gian chạy.
