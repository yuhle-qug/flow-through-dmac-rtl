# Đặc tả 03: Giao thức Bắt tay Bộ nhớ (Wait-State) & Phân xử Quyền Bus

Tài liệu này định nghĩa chính xác quy ước thời gian theo cạnh xung nhịp cho hai giao diện động quan trọng nhất của bộ DMAC: **(1) Giao diện truy cập RAM chịu độ trễ** và **(2) Giao diện phân xử quyền sở hữu Bus với CPU**.

---

## 1. Giao thức Yêu cầu / Phản hồi Bộ nhớ Nội bộ (`req_valid` / `resp_ready`)

Lõi `core` giao tiếp với `dmac_mem_adapter` qua 6 tín hiệu đơn hướng rõ ràng:
- Từ Core phát ra: `req_valid`, `req_write` (`0` = Read, `1` = Write), `req_addr[7:0]`, `req_wdata[7:0]`.
- Từ Adapter/RAM trả về: `resp_ready`, `resp_rdata[7:0]`.

### 1.1. Năm quy tắc bất biến của một giao dịch bộ nhớ
1. **Điều kiện hoàn tất (Commit / Accept Edge):** Giao dịch chỉ hoàn tất tại cạnh lên `posedge clk` mà tại đó `req_valid == 1'b1 && resp_ready == 1'b1`.
2. **Tính ổn định trong lúc chờ (Stall Stability):** Nếu tại một cạnh lên `req_valid == 1'b1 && resp_ready == 1'b0` (chu kỳ wait-state), Core bắt buộc **giữ nguyên không đổi** `req_valid`, `req_write`, `req_addr` và `req_wdata` sang chu kỳ kế tiếp (trừ trường hợp hủy khẩn cấp do `rst_n == 0` hoặc đạt ngưỡng `MEM_TIMEOUT`).
3. **Quy ước Pha Đọc (Read Phase, `req_write == 0`):**
   - Khi RAM sẵn sàng hoàn tất giao dịch đọc, `resp_rdata` đã mang dữ liệu hợp lệ của ô nhớ `req_addr` trước cạnh lên hoàn tất.
   - Tại cạnh lên `req_valid && !req_write && resp_ready`, Datapath bật `latch_rdata` chốt `resp_rdata` vào thanh ghi đệm `RegT`, đồng thời FSM chuyển sang pha ghi.
4. **Quy ước Pha Ghi (Write Phase, `req_write == 1`):**
   - `req_wdata` nối trực tiếp từ ngõ ra của `RegT`.
   - RAM chỉ ghi dữ liệu vào mảng nhớ **đúng một lần** tại cạnh lên `req_valid && req_write && resp_ready`. Việc giữ `req_valid = 1` trong nhiều chu kỳ stall (`resp_ready = 0`) không được gây ghi vào RAM.
   - Đúng tại cạnh lên hoàn tất pha ghi, Datapath bật `commit_word` để tăng `RegA <= RegA + 1`, `RegB <= RegB + 1`, `Cnt_i <= Cnt_i + 1`.
5. **Tối đa 1 giao dịch tại một thời điểm:** Không bao giờ phát chồng pha đọc và pha ghi trên cùng một chu kỳ clock.

### 1.2. Giản đồ xung minh họa 1 Word có Wait-State

```text
clk        : _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
              C0  C1  C2  C3  C4  C5
req_valid  : ___/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_
req_write  : ___________/‾‾‾‾‾‾‾‾‾‾‾\_  (C1..C2: Read; C3..C5: Write)
req_addr   : ===< SRC  ><   DST    >==
resp_ready : _______/‾\_________/‾\___  (C1: Read stall; C2: Read accept!
                                         C3,C4: Write stall; C5: Write accept!)
RegT       : ===========< DATA[SRC] >=  (Chốt tại cạnh lên C2)
Cnt_i      : ===<  k                   >< k+1 > (Chỉ tăng tại cạnh lên C5)
```

---

## 2. Giao thức Xin / Cấp / Nhả Quyền Bus (`hreq` / `hlda`)

Khối `dma_bus_interface` điều phối quyền làm chủ Bus thông qua `hreq` (Hold Request gửi tới Arbiter) và `hlda` (Hold Acknowledge do Arbiter cấp).

### 2.1. Quy tắc bắt tay Bus chuẩn
1. **Xin quyền:** Khi có tác vụ đang hoạt động (`task_active == 1`) và `dreq == 1`, khối giao diện nâng `hreq = 1`.
2. **Nhận quyền:** Trọng tài `bus_arbiter` chờ CPU hoàn tất giao dịch đang dở (nếu có), sau đó cấp `hlda = 1`. DMAC chỉ coi là đang sở hữu bus (`bus_granted = 1`) khi ở trạng thái đã nhận grant (`hreq && hlda`), đồng thời xuất `dack = 1`.
3. **Không thu hồi quyền giữa giao dịch (Non-Preemptive Grant):** Trọng tài giữ `hlda = 1` liên tục chừng nào DMAC còn giữ `hreq = 1`. Mọi chu kỳ wait-state của RAM diễn ra trong khi DMAC vẫn giữ nguyên quyền chủ bus.
4. **Trả quyền và bắt tay khép vòng:** Khi cần trả bus, DMAC hạ `hreq = 0` (và ngừng phát mọi giao dịch RAM ngay lập tức). Trước khi bắt đầu một chu trình xin bus mới, FSM bắt buộc **chờ quan sát `hlda == 0`** để hoàn tất khép vòng bắt tay 4 pha.

### 2.2. Sự khác biệt hành vi giữa hai Chế độ (`MODE[0]`)
- **Burst Mode (`cfg_mode == 1'b0`):**
  - Xin bus một lần ở đầu tác vụ, giữ `hreq = 1` xuyên suốt toàn bộ `LEN` word (`LEN` cặp Read-Write liên tiếp).
  - Chỉ hạ `hreq = 0` khi word cuối cùng đã ghi xong (`core_done_pulse`), hoặc khi gặp lỗi `MEM_TIMEOUT` / `rst_n`.
- **Cycle Stealing Mode (`cfg_mode == 1'b1`):**
  - Mỗi lần nhận `bus_granted`, Core thực hiện trọn vẹn **1 word** (1 Read hoàn tất + 1 Write hoàn tất).
  - Nếu vẫn còn word chưa truyền (`more_words == 1`), Core phát `word_done_pulse` và chuyển sang trạng thái tạm dừng `S_YIELD_BUS`; `dma_bus_interface` hạ `hreq = 0`, đợi `hlda == 0`, rồi mới nâng lại `hreq = 1` cho word tiếp theo.
  - Trong suốt quá trình nhả bus, `task_active` và `STATUS.BUSY` vẫn giữ mức `1`; các thanh ghi `RegA`, `RegB`, `Cnt_i` bảo toàn tuyệt đối giá trị hiện tại.
  - Nếu word vừa ghi là word cuối cùng của tác vụ (`last_word == 1`), kết thúc thẳng sang `DONE` và trả bus luôn (không xin bus thêm lần thừa).

### 2.3. Chính sách Trọng tài Bus (`bus_arbiter`)
- Khi rảnh, ưu tiên mặc định: nếu chỉ một master yêu cầu thì cấp ngay ở cạnh kế tiếp.
- **Chống đói CPU trong Cycle Stealing (Fairness Policy):** Khi DMAC vừa hạ `hreq = 0` trả bus sau 1 word mà CPU đang có yêu cầu chờ (`cpu_req == 1`), Arbiter hạ `hlda = 0` và **cấp quyền cho CPU thực hiện ít nhất 1 giao dịch hoàn tất** trước khi xét cấp lại `hlda = 1` cho lần xin tiếp theo của DMAC.

---

## 3. Quy tắc Đếm Timeout (`BUS_TIMEOUT` và `MEM_TIMEOUT`)

Cả hai bộ đếm timeout đều tuân thủ cùng một quy luật xác định tại cạnh lên `posedge clk`:
1. **Xóa bộ đếm (`timer <= 0`):** Khi chưa ở trạng thái chờ, hoặc ngay tại cạnh nhận được phản hồi hợp lệ (`hlda == 1` đối với chờ bus; `resp_ready == 1` đối với chờ bộ nhớ).
2. **Ưu tiên phản hồi đúng hạn ở ranh giới ngưỡng:** Tại mỗi cạnh `posedge clk` đang chờ, kiểm tra tín hiệu phản hồi **trước**; nếu phản hồi đã bằng `1` ở cạnh đó thì giao dịch được chấp nhận bình thường (không báo lỗi).
3. **Phát xung lỗi khi chạm ngưỡng:** Chỉ khi phản hồi vẫn bằng `0` và số chu kỳ chờ liên tiếp chạm `TIMEOUT_CYCLES` (ví dụ chờ đủ `64` cạnh lên đều không nhận được phản hồi), bộ đếm phát xung lỗi 1 chu kỳ (`bus_timeout_pulse` ứng với `ERROR_CODE = 3`, hoặc `mem_timeout_pulse` ứng với `ERROR_CODE = 4`) và đưa FSM về trạng thái rảnh an toàn.
