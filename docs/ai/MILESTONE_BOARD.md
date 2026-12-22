# Bảng Điều khiển Tiến độ Cấp Nhóm (`MILESTONE_BOARD`)

> **Quyền cập nhật:** Chỉ `M5 (Lê Quang Huy — Nhóm trưởng)` cập nhật file này khi gộp (merge) Pull Request vào nhánh `main` để tránh xung đột Git.  
> **Mốc hiện tại:** `M0..M5 = DONE`; `M6 = IN_PROGRESS` (tổng hợp báo cáo, chốt slide và diễn tập demo).
>
> **Commit nghiệm thu M5 trên `main`:** `9ffa3fa`, có bản thảo Chương 1, Chương 6 và script cùng 3 biểu đồ benchmark từ các PR #11, #12, #13.

---

## 1. Trạng thái 7 Mốc Kỹ thuật (`M0..M6`)

| Mốc | Nội dung trọng tâm | Chủ trì chính | Trạng thái | Ghi chú / Điều kiện mở mốc tiếp |
|---|---|---|---|---|
| **M0** | Đặc tả kiến trúc, CSR, giao thức Bus & khóa cổng Verilog (`04_MODULE_INTERFACES.md`) | Cả nhóm (M5 chốt) | `DONE` | Tag `v0.1-m0-spec-locked` (`72e6440`) |
| **M1** | Các khối cơ sở (`regn`, `counter_n`, `adapter`, `RAM 0-wait`) & luồng truyền cơ bản | M1, M2, M3, M4, M5 | `DONE` | Toàn bộ 12 file M1..M4 + `DMAC.v` đã hợp nhất trên `main` (`87393bc`); `tb_mem_subsys_unit` PASS 3386 check |
| **M2** | Giao thức bắt tay chịu độ trễ bộ nhớ (`Wait-State`) & `MEM_TIMEOUT` | M1, M4 | `DONE` | `tb_core_wait` PASS 30/30; top regression `T09, T10, T11, T14 (63/64 RD & WR), T15 (3 pha)` PASS |
| **M3** | Hoàn thiện thanh ghi `CSR (0x0..0x9)`, kiểm tra biên 9-bit, `W1C` & `IRQ` | M2 | `DONE` | PR #10 (`c8ae76b`): `STATUS W1C` & `tb_csr_unit.v` **PASS 7/7** (`-g2012 -Wall`, 0 warning); `run_live_demo.ps1` **PASS 4/4 bước** |
| **M4** | Giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing, `BUS_TIMEOUT`, Arbiter & CPU model | M3, M5 | `DONE` | `tb_bus_arb_unit` PASS `T12, T13, T19`; core-level `INV-01` assertion đã thêm vào `dmac_monitors.v` |
| **M5** | Scoreboard 256B, 7 Protocol Monitors, Regression `T01..T20` + 20 seeds, CSV và biểu đồ benchmark | M5, M1 | `DONE` | Nghiệm thu `9ffa3fa`: 4/4 bộ unit test, 21/21 lượt regression và 4/4 bước demo PASS. Benchmark đạt 75/75 cấu hình. `scripts/plot_benchmark.py` sinh đủ 3 PNG từ CSV vừa chạy. |
| **M6** | Tổng hợp Báo cáo 6 chương, Slide Beamer & Kịch bản Demo 4 tình huống | Cả nhóm | `IN_PROGRESS` | Chương 1, 4, 5, 6 đã có trên `main`. Chờ bản thảo Chương 2 (M2) và Chương 3 (M3). Bản Beamer cục bộ có đủ 6 chương và kết luận (34 trang). Cần xác nhận nội dung từng phần, hoàn thiện bản nộp và diễn tập demo. |

> **Số liệu Chương 6 sau PR #15:** Đã xuất lại CSV từ `main@e20b65f`, đạt 75/75 cấu hình. Ở `LEN=128`, `w=3`, tải CPU liên tục, độ trễ CPU cực đại là 1031 chu kỳ với Burst và 15 chu kỳ với Cycle Stealing. Bản rà soát Chương 6 và slide đã đối chiếu với CSV mới, chờ nhóm tích hợp vào tài liệu chung.

---

## 2. Bảng Trạng thái Tích hợp Ma trận Kiểm thử `T01..T20`

> Chạy nghiệm thu ngày 2026-12-22 trên bản sao `main@9ffa3fa` với `Icarus Verilog 12.0 -g2012 -Wall` (0 cảnh báo cho bốn bộ unit test và regression). `run_regression.ps1`, `run_benchmark.ps1`, `run_live_demo.ps1 -NoVcd` và script vẽ biểu đồ đều thoát mã `0`. CSV đã commit ghi commit của lần chạy tạo ra từng file.

| Test ID | Tên ngắn | Chủ Unit Test | Unit Test | Top Regression | Ghi chú / Trạng thái |
|---|---|---|---|---|---|
| `T01` | Reset & CSR Readback | M2 | `PASS (7/7)` | `PASS` | Đã qua tại `tb_csr_unit` & `DMAC_tb` |
| `T02` | `LEN = 0` No-op | M2 | `PASS (7/7)` | `PASS` | Đã qua tại `tb_csr_unit` & `DMAC_tb` |
| `T03` | Single-word Copy (`LEN = 1`) | M4 | `PASS (30/30)` | `PASS` | `8 cyc` (`wait=0, Burst`) |
| `T04` | Multi-word Copy (`LEN = 5`) | M4 | `PASS (30/30)` | `PASS` | `16 cyc` (`wait=0, Burst`) |
| `T05` | Max Boundary Block (`LEN = 128`) | M4 | `PASS (30/30)` | `PASS` | `262 cyc` (`wait=0, Burst`) |
| `T06` | 9-bit `RANGE` Overflow Reject | M2 | `PASS (7/7)` | `PASS` | Bắt `ERROR_CODE=1`, 0 giao dịch |
| `T07` | Source/Dest `OVERLAP` Reject | M2 | `PASS (7/7)` | `PASS` | Bắt `ERROR_CODE=2`, 0 giao dịch |
| `T08` | Data Patterns (`00/FF/AA/55/Addr`) | M1 | `PASS (3386 chk)` | `PASS` | Cả Burst và Cycle Stealing |
| `T09` | Read Wait-State (`1, 2, 7` cycles) | M1 & M4 | `PASS` | `PASS` | `wait=1, 2` và `T10 wait=7` |
| `T10` | Write Wait-State (`1, 2, 7` cycles) | M1 & M4 | `PASS` | `PASS` | `INV-03` giữ bất biến suốt stall |
| `T11` | Random Wait-State (20 Fixed Seeds) | M5 | — | `PASS (20/20)` | Seeds `202601..202620`, `SB_ERR=0, MON_ERR=0` |
| `T12` | Delayed `HLDA` Grant | M3 | `PASS` | `PASS` | Đã qua tại `tb_bus_arb_unit` & `DMAC_tb` |
| `T13` | `BUS_TIMEOUT` Recovery | M3 | `PASS` | `PASS` | Bắt `ERROR_CODE=3`, 0 giao dịch |
| `T14` | `MEM_TIMEOUT` Boundary (`63` vs `64`) | M4 | `PASS (30/30)` | `PASS` | Hardened: RD/WR stall `63` OK (`75 cyc`), `64` -> `ERR=4`, 0 late commit, recovery OK |
| `T15` | Mid-Transaction `rst_n` Cancel | M4 | `PASS (30/30)` | `PASS` | Hardened: RD-wait (`w=0`), WR-wait (`w=0`), CS Yield (`w=1`), recovery `14 cyc` |
| `T16` | Write/START Ignored While `BUSY` | M2 | `PASS (7/7)` | `PASS` | Đã qua tại `tb_csr_unit` & `DMAC_tb` |
| `T17` | Back-to-Back Distinct Tasks | M5 | — | `PASS` | `T17_BACK2BACK_A` (`42 cyc`) & `B` (`70 cyc`) |
| `T18` | `IRQ` Mask, `W1C` & Same-Edge Priority | M2 | `PASS (7/7)` | `PASS` | `STATUS W1C` + ưu tiên cùng cạnh đã qua `tb_csr_unit` & **Demo Step 4 PASS** |
| `T19` | Burst vs Cycle Stealing CPU Contention | M3 | `PASS` | `PASS` | `LEN=32, wait=1`: Burst `134 cyc / maxLat=133` vs CS `351 cyc / maxLat=9` |
| `T20` | Reserved CSR Read-Zero / Write-Ignore | M2 | `PASS (7/7)` | `PASS` | `RES2`, `0xA` trả `0x00` |
