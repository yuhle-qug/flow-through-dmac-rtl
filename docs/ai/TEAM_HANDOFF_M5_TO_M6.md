# Kế hoạch Bàn giao Tiến độ M5 → M6 (Nhóm 8 — Flow-Through DMAC)

> **Người lập:** `M5` — Lê Quang Huy (Nhóm trưởng)  
> **Cập nhật:** 2026-12-21 (trên cơ sở `main@87393bc` + nhánh `feat/m5-hardening-benchmark-handoff`)  
> **Mục tiêu:** Khớp đồng bộ phần còn thiếu của `M1..M4` để đóng băng RTL (`v1.0-final`), đạt **Demo 4/4 PASS**, hoàn thiện 6 chương báo cáo và biểu đồ thực nghiệm thật.

---

## 1. Tình trạng hiện tại toàn nhóm (Tóm tắt)

- Toàn bộ **12/12 file RTL/Model** của `M1..M4` và bộ hạ tầng kiểm chứng **`M5`** đã tích hợp thành công trên `main` (`87393bc`).
- Bộ regression cấp hệ thống đã gia cố theo 3 góp ý từ `M4` đạt **`PASS` 100%**:
  - `results/regression/regression_summary.csv`: **21/21 dòng `PASS`** (`DIRECTED_T01_T20` gồm `T14` biên `63/64` & `T15` 3 pha reset + `20` random seeds `202601..202620`), `Icarus Verilog 12.0 -g2012 -Wall` **`0` cảnh báo**.
  - `tb_m5_checkers_self_test.v`: bắt **9/9** lỗi tiêm vào (gồm core-level `INV-01`).
  - `results/benchmark/benchmark_results.csv`: **75/75 điểm đo thật** (`15` `C0_PIO` + `30` `C1_BURST` + `30` `C2_CYCLE_STEAL`).
- Unit test trên `main`: `M1` PASS (`3386 check`), `M3` PASS (`T12, T13, T19`), `M4` PASS (`30/30`).
- **Điểm chặn duy nhất còn lại ở RTL:** `run_live_demo.ps1` **PASS Step 1..3**, nhưng dừng ở **Step 4** (`[DEMO S4 FAIL] IRQ did not clear after W1C`) vì `rtl/Ctrl_reg_file.v` (`M2`) chưa cài đặt cơ chế **`STATUS W1C`**.

---

## 2. Việc cụ thể bàn giao cho từng thành viên

### `M2` — Đặng Thị Thùy Dương *(Ưu tiên CAO NHẤT — mở khóa Demo 4/4 & T18)*
- **Nhánh gợi ý:** `feat/m2-w1c-and-csr-unit` (tách từ `main` mới nhất).
- **Việc bắt buộc:**
  1. **Cài đặt `STATUS W1C` trong `rtl/Ctrl_reg_file.v`** (đúng `docs/spec/02_CSR_REGISTER_MAP.md`):
     - Khi CPU ghi vào địa chỉ `4'h7` (`REG_STATUS`):
       - `dbin_in[1] == 1`: xóa `done <= 1'b0`.
       - `dbin_in[2] == 1`: xóa `error <= 1'b0` và `error_code <= 3'd0`.
     - **Lưu ý độ ưu tiên cùng cạnh:** sự kiện phần cứng (`hw_done_pulse`, `hw_err_pulse`) ghi sau (hoặc ưu tiên hơn) thao tác `W1C` của CPU để không bao giờ nuốt mất ngắt/lỗi mới phát sinh đúng cạnh xóa.
     - Cho phép ghi `STATUS W1C` cả khi không ở trạng thái `START` (cân nhắc chính sách khi `busy == 1` theo đúng spec `02_CSR_REGISTER_MAP.md`).
  2. **Viết `tb/tests/tb_csr_unit.v`** kiểm thử tự động 7 ca `T01, T02, T06, T07, T16, T18, T20` (gồm cả W1C cùng cạnh với `hw_done_pulse`/`hw_err_pulse`) với `iverilog -g2012 -Wall` đạt `0` cảnh báo, exit `0`.
  3. **Soạn bản thảo Chương 2:** `docs/report/CH2_CSR_PROTOCOL_DRAFT.md`.
- **Tiêu chí xong:** `tb_csr_unit.v` PASS, `scripts/run_live_demo.ps1` chạy **PASS đủ 4/4 bước** (exit `0`).

### `M1` — Nguyễn Thị Minh Thúy *(Vẽ biểu đồ Chương 6 & merge Chương 1 vào `main`)*
- **Nhánh gợi ý:**
  - PR 1: Mở PR đưa nhánh `docs/m1-chapter1-draft` (commit `0466043`) **thẳng vào `main`** (lưu ý PR #3 trước đó merge nhầm vào `feat/m1-mem-adapter-ram`).
  - PR 2: `feat/m1-plot-benchmark-ch6` (tách từ `main` sau khi PR M5 merge).
- **Việc bắt buộc:**
  1. Merge bản nháp Chương 1 vào `main`.
  2. Đọc dữ liệu thật từ **`results/benchmark/benchmark_results.csv`** (đã có 75 dòng đủ `C0_PIO`, `C1_BURST`, `C2_CYCLE_STEAL` kèm `cpu_req_latency_avg`, `cpu_req_latency_max`) và viết **`scripts/plot_benchmark.py`** xuất tối thiểu 3 biểu đồ chuẩn báo cáo (lưu trong `results/benchmark/`):
     - Tổng chu kỳ / `cycles_per_word` theo `LEN` (`C0_PIO` vs `C1_BURST` vs `C2_CYCLE_STEAL`).
     - Thông lượng `throughput_bits_per_cyc` theo `ram_wait_cycles` (`0, 1, 3`).
     - Đánh đổi `cpu_req_latency_max` (và `avg`) vs `dma_task_cycles` giữa Burst và Cycle Stealing dưới tải CPU liên tục.
  3. Soạn bản thảo **Chương 6** (`docs/report/CH6_BENCHMARK_DRAFT.md`) phối hợp số liệu với `M5`.
- **Tiêu chí xong:** `python scripts/plot_benchmark.py` chạy sạch không lỗi, biểu đồ sinh trực tiếp từ CSV thật.

### `M3` — Nguyễn Đăng Hiếu *(Rà soát lại unit test & viết Chương 3)*
- **Nhánh gợi ý:** `docs/m3-chapter3-draft` (tách từ `main`).
- **Việc bắt buộc:**
  1. Xác nhận `tb/tests/tb_bus_arb_unit.v` biên dịch sạch với `tb/models/sync_ram_wait.v` bản chính thức của `M1` trên `main` (nếu có dùng stub nội bộ thì kiểm tra độ khớp; giữ `0` warning `-Wall`).
  2. Soạn bản thảo **Chương 3** (`docs/report/CH3_BUS_ARBITRATION_DRAFT.md`): đối sánh kiến trúc (`Flow-Through`, `Fly-by`, `Scatter-Gather`), bắt tay `HRQ`/`HLDA` 4 pha, chính sách chống đói CPU trong Cycle Stealing và trích số liệu thực tế từ `T19` / `benchmark_results.csv` (`Burst maxLat=517` vs `Cycle Stealing maxLat=9` ở `LEN=128, wait=1`).
- **Tiêu chí xong:** Có bản thảo Chương 3 trên `main`, không sửa file ngoài phạm vi `M3`.

### `M4` — Lê Tất Đức Mạnh *(Kiểm chứng chéo mutation sau hardening)*
- **Nhánh gợi ý:** Chỉ cập nhật `docs/ai/status/M4_manh.status.md` (hoặc chỉnh nhẹ `CH4_CORE_MICROARCH_DRAFT.md` nếu cần) trên một nhánh `docs/m4-recheck-hardening`.
- **Việc bắt buộc:**
  1. Kéo `main` sau khi PR M5 (`feat/m5-hardening-benchmark-handoff`) merge; xóa 4 file copy tạm của `M1` trong môi trường local nếu còn.
  2. Chạy lại `tb/tests/tb_core_wait.v` bằng bản chính thức trên `main` và chạy lại `scripts/run_regression.ps1`.
  3. *(Khuyến khích)* Thử cài lại **3 lỗi mutation** vào `Controller.v` (local, không commit!) để xác nhận top regression nay bắt đủ **3/3** (không nhường bus CS, `MEM_TIMEOUT` lệch 1 chu kỳ, reset giữa giao dịch) và ghi xác nhận vào `docs/ai/status/M4_manh.status.md`.

---

## 3. Thứ tự Merge PR khuyến nghị (tránh conflict)

```mermaid
flowchart LR
    P1["1. PR M5: feat/m5-hardening-benchmark-handoff"] --> P2["2. PR M2: W1C + tb_csr_unit.v"]
    P2 --> P3["3. M5 re-run regression + live demo (4/4 PASS)"]
    P3 --> P4["4. PR M1 (Ch.1 + plot_benchmark.py + Ch.6), M2 (Ch.2), M3 (Ch.3), M4 (recheck)"]
    P4 --> P5["5. M6: Ghép báo cáo cuối, Slide Beamer, tag v1.0-final"]
```

---

## 4. Mẫu tin nhắn ngắn gửi trực tiếp từng thành viên

- **Gửi M1 (Thúy):** *"M5 đã xuất xong `results/benchmark/benchmark_results.csv` (75 điểm thật, đủ `C0_PIO`/`C1_BURST`/`C2_CYCLE_STEAL`). Em giúp 2 việc: (1) mở PR đưa `docs/m1-chapter1-draft` (`0466043`) thẳng vào `main` (PR #3 trước bị merge nhầm vào `feat/m1`), (2) pull `main` mới nhất sau khi PR M5 merge rồi viết `scripts/plot_benchmark.py` + nháp Chương 6. Chi tiết ở `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`."*
- **Gửi M2 (Dương):** *"Toàn hệ thống regression đã PASS 21/21, riêng Live Demo Step 4 đang dừng vì `rtl/Ctrl_reg_file.v` chưa có `STATUS W1C` (`0x7`). Em ưu tiên mở PR bổ sung W1C (ưu tiên `hw_done_pulse`/`hw_err_pulse` nếu trùng cạnh) + `tb/tests/tb_csr_unit.v` (`T01, T02, T06, T07, T16, T18, T20`) + nháp Chương 2 nhé. Chi tiết ở `docs/ai/TEAM_HANDOFF_M5_TO_M6.md`."*
- **Gửi M3 (Hiếu):** *"RTL và unit test M3 đã chạy PASS ở cả mức unit lẫn top (`T12, T13, T19`). Em giúp soạn bản thảo Chương 3 (`docs/report/CH3_BUS_ARBITRATION_DRAFT.md`), có thể trích số liệu thật từ `results/benchmark/benchmark_results.csv` (Burst `maxLat=517` vs Cycle Steal `maxLat=9` ở `LEN=128, wait=1`)."*
- **Gửi M4 (Mạnh):** *"M5 đã bổ sung đủ 3 điểm em góp ý (core-level `INV-01`, `T14` biên `63/64`, `T15` 3 pha reset) và chạy PASS 100%. Sau khi PR M5 merge vào `main`, nhờ em kéo về chạy thử lại 3 mutation cục bộ (không commit) để xác nhận top regression đã bắt đủ 3/3 nhé!"*
