# Chương 4. Thiết kế Chi tiết Vi kiến trúc Phần Lõi DMAC *(Bản thảo M4)*

> **Phụ trách:** Lê Tất Đức Mạnh (`M4`) — Nhóm 8
> **Trạng thái tài liệu:** Bản thảo. Mọi giản đồ xung và số chu kỳ trong chương được trích từ mô phỏng thật bằng Icarus Verilog 12.0 trên mã RTL tại `main@332f02a` (M4), ghép với `dmac_mem_adapter`/`sync_ram_wait` của M1 (`2bb2099`) và `dma_bus_interface` của M3 (`6ba388a`). Mô hình trọng tài dùng để đo trong chương này là mô hình đơn giản: `hlda` đi theo `hreq` trễ đúng 1 chu kỳ, không có CPU tranh chấp. Số liệu có tranh chấp bus được trình bày ở Chương 5 và Chương 6.

---

## 4.1. Kiến trúc phân cấp RTL toàn hệ thống

Bộ DMAC của Nhóm 8 được tổ chức thành năm phân hệ, ghép tại module cấp cao `DMAC.v`. Mỗi phân hệ có một chủ sở hữu và một hợp đồng cổng tín hiệu cố định (`docs/spec/04_MODULE_INTERFACES.md`), nhờ đó các phân hệ được thiết kế và kiểm thử độc lập trước khi tích hợp.

```mermaid
flowchart LR
    CPU["CPU<br/>(cs_n, ior_n, iow_n, ain, dbin)"]
    ARB["Trọng tài Bus<br/>(bus_arbiter)"]
    RAM["RAM dùng chung<br/>(sync_ram_wait)"]

    subgraph DMAC["DMAC.v"]
        CSR["Ctrl_reg_file<br/>+ dmac_cfg_check<br/>(M2)"]
        BIF["dma_bus_interface<br/>(M3)"]
        subgraph CORE["core.v (M4)"]
            CTRL["Controller<br/>(FSM)"]
            DP["datapath<br/>(RegA, RegB, RegT, Cnt_i)"]
        end
        ADP["dmac_mem_adapter<br/>(M1)"]
    end

    CPU <--> CSR
    CSR -- "cfg_src/dst/len/mode<br/>task_start_pulse" --> CORE
    CSR -- "task_start_pulse, cfg_mode" --> BIF
    BIF -- "bus_granted<br/>bus_timeout_pulse" --> CORE
    CORE -- "word_done / core_done<br/>mem_timeout" --> BIF
    CORE -- "core_done → hw_done<br/>mem_timeout → hw_err (mã 4)" --> CSR
    BIF -- "hreq" --> ARB
    ARB -- "hlda" --> BIF
    CORE -- "req_valid, req_write<br/>req_addr, req_wdata" --> ADP
    ADP -- "resp_ready, resp_rdata" --> CORE
    ADP -- "mem_rd_n, mem_wr_n<br/>mem_addr, mem_wdata" --> ARB
    ARB <--> RAM
```

*Hình 4.1. Sơ đồ phân cấp RTL và các luồng tín hiệu chính giữa năm phân hệ.*

| Phân hệ | Module | Vai trò | Phụ trách |
|---|---|---|---|
| Thanh ghi cấu hình & trạng thái | `Ctrl_reg_file`, `dmac_cfg_check` | Giao tiếp CPU, kiểm tra hợp lệ `SRC/DST/LEN`, phát `task_start_pulse`, giữ cờ `DONE/ERROR`, `IRQ` | M2 |
| Quyền sở hữu bus | `dma_bus_interface` | Bắt tay `hreq/hlda`, phân biệt Burst và Cycle Stealing, phát `bus_granted`, `BUS_TIMEOUT` | M3 |
| **Lõi Flow-Through** | **`core` = `Controller` + `datapath`** | **Điều khiển từng cặp Đọc–Ghi, chịu wait-state, bảo toàn ngữ cảnh, `MEM_TIMEOUT`** | **M4** |
| Giao tiếp bộ nhớ | `dmac_mem_adapter` | Chuyển handshake nội bộ thành tín hiệu bus tích cực thấp, khóa theo `bus_granted` | M1 |
| Tích hợp | `DMAC.v` | Nối dây, gộp tín hiệu kết thúc/lỗi về CSR | M5 |

Hai nguyên tắc phân tách trách nhiệm chi phối toàn bộ thiết kế lõi:

1. **Ngữ cảnh tác vụ tách khỏi quyền nắm bus.** Lõi chỉ biết "đang được phép phát giao dịch" (`bus_granted`), không trực tiếp điều khiển `hreq`. Việc xin, giữ và trả bus thuộc về `dma_bus_interface`. Nhờ vậy, khi nhường bus ở Cycle Stealing, lõi không mất bất kỳ thông tin nào về tác vụ.
2. **Lõi không biết chi tiết điện của bus.** Lõi giao tiếp qua bộ tín hiệu nội bộ tích cực mức cao `req_valid/resp_ready`. Việc đổi sang `mem_rd_n/mem_wr_n` tích cực mức thấp và chặn giao dịch khi không có bus được dồn vào `dmac_mem_adapter`.

Ở cấp `DMAC.v`, các xung của lõi được nối như sau: `hw_done_pulse = core_done_pulse`; `hw_err_pulse = bus_timeout_pulse | mem_timeout_pulse`, với mã lỗi `3` (BUS_TIMEOUT) được ưu tiên hơn `4` (MEM_TIMEOUT); `core_abort_pulse` của `dma_bus_interface` được nối với `mem_timeout_pulse`.

---

## 4.2. Thiết kế đường dữ liệu (`datapath.v`)

### 4.2.1. Cấu trúc

Kiến trúc Flow-Through chuyển mỗi word qua hai pha bus riêng biệt: pha 1 đọc từ địa chỉ nguồn vào thanh ghi đệm nội bộ, pha 2 ghi từ thanh ghi đệm ra địa chỉ đích. Đường dữ liệu do đó gồm bốn thanh ghi và hai bộ so sánh:

```mermaid
flowchart LR
    SRC["cfg_src"] --> MA{{"MUX<br/>load_init"}}
    MA --> RA["RegA (8 bit)<br/>regn"]
    RA -- "+1" --> MA
    DST["cfg_dst"] --> MB{{"MUX<br/>load_init"}}
    MB --> RB["RegB (8 bit)<br/>regn"]
    RB -- "+1" --> MB
    RD["resp_rdata"] --> RT["RegT (8 bit)<br/>regn<br/>en = latch_rdata<br/>clr = load_init"]
    CI["Cnt_i (9 bit)<br/>counter_n<br/>load = load_init (d = 0)<br/>en = commit_word"]
    LEN["cfg_len (8 bit)"] --> EXT["mở rộng 0<br/>lên 9 bit"]
    CI --> CMP1["words_done < len_ext<br/>→ more_words"]
    EXT --> CMP1
    CI --> CMP2["words_done + 1 == len_ext<br/>→ last_word"]
    EXT --> CMP2
    RA -- "curr_src_addr" --> OUT["req_addr = req_write ? RegB : RegA<br/>req_wdata = RegT"]
    RB -- "curr_dst_addr" --> OUT
    RT -- "buf_wdata" --> OUT
```

*Hình 4.2. Đường dữ liệu Flow-Through. RegA, RegB nạp chung một tín hiệu cho phép `load_init | commit_word`.*

| Thanh ghi | Độ rộng | Khối cơ sở (M1) | Nạp khi | Giá trị nạp | Ngõ ra |
|---|---|---|---|---|---|
| `RegA` | `ADDR_WIDTH = 8` | `regn` | `load_init` / `commit_word` | `cfg_src` / `RegA + 1` | `curr_src_addr` |
| `RegB` | `ADDR_WIDTH = 8` | `regn` | `load_init` / `commit_word` | `cfg_dst` / `RegB + 1` | `curr_dst_addr` |
| `RegT` | `DATA_WIDTH = 8` | `regn` (`clr` ưu tiên hơn `en`) | `latch_rdata` (xóa khi `load_init`) | `resp_rdata` | `buf_wdata` → `req_wdata` |
| `Cnt_i` | `COUNT_WIDTH = 9` | `counter_n` (`load` ưu tiên hơn `en`) | `load_init` / `commit_word` | `0` / `Cnt_i + 1` | `words_done` |

Ba tín hiệu điều khiển của đường dữ liệu đều do `Controller` phát và có thứ tự ưu tiên xác định: `rst_n` (bất đồng bộ) > `load_init` > `commit_word`/`latch_rdata` > giữ nguyên. Thứ tự này được hiện thực bằng chính quy tắc ưu tiên của `regn` (`clr > en`) và `counter_n` (`load > en`), không cần thêm logic chọn.

### 4.2.2. Vì sao `Cnt_i` rộng 9 bit

`LEN` là số 8 bit nên có thể bằng `255`, trong khi tổng `SRC + LEN` cần 9 bit để kiểm tra biên (đã kiểm tra ở `dmac_cfg_check`). Nếu `Cnt_i` chỉ có 8 bit, phép so sánh `words_done + 1 == LEN` khi `words_done = 255` sẽ tràn về `0`. Với 9 bit, `words_done` đếm an toàn tới `256`, và hai bộ so sánh dùng `cfg_len` được mở rộng 0 lên 9 bit:

```verilog
wire [COUNT_WIDTH-1:0] len_ext = {{(COUNT_WIDTH-LEN_WIDTH){1'b0}}, cfg_len};
assign more_words = (words_done < len_ext);            // còn word chưa truyền
assign last_word  = ((words_done + 1'b1) == len_ext);  // word đang ghi là word cuối
```

`last_word` được tính trước, trong lúc pha ghi của word cuối đang diễn ra, nên `Controller` có thể quyết định "kết thúc" hay "sang word kế" ngay tại cạnh commit mà không tốn thêm chu kỳ kiểm tra.

### 4.2.3. Nguyên tắc bảo toàn ngữ cảnh

Toàn bộ "ngữ cảnh" của một tác vụ đang dở dang nằm trong ba thanh ghi: `RegA` (word kế tiếp đọc ở đâu), `RegB` (ghi vào đâu) và `Cnt_i` (đã xong bao nhiêu word). Thiết kế bảo đảm:

- Ba thanh ghi này **chỉ thay đổi tại đúng hai loại cạnh clock**: cạnh có `load_init = 1` (một lần duy nhất ở đầu tác vụ) và cạnh hoàn tất pha ghi (`commit_word = 1`).
- Ở mọi chu kỳ khác (đang chờ RAM, đang chờ cấp bus, đang nhường bus cho CPU) cả hai tín hiệu đều bằng `0`, nên giá trị được giữ nguyên tuyệt đối.
- `load_init` chỉ có thể bật ở trạng thái `S_IDLE` (Mục 4.3). Khi lõi quay lại sau lần nhường bus, đường đi là `S_YIELD_BUS → S_WAIT_GRANT → S_READ_REQ`, không đi qua `S_IDLE`, nên ngữ cảnh không bao giờ bị nạp lại.

Tính chất này được kiểm chứng ở mức từng chu kỳ trong `tb/tests/tb_core_wait.v`: monitor so sánh giá trị `RegA/RegB/Cnt_i` ở mỗi cạnh với giá trị của cạnh trước, và báo lỗi nếu chúng đổi mà không có `load_init` hoặc `commit_word`.

---

## 4.3. Thiết kế máy trạng thái (`Controller.v`)

### 4.3.1. Sơ đồ trạng thái

`Controller` là một FSM 5 trạng thái, mã hóa nhị phân 3 bit, kèm bộ đếm `mem_to_cnt` rộng `$clog2(TIMEOUT_CYCLES) = 6` bit.

```mermaid
stateDiagram-v2
    [*] --> S_IDLE
    S_IDLE --> S_WAIT_GRANT : task_start_pulse<br/>[load_init = 1]
    S_WAIT_GRANT --> S_READ_REQ : bus_granted && more_words
    S_WAIT_GRANT --> S_IDLE : bus_granted && !more_words<br/>[core_done, phòng vệ LEN = 0]
    S_READ_REQ --> S_READ_REQ : !resp_ready<br/>[mem_to_cnt + 1]
    S_READ_REQ --> S_WRITE_REQ : resp_ready<br/>[latch_rdata]
    S_READ_REQ --> S_IDLE : stall chạm ngưỡng<br/>[mem_timeout_pulse]
    S_WRITE_REQ --> S_WRITE_REQ : !resp_ready<br/>[mem_to_cnt + 1]
    S_WRITE_REQ --> S_IDLE : resp_ready && last_word<br/>[commit_word, core_done]
    S_WRITE_REQ --> S_READ_REQ : resp_ready && !last_word && Burst<br/>[commit_word, word_done]
    S_WRITE_REQ --> S_YIELD_BUS : resp_ready && !last_word && Cycle Stealing<br/>[commit_word, word_done]
    S_WRITE_REQ --> S_IDLE : stall chạm ngưỡng<br/>[mem_timeout_pulse]
    S_YIELD_BUS --> S_WAIT_GRANT : !bus_granted
```

*Hình 4.3. Sơ đồ chuyển trạng thái. Ngoài ra, từ mọi trạng thái: `rst_n = 0` (bất đồng bộ) hoặc `bus_timeout_abort = 1` đều đưa FSM về `S_IDLE` và xóa `mem_to_cnt`.*

### 4.3.2. Bảng tín hiệu ra

Hai tín hiệu bắt tay `req_valid`, `req_write` chỉ phụ thuộc trạng thái (kiểu Moore), nên luôn ổn định suốt một chu kỳ và **không thể đổi trong lúc chờ RAM**. Các tín hiệu còn lại phụ thuộc thêm `resp_ready` hoặc `task_start_pulse` (kiểu Mealy), để phản ứng ngay trong chu kỳ giao dịch hoàn tất.

| Trạng thái | `req_valid` | `req_write` | `req_addr` | `load_init` | `latch_rdata` | `commit_word` | Xung kết quả |
|---|---|---|---|---|---|---|---|
| `S_IDLE` | 0 | 0 | — | `task_start_pulse` | 0 | 0 | — |
| `S_WAIT_GRANT` | 0 | 0 | — | 0 | 0 | 0 | `core_done` nếu được cấp bus mà `LEN = 0` |
| `S_READ_REQ` | **1** | 0 | `RegA` | 0 | `resp_ready` | 0 | `mem_timeout` nếu chạm ngưỡng |
| `S_WRITE_REQ` | **1** | **1** | `RegB` | 0 | 0 | `resp_ready` | `word_done` / `core_done` / `mem_timeout` |
| `S_YIELD_BUS` | 0 | 0 | — | 0 | 0 | 0 | — |

Biểu thức của các xung kết quả:

```verilog
assign word_done_pulse   = commit_word & ~last_word & ~bus_timeout_abort;
assign core_done_pulse   = ((commit_word & last_word) | zero_len_done) & ~bus_timeout_abort;
assign mem_timeout_pulse = in_req & ~resp_ready & (mem_to_cnt == TIMEOUT_CYCLES-1) & ~bus_timeout_abort;
```

### 4.3.3. Các quyết định thiết kế chính

1. **Xung kết quả là tổ hợp, không qua thanh ghi.** `word_done_pulse`, `core_done_pulse`, `mem_timeout_pulse` lên mức `1` ngay trong chu kỳ giao dịch hoàn tất (hoặc chu kỳ chạm ngưỡng). Nhờ đó `dma_bus_interface` của M3 chuyển trạng thái (ví dụ `GRANTED → YIELD_BUS`) **tại cùng cạnh clock** với `Controller` chuyển `S_WRITE_REQ → S_YIELD_BUS`. Nếu thanh ghi hóa các xung này, mỗi lần nhường bus sẽ chậm thêm 1 chu kỳ và hai FSM lệch pha nhau. Đường tổ hợp không tạo vòng lặp, vì `req_valid` chỉ phụ thuộc trạng thái.
2. **`latch_rdata` và `commit_word` phản ánh đúng sự kiện trên bus.** Hai tín hiệu này bằng đúng `trạng thái & resp_ready`, không bị chặn bởi bất kỳ điều kiện nào khác. Như vậy số lần `Cnt_i` tăng luôn bằng số lần RAM thực sự ghi, kể cả trong các tình huống hủy.
3. **`S_YIELD_BUS` chờ xác nhận nhả bus.** Sau word cuối của một lượt Cycle Stealing, lõi không quay ngay về `S_WAIT_GRANT` mà chờ thấy `bus_granted = 0`. Việc này bảo đảm lõi không hiểu nhầm lần cấp bus cũ là lần cấp mới, phù hợp với bắt tay 4 pha ở Chương 3.
4. **Hủy có ưu tiên cao nhất.** `bus_timeout_abort` (nối từ `bus_timeout_pulse` của M3) được kiểm tra trước mọi nhánh `case`. Các xung kết quả bị chặn trong chu kỳ hủy để CSR không nhận đồng thời "xong" và "lỗi".
5. **Phòng vệ `LEN = 0`.** Bình thường CSR không phát `task_start_pulse` khi `LEN = 0`. Nếu xảy ra, lõi vẫn không phát giao dịch nào: khi được cấp bus mà `more_words = 0`, lõi phát `core_done_pulse` và về `S_IDLE`.

---

## 4.4. Giao thức bộ nhớ chịu Wait-State

### 4.4.1. Phân vai giữa lõi và `dmac_mem_adapter`

Lõi và bộ nhớ trao đổi qua sáu tín hiệu: `req_valid`, `req_write`, `req_addr`, `req_wdata` (từ lõi) và `resp_ready`, `resp_rdata` (về lõi). `dmac_mem_adapter` (M1) là khối thuần tổ hợp:

```verilog
wire active_req = bus_granted & req_valid;
assign mem_rd_n   = ~(active_req & ~req_write);   // tích cực mức thấp
assign mem_wr_n   = ~(active_req &  req_write);
assign resp_ready = active_req & mem_ready;        // bỏ qua mem_ready khi không phải giao dịch của DMAC
```

Do adapter khóa giao dịch theo `bus_granted`, lõi **tự kiềm chế** không phát `req_valid` khi chưa có bus (`S_WAIT_GRANT`, `S_YIELD_BUS`), thay vì phụ thuộc vào việc adapter chặn. Nếu lõi phát `req_valid` khi không có bus, adapter vẫn chặn ở mức điện, nhưng bộ đếm `MEM_TIMEOUT` sẽ đếm cả thời gian CPU giữ bus và có thể báo lỗi oan. Đây chính là lỗi "không nhường bus" đã được cài thử khi kiểm chứng: lỗi này bị adapter che ở cấp hệ thống, chỉ unit test của lõi phát hiện được.

### 4.4.2. Hiện thực năm quy tắc bất biến

| Quy tắc (Đặc tả 03, Mục 1.1) | Cách hiện thực trong lõi |
|---|---|
| 1. Giao dịch chỉ hoàn tất tại cạnh có `req_valid && resp_ready` | `latch_rdata = in_read & resp_ready`, `commit_word = in_write & resp_ready`; trạng thái chỉ chuyển khi `resp_ready = 1` |
| 2. Giữ nguyên `req_valid/req_write/req_addr/req_wdata` khi stall | `req_valid`, `req_write` là hàm của trạng thái, mà trạng thái giữ nguyên khi `resp_ready = 0`; `req_addr` lấy từ `RegA/RegB`, `req_wdata` từ `RegT`, cả ba không có tín hiệu nạp trong lúc stall |
| 3. Pha đọc: chốt `resp_rdata` vào `RegT` tại cạnh hoàn tất | `RegT.en = latch_rdata`; FSM sang `S_WRITE_REQ` cùng cạnh |
| 4. Pha ghi: RAM ghi đúng một lần; tăng `RegA/RegB/Cnt_i` tại cạnh hoàn tất | `commit_word` bật đúng một chu kỳ; FSM rời `S_WRITE_REQ` ngay cạnh đó nên không thể commit lần hai |
| 5. Tối đa một giao dịch tại một thời điểm | `S_READ_REQ` và `S_WRITE_REQ` là hai trạng thái loại trừ nhau |

### 4.4.3. Bộ đếm `MEM_TIMEOUT`

Bộ đếm tuân theo quy tắc chung của Đặc tả 03, Mục 3:

- `mem_to_cnt` được xóa về `0` ở mọi trạng thái không chờ bộ nhớ, và tại cạnh có `resp_ready = 1`.
- Ở mỗi cạnh `req_valid && !resp_ready`, nếu `mem_to_cnt` chưa bằng `TIMEOUT_CYCLES − 1` thì tăng thêm 1.
- **Phản hồi được ưu tiên ở ranh giới:** điều kiện timeout `to_hit` chứa `~resp_ready`, nên ở chu kỳ mà RAM vừa kịp sẵn sàng, giao dịch luôn được chấp nhận.
- Nếu chu kỳ chờ thứ `TIMEOUT_CYCLES` vẫn có `resp_ready = 0`, lõi phát `mem_timeout_pulse` trong chu kỳ đó và về `S_IDLE` tại cạnh cuối chu kỳ, `req_valid` hạ ngay chu kỳ sau. Vì RAM chỉ ghi tại cạnh có `mem_ready = 1`, không có giao dịch ghi nào có thể hoàn tất muộn sau khi hủy (bất biến INV-07).

Trace mô phỏng tại ranh giới (`TIMEOUT_CYCLES = 64`, giữ RAM chưa sẵn sàng ở pha đọc, chu kỳ C5 là chu kỳ chờ đầu tiên):

| Chu kỳ | Stall 63 chu kỳ: `resp_ready` | `mem_to_cnt` | Kết quả | Stall 64 chu kỳ: `resp_ready` | `mem_to_cnt` | Kết quả |
|---|---|---|---|---|---|---|
| C66 | 0 | 61 | chờ | 0 | 61 | chờ |
| C67 | 0 | 62 | chờ | 0 | 62 | chờ |
| C68 | **1** | 63 | **đọc hoàn tất** → `S_WRITE_REQ` | **0** | 63 | **`mem_timeout_pulse = 1`** → `S_IDLE` |
| C69 | — | 0 | ghi, `core_done_pulse` | — | 0 | `req_valid = 0`, không ghi |

---

## 4.5. Giản đồ xung

**Quy ước đọc giản đồ.** Mỗi cột `Ck` là giá trị tín hiệu trong chu kỳ thứ `k`, tính từ chu kỳ có `task_start_pulse` (`C0`). Tín hiệu `1` vẽ bằng `‾`, `0` bằng `_`. Với bus nhiều bit, `X` đánh dấu chỗ giá trị đổi, `--` là "không quan tâm" (khi `req_valid = 0`). Một giao dịch hoàn tất **tại cạnh lên cuối** cột có `resp_ready = 1`; thanh ghi nhận giá trị mới ở cột kế tiếp. Bộ nhớ mô phỏng được nạp sẵn `mem[i] = i XOR 0xA5`, nên `mem[0x10] = 0xB5`, `mem[0x11] = 0xB4`.

### 4.5.1. Burst, RAM không chờ (`SRC = 0x10`, `DST = 0x80`, `LEN = 2`)

```text
clk         C0     C1     C2     C3     C4     C5     C6     C7     C8     C9
state        IDLE  XWGNT                       XREAD  XWRITE XREAD  XWRITE XIDLE
bus_granted ____________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
req_valid   ___________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
req_write   __________________________________________/‾‾‾‾‾‾\______/‾‾‾‾‾‾\______
req_addr     --                                X10    X80    X11    X81    X--
resp_ready  ___________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
RegT         00                                       XB5           XB4
Cnt_i        0                                               X1            X2
word_done   __________________________________________/‾‾‾‾‾‾\____________________
core_done   ________________________________________________________/‾‾‾‾‾‾\______
```

*Hình 4.4. Hai word ở chế độ Burst.*

- **C0:** `task_start_pulse` → `load_init` nạp `RegA = 0x10`, `RegB = 0x80`, `Cnt_i = 0`, xóa `RegT`.
- **C1–C4:** lõi ở `S_WAIT_GRANT`, không phát giao dịch, trong lúc `dma_bus_interface` nâng `hreq` (C2), nhận `hlda` (C3) và báo `bus_granted` (C4).
- **C5:** đọc `0x10`, RAM sẵn sàng ngay → `RegT = 0xB5`. **C6:** ghi `0xB5` vào `0x80`, `commit_word` tăng `RegA/RegB/Cnt_i`, đồng thời `word_done_pulse` (vẫn còn word).
- **C7–C8:** word thứ hai, ngay sau word thứ nhất vì Burst giữ bus. Ở C8 `last_word = 1` nên phát `core_done_pulse` thay cho `word_done_pulse`.
- Ở chế độ Burst, RAM không chờ, mỗi word chiếm đúng **2 chu kỳ** (1 đọc + 1 ghi). Đây là giới hạn lý thuyết của kiến trúc Flow-Through trên bus một cổng.

### 4.5.2. Một word có Wait-State (`LEN = 1`, RAM chờ 2 chu kỳ ở cả hai pha)

```text
clk         C4     C5     C6     C7     C8     C9     C10    C11
state        WGNT  XREAD                XWRITE               XIDLE
bus_granted ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
req_valid   _______/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
req_write   ____________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______
req_addr     --    X10                  X90                  X--
resp_ready  _____________________/‾‾‾‾‾‾\_____________/‾‾‾‾‾‾\______
latch_rdata _____________________/‾‾‾‾‾‾\___________________________
RegT         00                         XB5
req_wdata    --                         XB5                  X--
commit_word __________________________________________/‾‾‾‾‾‾\______
Cnt_i        0                                               X1
mem_to_cnt   0            X1     X2     X0     X1     X2     X0
```

*Hình 4.5. Pha đọc chờ ở C5, C6, hoàn tất ở C7; pha ghi chờ ở C8, C9, hoàn tất ở C10.*

- Trong các chu kỳ chờ C5–C6 và C8–C9: `req_valid`, `req_write`, `req_addr` và `req_wdata` **không đổi**; `RegT` và `Cnt_i` không đổi; chỉ `mem_to_cnt` tăng.
- `latch_rdata` chỉ bật ở C7 (cạnh hoàn tất đọc), `commit_word` chỉ bật ở C10 (cạnh hoàn tất ghi). `Cnt_i` tăng đúng một lần, ở C11.
- `mem_to_cnt` về `0` tại mỗi cạnh hoàn tất, nên ngưỡng timeout áp dụng riêng cho từng giao dịch chứ không cộng dồn cả word.

### 4.5.3. Cycle Stealing: nhường bus và xin lại giữa hai word (`SRC = 0x20`, `DST = 0xA0`, `LEN = 2`)

```text
clk         C4     C5     C6     C7     C8     C9     C10    C11    C12    C13    C14
state        WGNT  XREAD  XWRITE XYIELD XWGNT                              XREAD  XWRITE
hreq        ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
hlda        ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
bus_granted ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\__________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
req_valid   _______/‾‾‾‾‾‾‾‾‾‾‾‾‾\_________________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾
req_write   ______________/‾‾‾‾‾‾\________________________________________________/‾‾‾‾‾‾
commit_word ______________/‾‾‾‾‾‾\________________________________________________/‾‾‾‾‾‾
word_done   ______________/‾‾‾‾‾‾\_______________________________________________________
core_done   ______________________________________________________________________/‾‾‾‾‾‾
RegA         20                  X21
RegB         A0                  XA1
Cnt_i        0                   X1
```

*Hình 4.6. Lõi và `dma_bus_interface` (M3) cùng chuyển trạng thái tại cạnh cuối C6.*

- **C6:** word thứ nhất hoàn tất pha ghi. `word_done_pulse` (tổ hợp) được `dma_bus_interface` nhận ngay trong chu kỳ này, nên tại cạnh cuối C6 **cả hai FSM cùng chuyển**: lõi `S_WRITE_REQ → S_YIELD_BUS`, giao diện bus `GRANTED → YIELD_BUS`.
- **C7:** `hreq = 0`, `bus_granted = 0`, `req_valid = 0`. Lõi thấy `bus_granted = 0` nên sang `S_WAIT_GRANT`.
- **C7–C12:** bắt tay 4 pha trả bus rồi xin lại: trọng tài hạ `hlda` (C8), giao diện bus chờ `hlda = 0` rồi nâng lại `hreq` (C10), nhận `hlda` (C11), báo `bus_granted` (C12). Trong toàn bộ khoảng này, **`RegA = 0x21`, `RegB = 0xA1`, `Cnt_i = 1` giữ nguyên**; `load_init` không bật.
- **C13–C14:** word thứ hai tiếp tục đúng từ `0x21 → 0xA1`, và là word cuối nên phát `core_done_pulse`.

Ở mô hình trọng tài này, mỗi lần nhường bus tốn **6 chu kỳ** (C7–C12). Toàn bộ chi phí này nằm ở bắt tay `hreq/hlda` giữa M3 và trọng tài; lõi phản ứng ngay trong cùng cạnh clock nên không thêm chu kỳ nào.

---

## 4.6. Số liệu chu kỳ và phân tích

Đo trên cùng cấu hình (trọng tài 1 chu kỳ, không có CPU tranh chấp), tính từ chu kỳ `task_start_pulse` tới hết chu kỳ có `core_done_pulse`:

| `LEN` | Wait RAM `w` | Burst (đo) | Cycle Stealing (đo) | Tỉ lệ CS / Burst |
|---|---|---|---|---|
| 1 | 0 | 7 | — | — |
| 5 | 0 | 15 | 39 | 2,6 |
| 128 | 0 | 261 | 1 023 | 3,9 |
| 128 | 1 | 517 | 1 279 | 2,5 |
| 128 | 2 | 773 | 1 535 | 2,0 |
| 128 | 7 | 2 053 | 2 815 | 1,4 |

*Bảng 4.1. Số chu kỳ hoàn tất tác vụ (mô phỏng `core` + M1 + M3).*

Mọi giá trị trong bảng khớp chính xác hai công thức sau:

$$T_{Burst} = 5 + 2(1 + w)\cdot LEN$$

$$T_{CS} = 5 + 2(1 + w)\cdot LEN + 6\,(LEN - 1)$$

Trong đó:

- **5 chu kỳ khởi động** (C0–C4): 1 chu kỳ nhận lệnh và nạp ngữ cảnh, 4 chu kỳ bắt tay xin bus lần đầu.
- **`2(1 + w)` chu kỳ mỗi word**: một giao dịch đọc và một giao dịch ghi, mỗi giao dịch `1 + w` chu kỳ. Lõi không thêm chu kỳ "nghỉ" nào giữa đọc và ghi hay giữa hai word, nhờ quyết định chuyển trạng thái ngay tại cạnh hoàn tất và `last_word` được tính trước.
- **6 chu kỳ mỗi lần nhường bus** ở Cycle Stealing (`LEN − 1` lần, vì sau word cuối lõi kết thúc luôn, không xin bus thừa).

Nhận xét:

1. Thông lượng của lõi bị giới hạn bởi bộ nhớ, không phải bởi lõi: khi `w` tăng, `T_{Burst}` tăng đúng theo số chu kỳ chờ.
2. Chi phí cố định của Cycle Stealing (`6(LEN − 1)`) chiếm tỉ trọng lớn khi RAM nhanh (gấp 3,9 lần Burst ở `w = 0`), nhưng bị pha loãng khi RAM chậm (1,4 lần ở `w = 7`). Đổi lại, CPU được dùng bus giữa mọi word; lợi ích này chỉ đo được khi có CPU tranh chấp, trình bày ở Chương 6.
3. Khi chạy cấp hệ thống với trọng tài `bus_arbiter` của M3, testbench top báo 262 chu kỳ cho Burst 128 byte (`w = 0`, ca `T05`), nhiều hơn Bảng 4.1 đúng 1 chu kỳ. Phần dư này đến từ cách quan sát, không phải từ phần cứng: testbench đọc cờ `DONE` tại cạnh lên của clock, trong khi `DONE` cũng được cập nhật ở chính cạnh đó, nên phải đến cạnh kế tiếp testbench mới thấy `DONE = 1`. Khi đo trực tiếp trên hệ thống đầy đủ, từ cạnh nhận `START` đến cạnh bật `DONE`, kết quả là 261 chu kỳ, khớp Bảng 4.1. Vì vậy, để so với công thức trong chương này, cần trừ 1 khỏi số chu kỳ truyền DMA do testbench top báo.

---

## 4.7. Tổng kết chương và truy vết yêu cầu

Phần lõi Flow-Through được thiết kế theo ba nguyên tắc: (1) mọi thay đổi trạng thái của đường dữ liệu chỉ xảy ra tại cạnh giao dịch hoàn tất; (2) ngữ cảnh tác vụ (`RegA`, `RegB`, `Cnt_i`) độc lập với quyền nắm bus; (3) lõi phối hợp với khối quyền bus bằng các xung tổ hợp cùng cạnh clock. Kết quả là lõi chịu được độ trễ bộ nhớ bất kỳ, nhường và nhận lại bus mà không mất dữ liệu, và không tốn chu kỳ thừa nào ngoài chi phí của chính bộ nhớ và bắt tay bus.

| Yêu cầu | Cơ chế trong lõi | Minh chứng kiểm thử |
|---|---|---|
| **RQ01** Sao chép đúng `LEN` byte, không đụng vùng ngoài đích | `RegA/RegB` tăng đúng 1 lần mỗi word; `last_word` dừng đúng `LEN`; `Cnt_i` 9 bit không tràn | `T03`, `T04`, `T05` trong `tb_core_wait.v` và regression top |
| **RQ02** Chịu wait-state, không mất hay ghi lặp dữ liệu | `req_valid/req_write` theo trạng thái; `latch_rdata`/`commit_word` chỉ tại cạnh hoàn tất; `MEM_TIMEOUT` ưu tiên phản hồi ở ranh giới | `T09`, `T10` (stall 1, 2, 7 chu kỳ), `T14` (63 thành công, 64 báo lỗi), `T11` (20 seed ở top) |
| **RQ03** (phần của lõi) Hủy an toàn, không ghi muộn | Reset bất đồng bộ; `bus_timeout_abort` ưu tiên cao nhất; `req_valid` hạ ngay sau timeout | `T14`, `T15` (reset khi đang chờ đọc, chờ ghi, đang nhường bus), ca `bus_timeout_abort` |
| **RQ04** Chia sẻ bus, bảo toàn ngữ cảnh khi trả bus | `S_YIELD_BUS`; `load_init` chỉ có ở `S_IDLE` | Ca Cycle Stealing context trong `tb_core_wait.v`, `T19` ở top |

Kết quả kiểm chứng phần lõi: unit test `tb_core_wait.v` đạt 32/32 ca, `iverilog -g2012 -Wall` không cảnh báo. Để xác nhận testbench có khả năng phát hiện lỗi thật, nhóm đã cố ý cài bốn lỗi vào `Controller.v` (ghi khi RAM chưa sẵn sàng, timeout sớm 1 chu kỳ, nạp lại ngữ cảnh khi nhận lại bus, không nhường bus); cả bốn đều bị unit test phát hiện. Chi tiết môi trường kiểm chứng và kết quả cấp hệ thống được trình bày ở Chương 5.
