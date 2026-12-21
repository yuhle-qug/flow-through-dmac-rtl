# Bảng Điều khiển Tiến độ Cấp Nhóm (`MILESTONE_BOARD`)

> **Quyền cập nhật:** Chỉ `M5 (Lê Quang Huy — Nhóm trưởng)` cập nhật file này khi gộp (merge) Pull Request vào nhánh `main` để tránh xung đột Git.  
> **Mốc hiện tại:** `M0, M1, M2, M4 = DONE`; đang ở giai đoạn hoàn thiện `M3` (`STATUS W1C` & `tb_csr_unit.v` của M2), `M5` (đã xuất CSV, chờ M1 vẽ biểu đồ) và `M6` (báo cáo & demo).  
> **Commit cơ sở trên `main`:** `87393bc` (đã hợp nhất đủ 5/5 phân hệ M1..M5; nhánh hiện tại `feat/m5-hardening-benchmark-handoff` bổ sung 3 điểm hardening từ M4 + CSV thật + kế hoạch bàn giao).

---

## 1. Trạng thái 7 Mốc Kỹ thuật (`M0..M6`)

| Mốc | Nội dung trọng tâm | Chủ trì chính | Trạng thái | Ghi chú / Điều kiện mở mốc tiếp |
|---|---|---|---|---|
| **M0** | Đặc tả kiến trúc, CSR, giao thức Bus & khóa cổng Verilog (`04_MODULE_INTERFACES.md`) | Cả nhóm (M5 chốt) | `DONE` | Tag `v0.1-m0-spec-locked` (`72e6440`) |
| **M1** | Các khối cơ sở (`regn`, `counter_n`, `adapter`, `RAM 0-wait`) & luồng truyền cơ bản | M1, M2, M3, M4, M5 | `DONE` | Toàn bộ 12 file M1..M4 + `DMAC.v` đã hợp nhất trên `main` (`87393bc`); `tb_mem_subsys_unit` PASS 3386 check |
| **M2** | Giao thức bắt tay chịu độ trễ bộ nhớ (`Wait-State`) & `MEM_TIMEOUT` | M1, M4 | `DONE` | `tb_core_wait` PASS 30/30; top regression `T09, T10, T11, T14 (63/64 RD & WR), T15 (3 pha)` PASS |
| **M3** | Hoàn thiện thanh ghi `CSR (0x0..0x9)`, kiểm tra biên 9-bit, `W1C` & `IRQ` | M2 | `IN_PROGRESS` | Đã có `dmac_cfg_check.v` và `Ctrl_reg_file.v` cơ bản trên `main`; **cần bổ sung `STATUS W1C` (`0x7`) & `tb/tests/tb_csr_unit.v`** (đang làm `run_live_demo.ps1` dừng ở Step 4) |
| **M4** | Giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing, `BUS_TIMEOUT`, Arbiter & CPU model | M3, M5 | `DONE` | `tb_bus_arb_unit` PASS `T12, T13, T19`; core-level `INV-01` assertion đã thêm vào `dmac_monitors.v` |
| **M5** | Scoreboard 256B, 7 Protocol Monitors, Regression `T01..T20` + 20 seeds & Benchmark CSV | M5, M1 | `IN_PROGRESS` | `run_regression.ps1` (`21/21` dòng CSV) & `run_benchmark.ps1` (`75/75` dòng CSV) PASS; **chờ M1 viết/chạy `scripts/plot_benchmark.py`** và chạy lại `run_live_demo.ps1` sau PR W1C của M2 |
| **M6** | Tổng hợp Báo cáo 6 chương, Slide Beamer & Kịch bản Demo 4 tình huống | Cả nhóm | `IN_PROGRESS` | Đã có Ch.4 & Ch.5 trên `main`; Ch.1 đang nằm trên `docs/m1-chapter1-draft` (chưa merge `main`); chờ Ch.2, Ch.3, Ch.6 |

---

## 2. Bảng Trạng thái Tích hợp Ma trận Kiểm thử `T01..T20`

> Ghi nhận trên bản chạy thực tế với `Icarus Verilog 12.0 -g2012 -Wall` (`0` warning), commit nền `87393bc` + hardening trên nhánh `feat/m5-hardening-benchmark-handoff`.

| Test ID | Tên ngắn | Chủ Unit Test | Unit Test | Top Regression | Ghi chú / Trạng thái |
|---|---|---|---|---|---|
| `T01` | Reset & CSR Readback | M2 | `TODO (tb_csr_unit)` | `PASS` | Đã qua tại `DMAC_tb` |
| `T02` | `LEN = 0` No-op | M2 | `TODO (tb_csr_unit)` | `PASS` | Đã qua tại `DMAC_tb` |
| `T03` | Single-word Copy (`LEN = 1`) | M4 | `PASS (30/30)` | `PASS` | `8 cyc` (`wait=0, Burst`) |
| `T04` | Multi-word Copy (`LEN = 5`) | M4 | `PASS (30/30)` | `PASS` | `16 cyc` (`wait=0, Burst`) |
| `T05` | Max Boundary Block (`LEN = 128`) | M4 | `PASS (30/30)` | `PASS` | `262 cyc` (`wait=0, Burst`) |
| `T06` | 9-bit `RANGE` Overflow Reject | M2 | `TODO (tb_csr_unit)` | `PASS` | Bắt `ERROR_CODE=1`, 0 giao dịch |
| `T07` | Source/Dest `OVERLAP` Reject | M2 | `TODO (tb_csr_unit)` | `PASS` | Bắt `ERROR_CODE=2`, 0 giao dịch |
| `T08` | Data Patterns (`00/FF/AA/55/Addr`) | M1 | `PASS (3386 chk)` | `PASS` | Cả Burst và Cycle Stealing |
| `T09` | Read Wait-State (`1, 2, 7` cycles) | M1 & M4 | `PASS` | `PASS` | `wait=1, 2` và `T10 wait=7` |
| `T10` | Write Wait-State (`1, 2, 7` cycles) | M1 & M4 | `PASS` | `PASS` | `INV-03` giữ bất biến suốt stall |
| `T11` | Random Wait-State (20 Fixed Seeds) | M5 | — | `PASS (20/20)` | Seeds `202601..202620`, `SB_ERR=0, MON_ERR=0` |
| `T12` | Delayed `HLDA` Grant | M3 | `PASS` | `PASS` | Đã qua tại `tb_bus_arb_unit` & `DMAC_tb` |
| `T13` | `BUS_TIMEOUT` Recovery | M3 | `PASS` | `PASS` | Bắt `ERROR_CODE=3`, 0 giao dịch |
| `T14` | `MEM_TIMEOUT` Boundary (`63` vs `64`) | M4 | `PASS (30/30)` | `PASS` | Hardened: RD/WR stall `63` OK (`75 cyc`), `64` -> `ERR=4`, 0 late commit, recovery OK |
| `T15` | Mid-Transaction `rst_n` Cancel | M4 | `PASS (30/30)` | `PASS` | Hardened: RD-wait (`w=0`), WR-wait (`w=0`), CS Yield (`w=1`), recovery `14 cyc` |
| `T16` | Write/START Ignored While `BUSY` | M2 | `TODO (tb_csr_unit)` | `PASS (basic)` | Cần bổ sung kiểm tra tường minh trong `tb_csr_unit.v` & top nếu cần |
| `T17` | Back-to-Back Distinct Tasks | M5 | — | `PASS` | `T17_BACK2BACK_A` (`42 cyc`) & `B` (`70 cyc`) |
| `T18` | `IRQ` Mask, `W1C` & Same-Edge Priority | M2 | `TODO (tb_csr_unit)` | `BLOCKED (W1C)` | **`Ctrl_reg_file.v` chưa cài đặt `STATUS W1C`** (`DEMO S4 FAIL: IRQ did not clear after W1C`) |
| `T19` | Burst vs Cycle Stealing CPU Contention | M3 | `PASS` | `PASS` | `LEN=32, wait=1`: Burst `134 cyc / maxLat=133` vs CS `351 cyc / maxLat=9` |
| `T20` | Reserved CSR Read-Zero / Write-Ignore | M2 | `TODO (tb_csr_unit)` | `PASS` | `RES2`, `0xA` trả `0x00` |
