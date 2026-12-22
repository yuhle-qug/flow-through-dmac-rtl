# Chương 3. Lựa chọn kiến trúc DMAC và phân xử quyền sử dụng bus

*Bản thảo của Nguyễn Đăng Hiếu (M3), Nhóm 8.*

## 3.1. Bài toán chia sẻ một cổng bộ nhớ

Giả sử DMAC vừa đọc một byte ở địa chỉ `0x10` để chép sang `0x40`. Đúng lúc đó, CPU cần đọc một địa chỉ khác. RAM chỉ có một cổng địa chỉ nên mỗi lần chỉ phục vụ được một trong hai bên. Nếu chuyển quyền ngay khi đọc xong, DMAC vẫn giữ một byte chưa ghi. Nếu đợi cả khối hoàn tất, một yêu cầu CPU có thể phải chờ hàng trăm chu kỳ. Nhóm chọn **cạnh hoàn tất ghi một byte** làm thời điểm sớm nhất có thể chủ động nhường bus trong một tác vụ bình thường.

Trong cấu hình của nhóm, một word rộng 8 bit. Việc sao chép `N` word cần `N` lần đọc và `N` lần ghi thành công. Một giao dịch có thể kéo dài nhiều chu kỳ vì RAM có thể yêu cầu chờ. Do đó, số lần giao dịch, số chu kỳ và số lượt được cấp bus là ba đại lượng riêng biệt.

### Bảng 3.1. Các phương án tổ chức DMAC

| Phương án | Cách chuyển dữ liệu hoặc mô tả tác vụ | Hệ quả đối với hệ thống một cổng |
|---|---|---|
| Flow-Through | DMAC chốt dữ liệu đọc vào thanh ghi tạm rồi phát lệnh ghi đích. | Có thể đặt địa chỉ nguồn và đích lên cùng một bus ở hai thời điểm. Mỗi word cần hai giao dịch. |
| Fly-by | Trong cấu hình bộ nhớ – ngoại vi điển hình, dữ liệu đi trực tiếp giữa hai đầu khi bộ điều khiển phát địa chỉ và tín hiệu chọn thích hợp. | Hai vị trí trong cùng RAM cần hai địa chỉ khác nhau. Một cổng không thể đồng thời đọc nguồn và ghi đích theo cách này. |
| Scatter-Gather | Danh sách descriptor mô tả nhiều đoạn cần truyền. DMAC lấy thông tin từng đoạn rồi thực hiện lần lượt. | Hữu ích cho các vùng rời rạc. Cần thêm cơ chế lấy descriptor, kiểm tra và chuyển đoạn, trong khi mỗi lệnh của nhóm chỉ mô tả một khối liên tục. |
| Smart DMA | Bộ điều khiển có khả năng thực hiện thêm chương trình hoặc chuỗi thao tác xử lý dữ liệu. | Tăng tính linh hoạt nhưng mở rộng phần điều khiển và số trường hợp phải kiểm chứng so với yêu cầu sao chép. |

Flow-Through và Fly-by mô tả đường đi của dữ liệu. Scatter-Gather và Smart DMA đề cập đến cách tổ chức công việc và khả năng xử lý. Chẳng hạn, một bộ điều khiển Scatter-Gather vẫn có thể dùng Flow-Through cho từng đoạn. Nhóm chọn Flow-Through cùng một bộ tham số nguồn, đích và độ dài cho mỗi tác vụ.

## 3.2. Đường dữ liệu và quyền điều khiển

**Hình 3.1.** Đường đi của một word và vai trò các khối trong mô phỏng.

```text
Đọc    RAM[RegA] ──► bộ ghép bus ──► adapter ──► RegT
Ghi    RAM[RegB] ◄── bộ ghép bus ◄── adapter ◄── RegT

                         hreq
dma_bus_interface ─────────────────► bus_arbiter ◄── cpu_req
                  ◄─────────────────             ──► cpu_grant
                         hlda
```

Trong DMAC, [dma_bus_interface](../../rtl/dma_bus_interface.v) xin và trả quyền, Core thực hiện cặp đọc – ghi, còn adapter điều khiển tín hiệu RAM. Trong môi trường kiểm thử, [bus_arbiter](../../tb/models/bus_arbiter.v) chọn master được nối xuống RAM. [cpu_bus_master](../../tb/models/cpu_bus_master.v) phát các yêu cầu đọc để tạo tranh chấp và đo thời gian phục vụ.

Core chỉ tính một giao dịch hoàn tất tại cạnh lên có `req_valid && resp_ready`. Khi phải chờ, loại thao tác, địa chỉ và dữ liệu ghi phải ổn định. Sau khi đọc thành công, `RegT` giữ byte vừa lấy. Sau khi ghi thành công, Core tăng hai địa chỉ và tăng `Cnt_i` thêm một. Bộ đếm này bắt đầu từ 0 và đếm số word đã ghi, nên số word còn lại là `LEN − Cnt_i`. Nếu còn word, Core phát `word_done_pulse`. Nếu vừa ghi word cuối, Core báo `core_done_pulse`.

Hai tín hiệu giúp phân biệt tiến độ và quyền sử dụng bus.

| Tình huống | `task_active` | `bus_granted` | Hành vi |
|---|---:|---:|---|
| Chưa có tác vụ | 0 | 0 | Chờ lệnh mới |
| Chờ điều kiện xin hoặc chờ cấp bus | 1 | 0 | Chưa phát giao dịch |
| Đã nhận quyền và `hlda` còn cao | 1 | 1 | Core được phép truy cập RAM |
| Nhường giữa hai word | 1 | 0 | Giữ địa chỉ và bộ đếm |
| Kết thúc, chờ thu hồi quyền cũ | 0 | 0 | Ngừng điều khiển RAM |

Ví dụ, sau lần ghi đầu tiên của một khối ba byte từ `0x10` sang `0x40`, cặp địa chỉ tiếp theo là `0x11` và `0x41`. Dù CPU sử dụng bus bao lâu, lần cấp lại vẫn phải tiếp tục ở cặp địa chỉ này. Xung `task_start_pulse` chỉ khởi tạo ngữ cảnh khi bắt đầu tác vụ mới.

## 3.3. Giao thức bốn pha và máy trạng thái

**Hình 3.2.** Một lượt xin và trả bus. Mỗi cột là một mốc quan sát. Khoảng cách giữa các mốc có thể thay đổi.

```text
Mốc                  A   B   C   D   E   F
hreq                 0   1   1   1   0   0
hlda                 0   0   1   1   1   0
bus_granted, dack    0   0   0   1   0   0
```

1. **B – Xin quyền.** Khi `dreq=1` và quyền cũ đã được thu hồi, DMAC nâng `hreq`.
2. **C đến D – Nhận quyền.** Trọng tài nâng `hlda` khi CPU đã hoàn tất giao dịch đang dở. FSM lấy mẫu tín hiệu này tại cạnh lên và vào `GRANTED`. Khi đó `bus_granted` và `dack` cùng lên mức 1.
3. **E – Trả quyền.** DMAC hạ `hreq` và ngừng phát giao dịch. Tại đây `hlda` có thể vẫn còn cao.
4. **F – Xác nhận thu hồi.** Trọng tài hạ `hlda`. DMAC có thể chuẩn bị xin lại nếu còn dữ liệu.

**Hình 3.3.** Máy trạng thái của giao diện bus. Các trạng thái giữ nguyên khi chưa có điều kiện chuyển. Reset đưa FSM về `IDLE`.

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> WAIT_DREQ : task_start_pulse
    WAIT_DREQ --> REQUEST : dreq = 1 và hlda = 0
    REQUEST --> GRANTED : hlda = 1
    REQUEST --> IDLE : hết hạn và hlda = 0
    GRANTED --> GRANTED : Burst, còn word
    GRANTED --> YIELD_BUS : Cycle Stealing, ghi xong và còn word
    YIELD_BUS --> WAIT_DREQ : hlda = 0
    GRANTED --> FINISH : core_done_pulse hoặc core_abort_pulse
    FINISH --> IDLE : hlda = 0 và chưa có START mới
    FINISH --> WAIT_DREQ : task_start_pulse mới
```

FSM chốt chế độ tại thời điểm nhận tác vụ. Nếu lệnh mới tới khi đang ở `FINISH`, FSM tiếp nhận lệnh rồi đợi `hlda` xuống thấp trong `WAIT_DREQ`. Nhờ đó, xác nhận cấp bus còn sót từ lượt trước không thể cấp quyền cho tác vụ mới.

### Bảo vệ khi chờ cấp bus

Bộ đếm chỉ tính các cạnh lên trong `REQUEST`. Với `TIMEOUT_CYCLES=64`, nếu `hlda=1` ngay tại cạnh thứ 64, FSM vẫn nhận quyền vì kiểm tra phản hồi trước khi xét hết hạn. Nếu cả 64 cạnh đều chưa được cấp quyền, FSM hạ `hreq`, về `IDLE` và phát `bus_timeout_pulse` trong một chu kỳ. Mã lỗi ở cấp hệ thống là 3. Nếu timeout xảy ra khi xin lại bus, các word đã ghi thành công trước đó vẫn ở RAM.

Thời gian chờ `dreq` hoặc chờ `hlda` hạ không nằm trong cửa sổ 64 cạnh này. Sau khi được cấp bus, nếu RAM không phản hồi, Core xử lý theo cơ chế `MEM_TIMEOUT` trình bày ở Chương 4.

## 3.4. Phân xử khi CPU và DMAC cùng yêu cầu

Trọng tài dùng ba trạng thái. Ở `IDLE`, cả hai đường điều khiển RAM tích cực thấp đều ở mức 1. Nếu hai yêu cầu đến cùng lúc khi bus rảnh, trọng tài xét DMA trước. Ở `CPU`, một giao dịch đang chờ RAM giữ nguyên quyền cho đến cạnh hoàn tất. Nếu DMA đang chờ tại cạnh đó, trọng tài chuyển sang `DMA`. Ở `DMA`, trọng tài giữ `dma_hlda` cho đến khi DMAC hạ `dma_hreq`. Chỉ master được chọn mới nhận phản hồi sẵn sàng.

**Hình 3.4.** Thứ tự phục vụ khi truyền ba word và CPU luôn có yêu cầu. Mỗi cặp ngoặc biểu diễn một lượt sở hữu bus. Các khoảng bắt tay được lược bỏ.

```text
Burst           [CPU] [R1 W1  R2 W2  R3 W3] [CPU]
Cycle Stealing  [CPU] [R1 W1] [CPU] [R2 W2] [CPU] [R3 W3] [CPU]
```

Trong Burst, FSM giữ quyền qua các xung `word_done_pulse`. CPU có thể phải đợi đến cuối khối. Trong Cycle Stealing, mỗi lượt gồm cả đọc và ghi một word. Nếu CPU đang chờ khi DMA nhả bus, trọng tài chuyển thẳng từ `DMA` sang `CPU`. Nhờ bỏ qua bước xét ưu tiên ở `IDLE`, CPU được hoàn tất ít nhất một giao dịch trước khi DMAC được cấp lại, với điều kiện RAM có phản hồi.

Nếu CPU không yêu cầu, trọng tài trở về `IDLE`. Vì vậy hình 3.4 mô tả trường hợp có tranh chấp liên tục. Với khối một word, cả hai chế độ đều chỉ cần một lượt cấp quyền khi truyền thành công.

## 3.5. Kiểm chứng và kết quả đo

### Bảng 3.2. Đối chiếu yêu cầu với kiểm thử

| Yêu cầu | Ca thử | Dấu hiệu cần quan sát |
|---|---|---|
| RQ04 | T12 | CPU đang đọc với RAM chờ 5 chu kỳ. DMA chỉ được cấp quyền sau khi CPU hoàn tất. |
| RQ03 | T13 | Cấp tại cạnh 63 hoặc 64 đều hợp lệ. Nếu hết cạnh 64 vẫn chưa cấp, xung timeout kéo dài đúng một chu kỳ. |
| RQ04 | T19 | Hai chế độ ghi đúng dữ liệu. Khi CPU yêu cầu liên tục, có giao dịch CPU hoàn tất giữa các word ở Cycle Stealing. |

[Testbench M3](../../tb/tests/tb_bus_arb_unit.v) dùng mô hình Core và RAM tối giản để tách riêng hành vi phân xử. Khi đối chiếu bằng cách thay RAM nội bộ bằng [sync_ram_wait](../../tb/models/sync_ram_wait.v) trong bản chạy thử, cả ba ca đều đạt. T13 ở cấp này chỉ quan sát giao diện bus. Việc ánh xạ lỗi sang thanh ghi trạng thái thuộc kiểm thử toàn hệ thống.

### T19. Chi phí nhường bus giữa hai byte

Trong [DMAC_tb.v](../../tb/DMAC_tb.v), chạy riêng `+TEST_ID=19` trên phiên bản `ed86c3b` với CPU yêu cầu liên tục, RAM chờ một chu kỳ và nguồn `0x00`. Burst chép 16 byte tới `0x80` trong **70 chu kỳ**. Cycle Stealing chép cùng dữ liệu tới `0xA0` trong **175 chu kỳ**. Cả hai lần đều hoàn tất đúng dữ liệu, với `SB_ERR=0` và `MON_ERR=0`.

Cả hai chế độ cần 16 lượt đọc và 16 lượt ghi. Burst giữ bus qua cả khối, còn Cycle Stealing có 15 khoảng giữa các byte để CPU được phục vụ. Việc nhường và xin lại bus cùng thời gian phục vụ CPU làm tác vụ kéo dài thêm 105 chu kỳ trong ca thử này. Để đánh giá lợi ích đối với CPU, Bảng 3.3 dùng phép đo riêng trên khối 128 byte.

### Bảng 3.3. Ảnh hưởng của chế độ truyền đến CPU và thời gian hoàn tất khối

Dữ liệu lấy từ [benchmark_results.csv](../../results/benchmark/benchmark_results.csv), phiên bản `e20b65f`, với `LEN=128`, nguồn `0x00`, đích `0x80`, `ram_wait_cycles=1`. Cả bốn cấu hình đều hoàn tất 128 lần ghi. Các cột số dưới đây có đơn vị chu kỳ clock.

| Tải CPU | Chế độ | Thời gian tác vụ DMA | Tổng thời gian CPU chưa được cấp bus | Độ trễ lớn nhất của một yêu cầu CPU |
|---|---|---:|---:|---:|
| Liên tục | Burst | 518 | 516 | 517 |
| Liên tục | Cycle Stealing | 1 407 | 897 | 9 |
| Thưa | Burst | 518 | 512 | 513 |
| Thưa | Cycle Stealing | 1 405 | 131 | 5 |

Ba cột tương ứng với `dma_task_cycles`, `cpu_bus_stall_cycles` và `cpu_req_latency_max`. Bộ đếm stall chỉ tăng khi CPU yêu cầu nhưng chưa được cấp bus. Độ trễ của một yêu cầu tính từ khi phát yêu cầu đến khi giao dịch hoàn tất, bao gồm thời gian RAM phản hồi.

Với tải liên tục, chuyển từ Burst sang Cycle Stealing làm độ trễ lớn nhất của một yêu cầu CPU giảm từ **517 xuống 9 chu kỳ**, trong khi thời gian tác vụ DMA tăng từ **518 lên 1 407 chu kỳ**. CPU được phục vụ nhiều lần giữa các word nên từng lần chờ ngắn hơn. Tuy nhiên, CPU cũng phát thêm yêu cầu trong khoảng đo dài hơn. Tổng số chu kỳ chưa được cấp bus vì thế có thể tăng, như mức 516 lên 897 trong bảng.

Khi tăng thời gian chờ RAM lên 3 chu kỳ và vẫn giữ tải liên tục, độ trễ CPU cực đại lần lượt là **1 031 và 15 chu kỳ**. Tác vụ DMA tương ứng mất 1 032 và 1 921 chu kỳ. Các số liệu này thuộc cấu hình khác với T19 và Bảng 3.3.

Khi cần hoàn tất khối nhanh, Burst có lợi ở điểm đo này. Khi cần hạn chế thời gian một yêu cầu CPU phải chờ, Cycle Stealing phù hợp hơn. Giá trị 9 chu kỳ là kết quả quan sát với cấu hình trên. Độ trễ thực tế còn phụ thuộc vào thời gian phản hồi RAM và lịch yêu cầu của CPU. Chương 6 khảo sát các độ dài, tải và thời gian chờ khác.

## 3.6. Kết luận

Thiết kế dùng thanh ghi đệm để sao chép qua RAM một cổng và lấy cạnh ghi thành công làm ranh giới giữa các word. Việc giữ ngữ cảnh độc lập với quyền sở hữu bus cho phép thay đổi lịch phục vụ CPU mà vẫn giữ nguyên thứ tự sao chép. Chương 4 trình bày cách Core tạo các xung hoàn tất và giữ dữ liệu ổn định khi RAM yêu cầu chờ.

**Tài liệu thiết kế của nhóm.** [Quy tắc dữ liệu](../spec/01_SYSTEM_AND_DATA_RULES.md), [giao thức bus](../spec/03_BUS_AND_HANDSHAKE.md), [hợp đồng cổng](../spec/04_MODULE_INTERFACES.md) và [ma trận kiểm thử](../verification/01_TEST_MATRIX_T01_T20.md).
