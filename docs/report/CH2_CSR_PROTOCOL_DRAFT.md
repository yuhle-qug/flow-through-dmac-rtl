# Chương 2. Nguyên lý hoạt động, chế độ truyền và thiết kế thanh ghi CSR *(Bản thảo M2)*

> **Phụ trách:** Đặng Thị Thùy Dương (`M2`) — Nhóm 8
>
> **Trạng thái tài liệu:** Bản thảo. Các tham số và hành vi phần cứng được trình bày theo đặc tả và RTL của Nhóm 8. PR #10 (`c8ae76b`) đã tích hợp CSR W1C và bộ kiểm thử CSR. Kết quả 7/7 nhóm kiểm thử đơn vị và 4/4 bước Live Demo được M5 xác nhận trên `main` trong [nhật ký M5](../ai/status/M5_huy.status.md) và [bảng tiến độ](../ai/MILESTONE_BOARD.md).

---

## 2.1. Nguyên lý hoạt động của bộ điều khiển DMA

Truy cập bộ nhớ trực tiếp (Direct Memory Access – DMA) cho phép CPU giao nhiệm vụ truyền một khối dữ liệu cho DMAC thay vì tự thực hiện từng thao tác đọc và ghi. CPU thiết lập cấu hình, còn DMAC quản lý truyền dữ liệu và thông báo kết quả. Trên bus dùng chung, DMAC phải được cấp quyền truy cập bộ nhớ [1].

Mô hình của Nhóm 8 là bộ DMAC một kênh, truyền dữ liệu giữa hai vùng địa chỉ của cùng một RAM 256 byte. Mỗi đơn vị truyền (word) rộng 8 bit, tương ứng một byte. Đối với một tác vụ hợp lệ có độ dài khác không, quá trình hoạt động gồm bốn giai đoạn:

1. **Khởi tạo cấu hình:** CPU ghi chế độ truyền, địa chỉ nguồn, địa chỉ đích, độ dài khối và cấu hình ngắt vào các thanh ghi CSR, sau đó ghi lệnh START. Mạch kiểm tra tham số xác định tác vụ hợp lệ, tác vụ rỗng hoặc cấu hình lỗi trước khi phát yêu cầu chiếm bus.
2. **Xin quyền sử dụng bus:** DMAC phát yêu cầu `hreq` và chờ tín hiệu xác nhận `hlda` từ bộ trọng tài. Giao dịch bộ nhớ chỉ được phát khi quyền bus đã được cấp.
3. **Truyền dữ liệu:** Với kiến trúc Flow-Through, mỗi byte được đọc từ vùng nguồn vào thanh ghi đệm `RegT`, sau đó ghi đến vùng đích. Khi pha ghi hoàn tất, hai địa chỉ tăng một đơn vị và bộ đếm số byte đã truyền tăng tương ứng. Quá trình lặp lại cho đến khi đủ `LEN` byte. Quyền bus được duy trì hoặc nhường giữa các byte tùy chế độ truyền.
4. **Kết thúc và thông báo:** DMAC giải phóng bus khi kết thúc tác vụ, hạ cờ BUSY và thiết lập DONE nếu thành công hoặc ERROR kèm mã lỗi nếu thất bại. Tín hiệu IRQ được kích hoạt khi cờ trạng thái tương ứng được cho phép phát ngắt. CPU đọc trạng thái để xử lý kết quả.

```mermaid
flowchart TD
    A["1. CPU cấu hình CSR và ghi START"] --> B{"Kiểm tra tham số"}
    B -->|"LEN = 0"| C["DONE = 1, BUSY = 0"]
    B -->|"RANGE hoặc OVERLAP"| D["ERROR = 1, ghi mã lỗi"]
    B -->|"Hợp lệ, LEN > 0"| E["2. Xin quyền bus"]
    E -->|"Được cấp bus"| F["3. Đọc, ghi từng byte"]
    E -->|"BUS_TIMEOUT"| H["4. Kết thúc, cập nhật trạng thái"]
    F -->|"Đủ LEN hoặc MEM_TIMEOUT"| H
    C --> I["IRQ nếu được cho phép"]
    D --> I
    H --> I
```

*Hình 2.1. Chu trình hoạt động ở mức chức năng của DMAC; các trường hợp rỗng và cấu hình lỗi không đi qua giai đoạn xin bus, truyền dữ liệu. Nguồn: thiết kế của nhóm.*

Chi tiết phân xử bus và đường dữ liệu được trình bày ở Chương 3 và Chương 4.

## 2.2. Các chế độ và hướng truyền dữ liệu

### 2.2.1. Các chế độ truyền

Ba chế độ Burst, Cycle Stealing và Transparent Mode khác nhau về cách DMAC chia sẻ quyền sử dụng bus với CPU [1], [2].

**Bảng 2.1. So sánh các chế độ truyền DMA**

| Tiêu chí | Burst Mode | Cycle Stealing Mode | Transparent Mode |
|---|---|---|---|
| Nguyên tắc | Giữ quyền bus trong một khối truyền | Chiếm bus từng đơn vị truyền rồi nhường lại | Chỉ tranh thủ khoảng thời gian CPU không sử dụng bus |
| Thời gian CPU chờ bus | Có thể dài nếu khối lớn | Giảm thời gian chờ liên tục nhờ các lần nhường bus | Hạn chế ảnh hưởng đến truy cập bus của CPU |
| Chi phí phân xử | Ít lần xin và trả bus đối với mỗi khối | Phát sinh thêm chi phí xin và trả bus | Phụ thuộc khả năng phát hiện khoảng bus rảnh |
| Đặc điểm | Ưu tiên tốc độ hoàn tất khối | Cân bằng truyền DMA và khả năng đáp ứng CPU | Thời gian hoàn tất DMA phụ thuộc tải CPU, có thể kéo dài |
| Hiện thực trong đề tài | Có (`MODE[0]=0`) | Có (`MODE[0]=1`) | Không; chỉ khảo sát lý thuyết |

Trong **Burst Mode** của nhóm, DMAC xin bus một lần và giữ quyền suốt tác vụ bình thường, kể cả Wait-State. Điều này giảm chi phí bắt tay nhưng CPU có thể phải đợi đến cuối khối mới truy cập được RAM.

Trong **Cycle Stealing Mode**, mỗi lần được cấp bus, DMAC thực hiện trọn vẹn một byte (đọc và ghi hoàn tất). Nếu còn dữ liệu, DMAC trả bus rồi xin lại nhưng giữ nguyên ngữ cảnh tác vụ. Nếu CPU đang chờ, trọng tài cho CPU hoàn tất ít nhất một giao dịch trước lần cấp bus tiếp theo cho DMAC. Như vậy, Cycle Stealing ở đây không phải giữ bus đúng một chu kỳ clock; một byte có thể cần nhiều chu kỳ do Wait-State.

Transparent Mode chỉ được khảo sát về lý thuyết. Nhóm chọn hai chế độ Burst và Cycle Stealing để đánh giá sự đánh đổi giữa thời gian hoàn tất DMA và độ trễ truy cập RAM của CPU (Chương 6).

### 2.2.2. Các hướng truyền dữ liệu

Xét theo nguồn và đích dữ liệu, DMA có thể hỗ trợ các hướng truyền sau tùy kiến trúc phần cứng [3, Bảng 1-1]:

**Bảng 2.2. Phân loại hướng truyền DMA**

| Hướng truyền | Ý nghĩa | Phạm vi đề tài |
|---|---|---|
| Memory-to-Memory | Sao chép giữa hai vùng bộ nhớ | Có |
| Peripheral-to-Memory | Đưa dữ liệu từ ngoại vi vào bộ nhớ | Không |
| Memory-to-Peripheral | Đưa dữ liệu từ bộ nhớ đến ngoại vi | Không |
| Peripheral-to-Peripheral | Trao đổi dữ liệu trực tiếp giữa các ngoại vi | Không |

Đề tài giới hạn ở Memory-to-Memory để nghiên cứu sao chép dữ liệu và tranh chấp bus. CSR không có thanh ghi lựa chọn ngoại vi.

## 2.3. Thiết kế hệ thống thanh ghi điều khiển và trạng thái (CSR)

Khối `Ctrl_reg_file` là giao diện lập trình giữa CPU và DMAC. Khối này lưu cấu hình, điều khiển khởi tạo tác vụ, tiếp nhận kết quả từ phần cứng và sinh tín hiệu ngắt. Mạch tổ hợp `dmac_cfg_check` được đặt bên trong khối CSR để kiểm tra cấu hình trước khi kích hoạt lõi DMA.

```mermaid
flowchart LR
    CPU["CPU"] -->|"ain, dbin_in, cs_n, ior_n, iow_n"| CSR["Ctrl_reg_file"]
    CSR -->|"dbin_out, dbin_oe, irq"| CPU
    CSR -->|"SRC, DST, LEN"| V["dmac_cfg_check"]
    V -->|"is_zero_len, err_range, err_overlap, cfg_valid"| CSR
    CSR -->|"cfg_mode, cfg_src/dst/len, task_start_pulse"| CORE["Bus Interface và Core"]
    CORE -->|"hw_done_pulse, hw_err_pulse, hw_err_code qua DMAC.v"| CSR
```

*Hình 2.2. Sơ đồ khối CSR và các luồng thông tin điều khiển; khối kiểm tra tham số nằm trong CSR. Nguồn: thiết kế của nhóm.*

### 2.3.1. Bản đồ thanh ghi

Bus địa chỉ CSR `ain[3:0]` có 4 bit nên giải mã được 16 địa chỉ từ `0x0` đến `0xF`. Dữ liệu CSR rộng 8 bit; các thanh ghi chức năng được bố trí trong vùng `0x0..0x9`. Tất cả địa chỉ đọc giá trị `0x00` sau reset, kể cả địa chỉ dự phòng và thanh ghi lệnh.

**Bảng 2.3. Bản đồ thanh ghi CSR của Nhóm 8**

| Địa chỉ | Tên | Quyền truy cập | Trường bit và chức năng |
|---|---|---|---|
| `0x0` | MODE | R/W* | [0]: 0 – Burst; 1 – Cycle Stealing |
| `0x1` | SRC | R/W* | [7:0]: địa chỉ nguồn |
| `0x2` | RESERVED | R=0, W bỏ qua | Dự phòng |
| `0x3` | DST | R/W* | [7:0]: địa chỉ đích |
| `0x4` | LEN | R/W* | [7:0]: số byte cần truyền |
| `0x5` | RESERVED | R=0, W bỏ qua | Dự phòng |
| `0x6` | COMMAND | W*, R=0 | [0]: START, lệnh khởi động |
| `0x7` | STATUS | R/RO/W1C | [0]: BUSY (RO); [1]: DONE (W1C); [2]: ERROR (W1C) |
| `0x8` | IRQ_ENABLE | R/W* | [0]: DONE_IE; [1]: ERR_IE |
| `0x9` | ERROR_CODE | RO | [2:0]: mã lỗi |
| `0xA..0xF` | RESERVED | R=0, W bỏ qua | Dự phòng |

*R/W: đọc/ghi; RO: chỉ đọc; W: ghi; W1C: ghi 1 để xóa; dấu *: chỉ chấp nhận ghi khi BUSY = 0. Các bit không sử dụng luôn đọc bằng 0, ghi không có tác dụng.*

**Bảng 2.4. Mã lỗi trong thanh ghi ERROR_CODE**

| Giá trị | Tên lỗi | Ý nghĩa |
|---|---|---|
| 0 | NONE | Không có lỗi được ghi nhận |
| 1 | RANGE | Phạm vi nguồn hoặc đích vượt giới hạn RAM |
| 2 | OVERLAP | Hai vùng nguồn và đích chồng lấn |
| 3 | BUS_TIMEOUT | Quá hạn chờ cấp quyền bus |
| 4 | MEM_TIMEOUT | Quá hạn chờ phản hồi bộ nhớ |

RANGE và OVERLAP được phát hiện tại Validator; hai lỗi timeout từ khối thực thi được chuyển về CSR qua `hw_err_pulse` và `hw_err_code`.

### 2.3.2. Giao thức đọc và ghi

Giao diện CPU sử dụng ba tín hiệu tích cực mức thấp: `cs_n` để chọn khối, `ior_n` để đọc và `iow_n` để ghi. Hai điều kiện được giải mã như sau:

```verilog
assign cpu_wr = !cs_n && !iow_n && ior_n;
assign cpu_rd = !cs_n && !ior_n && iow_n;
assign dbin_oe = cpu_rd;
```

Ghi được chốt ở cạnh lên clock khi `cpu_wr=1` và thỏa quyền ghi. Đọc được giải mã tổ hợp theo `ain`, xuất `dbin_out` khi `cpu_rd=1`. Giá trị đọc mặc định bằng 0 đảm bảo các địa chỉ và trường bit dự phòng có giá trị xác định. Reset mức thấp `rst_n` đưa CSR về trạng thái ban đầu.

## 2.4. Kiểm tra tính hợp lệ của tham số truyền

Mạch tổ hợp `dmac_cfg_check` kiểm tra theo thứ tự: LEN bằng 0, RANGE, OVERLAP, sau đó mới chấp nhận tác vụ truyền có độ dài khác không.

Gọi $S$, $D$ và $L$ lần lượt là địa chỉ nguồn (`SRC`), địa chỉ đích (`DST`) và độ dài (`LEN`). Cả ba tham số đều là số không dấu 8 bit. Dung lượng bộ nhớ bằng $N=2^8=256$ byte.

### 2.4.1. Trường hợp độ dài bằng không

Khi $L=0$, tác vụ được coi là no-op hợp lệ, hoàn tất tại CSR: DONE được đặt, BUSY và ERROR bằng 0, không phát `task_start_pulse`, không xin bus hay truy cập RAM.

### 2.4.2. Kiểm tra giới hạn địa chỉ (RANGE)

Với $L>0$, biểu diễn hai vùng nhớ bằng khoảng nửa mở:

$$I_s=[S,S+L),\qquad I_d=[D,D+L).$$

Điều kiện nằm trong RAM là $S+L\leq N$ và $D+L\leq N$. Do đó, tín hiệu báo lỗi được xác định bởi:

$$\mathrm{RANGE}=(L>0)\land\big((S+L>N)\lor(D+L>N)\big).$$

Phép cộng phải mở rộng lên 9 bit. Tổng lớn nhất của hai số không dấu 8 bit là $255+255=510$, biểu diễn được trong 9 bit nhưng không thể lưu đầy đủ trong 8 bit. Ví dụ, nếu $S=250, L=10$ thì tổng bằng 260. Nếu chỉ giữ 8 bit, kết quả bị tràn vòng thành 4, làm phép kiểm tra biên nhận nhầm cấu hình sai là hợp lệ. Với 9 bit, tổng 260 được bảo toàn và lỗi RANGE được phát hiện. Trường hợp $S+L=256$ vẫn hợp lệ về biên vì địa chỉ cuối thực sự là 255.

### 2.4.3. Kiểm tra chồng lấn (OVERLAP)

Khi cả hai vùng đều nằm trong RAM và $L>0$, chúng không giao nhau nếu vùng nguồn kết thúc trước hoặc đúng đầu vùng đích, hoặc ngược lại:

$$\mathrm{NO\_OVERLAP}=(S+L\leq D)\lor(D+L\leq S).$$

Vì vậy:

$$\mathrm{OVERLAP}=(L>0)\land\neg\mathrm{RANGE}\land\neg\mathrm{NO\_OVERLAP}.$$

Điều kiện trên chấp nhận hai vùng liền kề nhưng từ chối hai vùng giao nhau, kể cả $S=D$ khi $L>0$. Tín hiệu `cfg_valid` chỉ bằng 1 khi độ dài khác không và cả hai phép kiểm tra đều không báo lỗi.

Vì hai vùng không giao nhau và mỗi vùng có $L$ byte, điều kiện cần là $2L\leq256$, tức $L\leq128$. Cấu hình $S=0,D=128,L=128$ đạt giới hạn này. Do đó, LEN biểu diễn được tới 255 nhưng độ dài sao chép hợp lệ tối đa của thiết kế là 128 byte.

**Bảng 2.5. Ví dụ minh họa các trường hợp kiểm tra tham số**

| SRC | DST | LEN | Hành vi dự kiến theo đặc tả |
|---:|---:|---:|---|
| 255 | 255 | 0 | No-op: DONE, không truy cập RAM |
| 250 | 20 | 10 | RANGE: tổng nguồn 260 |
| 32 | 40 | 16 | OVERLAP: hai khoảng giao nhau |
| 0 | 128 | 128 | Hợp lệ: hai khoảng liền kề, đạt giới hạn |
| 255 | 0 | 1 | Hợp lệ: byte nguồn cuối RAM |

*Các ví dụ minh họa suy ra từ đặc tả, không phải số liệu hiệu năng.*

## 2.5. Cơ chế điều khiển START và bảo vệ cấu hình BUSY

START thuộc COMMAND (`0x6`) là bit phát lệnh, không lưu mức. CPU ghi 1 vào bit 0 khi DMAC rảnh để đánh giá cấu hình. Nếu hợp lệ và LEN khác không, CSR đặt BUSY và phát `task_start_pulse` trong đúng một chu kỳ clock. COMMAND luôn đọc về 0.

Bus Interface và Core chỉ nhận lệnh khởi tạo một lần cho mỗi tác vụ truyền được chấp nhận. BUSY vẫn bằng 1 trong lúc chờ hoặc tạm nhường bus; lần xin bus tiếp theo không tạo START mới.

Khi BUSY bằng 1, mọi thao tác ghi vào MODE, SRC, DST, LEN, IRQ_ENABLE và lệnh START bị bỏ qua, tránh thay đổi thông tin của tác vụ đang chạy. CPU vẫn có thể đọc CSR. Ghi W1C vào STATUS được xử lý riêng và không bị khóa bởi BUSY.

START mới khi rảnh xóa kết quả cũ và ERROR_CODE trước khi cập nhật kết quả kiểm tra mới.

## 2.6. Cơ chế quản lý trạng thái W1C và ngắt IRQ

### 2.6.1. Cờ trạng thái và cơ chế W1C

DONE và ERROR là cờ sticky, giữ kết quả để CPU đọc trạng thái hoặc xử lý ngắt. Ngoài reset, START mới và cập nhật theo phần cứng, CPU có thể xóa chọn lọc các cờ bằng Write-One-to-Clear (W1C). Cơ chế ghi 1 để xóa cũng được sử dụng cho cờ ngắt của AMD AXI CDMA [4], chỉ được dẫn ở đây như một ví dụ về nguyên lý W1C.

**Bảng 2.6. Ý nghĩa thao tác ghi vào STATUS (`0x7`)**

| Giá trị ghi | Tác động của W1C (khi không có sự kiện phần cứng mới cùng cạnh) |
|---|---|
| `0x00` | Không xóa cờ |
| `0x02` | Xóa DONE |
| `0x04` | Xóa ERROR và đưa ERROR_CODE về NONE |
| `0x06` | Xóa cả DONE và ERROR |

BUSY chỉ đọc; ghi 0 vào bit W1C không làm đổi cờ tương ứng, giúp CPU xác nhận từng sự kiện mà không ghi đè toàn bộ STATUS.

### 2.6.2. Ưu tiên khi thao tác W1C trùng cạnh với sự kiện phần cứng

Nếu CPU xóa một cờ đúng tại cạnh clock mà phần cứng phát thông báo mới, thao tác xóa không được làm mất sự kiện vừa xuất hiện. Nhóm hiện thực logic cập nhật STATUS trong cùng khối tuần tự `always @(posedge clk or negedge rst_n)`: sau khối xử lý ghi của CPU và W1C là khối xử lý các xung sự kiện phần cứng, sử dụng phép gán không chặn (`<=`).

Khi `hw_err_pulse=1`, CSR hạ BUSY, đặt ERROR, ghi mã lỗi và xóa DONE. Nếu không có lỗi mà `hw_done_pulse=1`, CSR hạ BUSY, đặt DONE, xóa ERROR và mã lỗi. Theo thứ tự cập nhật trong RTL, sự kiện phần cứng được ưu tiên so với W1C cùng cạnh; nếu cả hai xung phần cứng xuất hiện đồng thời, lỗi được ưu tiên hơn hoàn tất. DONE và ERROR do đó biểu diễn các kết quả loại trừ nhau. Cơ chế này bảo vệ thông báo hoàn thành/lỗi mới khỏi bị mất do thao tác xác nhận của CPU.

### 2.6.3. Tín hiệu ngắt IRQ

IRQ là tín hiệu ngắt theo mức (level-sensitive), phụ thuộc cờ trạng thái và hai bit cho phép ngắt của IRQ_ENABLE:

$$\mathrm{IRQ}=(\mathrm{DONE}\land\mathrm{DONE\_IE})\lor(\mathrm{ERROR}\land\mathrm{ERR\_IE}).$$

Phương trình được hiện thực trực tiếp bằng mạch tổ hợp:

```verilog
assign irq = (done & irq_en[0]) |
             (error & irq_en[1]);
```

Khi cờ DONE hoặc ERROR được đặt và bit cho phép tương ứng bằng 1, IRQ duy trì mức cao. Tắt mặt nạ ngắt không đồng nghĩa với xóa cờ trạng thái; CPU vẫn có thể đọc STATUS. IRQ hạ khi không còn cờ nào đang được cho phép phát ngắt, chẳng hạn sau khi CPU xóa cờ bằng W1C nếu không có sự kiện mới cùng cạnh.

## 2.7. Minh chứng kiểm thử chức năng CSR và khả năng phục hồi sau lỗi

### 2.7.1. Kiểm thử đơn vị CSR

Testbench `tb_csr_unit.v` mô phỏng các thao tác đọc/ghi CSR, đối chiếu kết quả và đếm xung START tự động. Các xung hoàn tất/lỗi được testbench tạo ra ở mức đơn vị; RAM và bộ đếm timeout thật được kiểm tra ở cấp hệ thống.

**Bảng 2.7. Kết quả bảy nhóm kiểm thử đơn vị thuộc M2**

| Test ID | Nội dung kiểm chứng | Kết quả |
|---|---|---|
| T01 | Reset, đọc lại CSR | PASS |
| T02 | LEN=0 trong hai chế độ truyền | PASS |
| T06 | RANGE 9 bit, biên hợp lệ | PASS |
| T07 | OVERLAP, hai vùng liền kề | PASS |
| T16 | Khóa cấu hình và START khi BUSY | PASS |
| T18 | Mặt nạ IRQ, W1C và ưu tiên cùng cạnh | PASS |
| T20 | Địa chỉ và bit dự phòng, quyền chỉ đọc | PASS |

Tổng cộng đạt **7/7 nhóm kiểm thử (100%)**. Kết quả này được M2 ghi nhận và M5 kiểm tra lại trên `main@c8ae76b` bằng Icarus Verilog, cờ `-g2012 -Wall`, không cảnh báo và mã thoát 0; bốn bộ unit test được nghiệm thu tiếp tại `9ffa3fa`. Nguồn: [bảng tiến độ nhóm](../ai/MILESTONE_BOARD.md), [nhật ký nghiệm thu M5](../ai/status/M5_huy.status.md) và [testbench CSR](../../tb/tests/tb_csr_unit.v).

### 2.7.2. Minh chứng tích hợp từ Live Demo Step 4

Bước 4 của Live Demo kiểm tra xử lý lỗi và phục hồi trong toàn hệ thống, gồm CSR, Bus Interface, Core, RAM, bộ đối chiếu Scoreboard và Protocol Monitor:

- **RANGE:** cấu hình SRC = 250, DST = 16, LEN = 10 bị từ chối trước khi truyền. STATUS = `0x04`, ERROR_CODE = 1 và IRQ = 1; Scoreboard kiểm tra tác vụ bị từ chối không phát sinh giao dịch.
- **MEM_TIMEOUT:** testbench đặt cấu hình hợp lệ SRC = `0x10`, DST = `0x40`, LEN = 4 nhưng chủ động chặn phản hồi bộ nhớ. DMAC báo STATUS = `0x04`, ERROR_CODE = 4 và IRQ = 1.
- **W1C và phục hồi:** CPU ghi `0x04` vào STATUS để xóa cờ ERROR; testbench kiểm tra IRQ hạ về 0. Sau đó, một tác vụ Burst mới sao chép 5 byte từ `0x10` đến `0x90` với RAM không chờ, không cần reset lại hệ thống.

Trích kết quả chạy mô phỏng thực tế của M2 (B9):

```text
RANGE error caught: STATUS=0x04 ERROR_CODE=1 IRQ=1
MEM_TIMEOUT caught: STATUS=0x04 ERROR_CODE=4 IRQ=1
[PASS] DEMO_S4_RECOVER | mode=0 src=0x10 dst=0x90 len=5 wait=0 cycles=16
LIVE DEMO COMPLETED SUCCESSFULLY (MON_ERR=0, SB_ERR=0)
```

M5 xác nhận lại Live Demo **PASS 4/4**, MON_ERR = 0, SB_ERR = 0 và mã thoát 0 sau khi tích hợp PR #10 trên `main`. Kết quả minh họa khả năng phát hiện lỗi, phát ngắt, xác nhận lỗi và nhận tác vụ mới khi nguyên nhân lỗi đã được loại bỏ. Không có cơ chế hoàn tác các byte đã ghi hợp lệ trước lỗi giữa phiên truyền.

Để tái lập kiểm thử từ thư mục gốc của kho mã nguồn, sử dụng PowerShell:

```powershell
New-Item -ItemType Directory -Path build -Force | Out-Null
iverilog -g2012 -Wall -s tb_csr_unit -o build/m2_csr.vvp rtl/dmac_cfg_check.v rtl/Ctrl_reg_file.v tb/tests/tb_csr_unit.v
if ($LASTEXITCODE -ne 0) { throw "CSR compilation failed" }
vvp build/m2_csr.vvp
if ($LASTEXITCODE -ne 0) { throw "CSR unit test failed" }
.\scripts\run_live_demo.ps1 -NoVcd
```

Các minh chứng T01, T02, T06, T07, T16, T18 và T20 đáp ứng phần yêu cầu RQ03 do khối CSR phụ trách. Chương 5 trình bày việc kiểm chứng RQ03 ở cấp hệ thống, bao gồm timeout, reset và chống ghi muộn.

---

## Tài liệu tham khảo của chương

[1] W. Stallings, *Computer Organization and Architecture: Designing for Performance*, 10th ed. Pearson, 2016, ch. 7, sec. 7.5, pp. 248–253. [Bản giáo trình](https://fita.vnua.edu.vn/wp-content/uploads/2022/10/Computer-Organization-and-Architecture-10th-William-Stallings.pdf#page=274).

[2] Yashwantrao Chavan Maharashtra Open University, *Operating System (BCAC105)*, sec. 5.3, “DMA Operation Modes.” [Tài liệu học tập của trường](https://ycmou.ac.in/wp-content/uploads/custom-assets/ebooks/BCAC105_Operating%20System.pdf#page=78).

[3] Microchip Technology Inc., *Adding DMA Support for Peripherals on PIC32CZ CA and SAM E70/S70/V7x MCUs using MPLAB Harmony v3 and MCC*, sec. 1, “What is DMA?”, Table 1-1. [Tài liệu kỹ thuật](https://onlinedocs.microchip.com/oxy/GUID-75C1A2B2-9CEC-425F-A886-10871EA17F75-en-US-1/GUID-2FE5A182-F3F5-46C0-8AD3-32184D642B38.html).

[4] AMD, *AXI Central Direct Memory Access LogiCORE IP Product Guide (PG034)*, ver. 4.1, July 11, 2025, [CDMASR (CDMA Status – Offset 04h)](https://docs.amd.com/r/en-US/pg034-axi-cdma/CDMASR-CDMA-Status-Offset-04h) and [Interrupts](https://docs.amd.com/r/en-US/pg034-axi-cdma/Interrupts).

**Tài liệu và mã nguồn thiết kế của nhóm:** [Đặc tả hệ thống](../spec/01_SYSTEM_AND_DATA_RULES.md), [bản đồ CSR](../spec/02_CSR_REGISTER_MAP.md), [giao thức bus](../spec/03_BUS_AND_HANDSHAKE.md), [hợp đồng giao tiếp](../spec/04_MODULE_INTERFACES.md), [ma trận kiểm thử](../verification/01_TEST_MATRIX_T01_T20.md), [Validator](../../rtl/dmac_cfg_check.v), [CSR](../../rtl/Ctrl_reg_file.v), [DMAC top](../../rtl/DMAC.v), [CSR unit test](../../tb/tests/tb_csr_unit.v), [testbench cấp hệ thống](../../tb/DMAC_tb.v), [MILESTONE_BOARD](../ai/MILESTONE_BOARD.md), [nhật ký M5](../ai/status/M5_huy.status.md).

*Các số tài liệu tham khảo được đánh trong phạm vi bản thảo Chương 2; sẽ đồng bộ với danh mục chung khi ghép báo cáo.*
