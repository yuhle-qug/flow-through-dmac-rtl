# Bảng Phân công Tổng thể, Quyền Sở hữu File & Lịch trình 4 Tuần (Nhóm 8)

Tài liệu này điều phối sự phối hợp giữa **5 thành viên Nhóm 8** sao cho:
1. **100% thành viên đều trực tiếp lập trình module Verilog trong `rtl/` và `tb/`** (đáp ứng yêu cầu bắt buộc khi bảo vệ cá nhân trước giảng viên).
2. **Không có hai thành viên nào cùng sửa chung một file RTL** (loại bỏ xung đột code trên GitHub).
3. **Mọi module RTL đều có người review chéo khác với người viết** để đảm bảo tính khách quan giữa thiết kế và kiểm chứng.

---

## 1. Danh sách 5 Thành viên & Ma trận Sở hữu Công việc

| Mã | Họ và Tên | Chuyên trách Kỹ thuật | Sở hữu RTL (`rtl/`) | Sở hữu Mô phỏng / Script (`tb/`, `scripts/`) | Người Review Chéo | Phần Báo cáo & Slide |
|---|---|---|---|---|---|---|
| **M1** | **Nguyễn Thị Minh Thúy** | Phần tử tuần tự, Memory Bus Adapter & Phân tích Hiệu năng | `regn.v`<br>`counter_n.v`<br>`dmac_mem_adapter.v` | `tb/models/sync_ram_wait.v`<br>`tb/tests/tb_mem_subsys_unit.v`<br>`scripts/plot_benchmark.py` | **M4** review RTL<br>**M5** review RAM/Plot | **Chương 1**, **Chương 6**, `GLOSSARY.md`, Tài liệu tham khảo |
| **M2** | **Đặng Thị Thùy Dương** | Thanh ghi CSR, Kiểm tra Biên 9-bit & Hệ thống Ngắt (`W1C`/`IRQ`) | `dmac_cfg_check.v`<br>`Ctrl_reg_file.v` | `tb/tests/tb_csr_unit.v` (`T01, T02, T06, T07, T16, T18, T20`) | **M5** review CSR | **Chương 2** (Nguyên lý, Mode truyền, Register Map & IRQ) |
| **M3** | **Nguyễn Đăng Hiếu** | Giao thức Chiếm quyền Bus (`HRQ`/`HLDA`), Timeout Bus & Trọng tài | `dma_bus_interface.v` | `tb/models/bus_arbiter.v`<br>`tb/models/cpu_bus_master.v`<br>`tb/tests/tb_bus_arb_unit.v` (`T12, T13, T19`) | **M4** review Interface<br>**M5** review Arbiter | **Chương 3** (Các kiến trúc DMAC & Giao thức Trọng tài Bus) |
| **M4** | **Lê Tất Đức Mạnh** | Vi kiến trúc Lõi Flow-Through, Wait-State FSM & Bảo toàn Ngữ cảnh | `datapath.v`<br>`Controller.v`<br>`core.v` | `tb/tests/tb_core_wait.v` (`T03..T05, T09..T11, T14, T15`) | **M1** & **M3** review Core | **Chương 4** (Vi kiến trúc Datapath, FSM Wait-State & Timing) |
| **M5** | **Lê Quang Huy** *(Nhóm trưởng)* | Tích hợp Cấp cao (`DMAC.v`), Scoreboard 256B, Monitors & Regression | `DMAC.v` | `tb/checkers/dmac_scoreboard.v`<br>`tb/checkers/dmac_monitors.v`<br>`tb/DMAC_tb.v`, `scripts/run_*.ps1` | **M2** & **M4** review Top/TB | **Chương 5**, **Kết luận & Phụ lục**, Tổng hợp Báo cáo, Slide & Demo |

---

## 2. Lịch trình Phối hợp 4 Tuần (Chạy qua 7 Mốc `M0..M6`)

```mermaid
flowchart LR
    W1["Tuần 1: M0 + M1 (Khóa cổng & Khối cơ sở 0-wait)"] --> W2["Tuần 2: M2 + M3 (Wait-State Core & CSR/IRQ)"]
    W2 --> W3["Tuần 3: M4 + M5 (Arbiter, Burst/Cycle Stealing & Regression T01..T20)"]
    W3 --> W4["Tuần 4: M6 (Benchmark CSV/Biểu đồ, Báo cáo 6 Chương, Slide & Demo)"]
```

| Tuần | Mốc mục tiêu | Công việc song song của 5 thành viên | Điểm đồng bộ cuối tuần (Sync Gate) |
|---|---|---|---|
| **Tuần 1** | **M0 & M1** | • **Cả nhóm:** Đọc và chốt `04_MODULE_INTERFACES.md`.<br>• **M1:** Viết `regn.v`, `counter_n.v`, `dmac_mem_adapter.v`, `sync_ram_wait.v` (0-wait trước) + nháp Chương 1.<br>• **M2:** Viết `dmac_cfg_check.v` + khung đọc/ghi cơ bản `Ctrl_reg_file.v` + nháp Chương 2.<br>• **M3:** Viết khung `dma_bus_interface.v` (chế độ Burst cơ bản) + nháp Chương 3.<br>• **M4:** Viết `datapath.v` và luồng đọc-đệm-ghi cơ bản trong `Controller.v` / `core.v`.<br>• **M5:** Dựng khung `DMAC.v`, `dmac_scoreboard.v` và script biên dịch mẫu. | Ghép thử truyền 1 byte & 5 byte ở chế độ 0-wait chạy `PASS` đầu tiên trên nhánh `main`. |
| **Tuần 2** | **M2 & M3** | • **M1:** Mở rộng `sync_ram_wait.v` hỗ trợ `cfg_latency` (`0..15`) và hủy giao dịch treo; viết `tb_mem_subsys_unit.v`.<br>• **M2:** Hoàn thiện `Ctrl_reg_file.v` (`COMMAND.START`, khóa `BUSY`, `STATUS` W1C, `IRQ`, ưu tiên cạnh trùng) + `tb_csr_unit.v`.<br>• **M3:** Bổ sung `BUS_TIMEOUT` và chu trình nhả/xin lại bus cho **Cycle Stealing** vào `dma_bus_interface.v`.<br>• **M4:** Nâng cấp `Controller.v` chịu Wait-State (`req_valid`/`resp_ready`), giữ ngữ cảnh khi yield bus và `MEM_TIMEOUT` + `tb_core_wait.v`.<br>• **M5:** Viết `dmac_monitors.v` kiểm tra 7 bất biến (`INV-01..INV-07`). | Tất cả Unit Test riêng của `M1, M2, M3, M4` đều đạt `PASS` độc lập. |
| **Tuần 3** | **M4 & M5** | • **M3:** Hoàn tất `bus_arbiter.v` (chống đói CPU) và `cpu_bus_master.v` (đo `cpu_stall`, mô hình `PIO`) + `tb_bus_arb_unit.v`.<br>• **M5:** Ghép hoàn chỉnh `DMAC.v` + `DMAC_tb.v`, chạy toàn bộ `T01..T20` và 20 random seeds qua `run_regression.ps1`; hoàn tất `run_benchmark.ps1` xuất CSV.<br>• **M1:** Viết `plot_benchmark.py` sinh 3 biểu đồ thực nghiệm từ CSV thật.<br>• **M2, M3, M4:** Cập nhật Chương 2, 3, 4 khớp 100% với RTL đã pass regression. | `run_regression.ps1` đạt `20/20 PASS` + `20/20 seeds PASS`; có file `benchmark_results.csv` thật. |
| **Tuần 4** | **M6** | • **M1 & M5:** Hoàn thiện Chương 5, Chương 6, Kết luận, Phụ lục và kiểm tra bảng truy vết `RQ01..RQ05`.<br>• **Cả nhóm:** Đọc chéo toàn bộ báo cáo, ráp Slide Beamer, diễn tập Kịch bản Demo 4 bước và ôn bộ câu hỏi vấn đáp cá nhân. | Đóng băng mã nguồn (Tag `v1.0-final`), sẵn sàng nộp báo cáo và bảo vệ. |

---

## 3. Quy ước Đặt tên Nhánh & Pull Request trên GitHub

- **Nhánh chính (`main`):** Luôn ở trạng thái biên dịch sạch; chỉ gộp code qua Pull Request.
- **Tên nhánh làm việc của từng thành viên:**
  - `feat/m1-mem-adapter-ram`, `feat/m1-benchmark-plots`
  - `feat/m2-csr-and-validator`
  - `feat/m3-bus-interface-arbiter`
  - `feat/m4-core-waitstate-fsm`
  - `feat/m5-top-scoreboard-regression`
- **Quy tắc tạo PR:** Mỗi PR phải kèm kết quả chạy `iverilog`/`vvp` của module đó và bản cập nhật file `docs/ai/status/M<x>_*.status.md` của chính tác giả PR.
