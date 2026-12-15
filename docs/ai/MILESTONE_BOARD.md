# Bảng Điều khiển Tiến độ Cấp Nhóm (`MILESTONE_BOARD`)

> **Quyền cập nhật:** Chỉ `M5 (Lê Quang Huy — Nhóm trưởng)` cập nhật file này khi gộp (merge) Pull Request vào nhánh `main` để tránh xung đột Git.  
> **Mốc hiện tại của nhánh `main`:** `M0 (Đã khóa kiến trúc & hợp đồng cổng) -> Đang mở M1 (Thiết kế các khối cơ sở)`

---

## 1. Trạng thái 7 Mốc Kỹ thuật (`M0..M6`)

| Mốc | Nội dung trọng tâm | Chủ trì chính | Trạng thái | Ghi chú / Điều kiện mở mốc tiếp |
|---|---|---|---|---|
| **M0** | Đặc tả kiến trúc, CSR, giao thức Bus & khóa cổng Verilog (`04_MODULE_INTERFACES.md`) | Cả nhóm (M5 chốt) | `DONE` | Đã khóa toàn bộ tên cổng, độ rộng bit và phân công 5 người |
| **M1** | Các khối cơ sở (`regn`, `counter_n`, `adapter`, `RAM 0-wait`) & luồng truyền cơ bản | M1, M2, M3, M4, M5 | `IN_PROGRESS` | Chờ PR đầu tiên của M1..M4 để ghép truyền thử 1 byte & 5 byte |
| **M2** | Giao thức bắt tay chịu độ trễ bộ nhớ (`Wait-State`) & `MEM_TIMEOUT` | M1, M4 | `PENDING` | Mở ngay khi `M1` biên dịch sạch |
| **M3** | Hoàn thiện thanh ghi `CSR (0x0..0x9)`, kiểm tra biên 9-bit, `W1C` & `IRQ` | M2 | `PENDING` | Có thể phát triển song song trên nhánh riêng của M2 |
| **M4** | Giao thức `HRQ`/`HLDA` cho Burst & Cycle Stealing, `BUS_TIMEOUT`, Arbiter & CPU model | M3, M5 | `PENDING` | Cần `M2` và `M3` unit tests xanh trước khi tích hợp full |
| **M5** | Scoreboard 256B, 7 Protocol Monitors, Regression `T01..T20` + 20 seeds & Benchmark CSV | M5, M1 | `PENDING` | Xuất `regression_summary.csv` & `benchmark_results.csv` thật |
| **M6** | Tổng hợp Báo cáo 6 chương, Slide Beamer & Kịch bản Demo 4 tình huống | Cả nhóm | `PENDING` | Đóng băng RTL (`v1.0-final`) trước khi xuất hình/bảng cuối |

---

## 2. Bảng Trạng thái Tích hợp Ma trận Kiểm thử `T01..T20` trên `main`

| Test ID | Tên ngắn | Chủ Unit Test | Unit Test | Top Regression (`main`) | Commit xác nhận |
|---|---|---|---|---|---|
| `T01` | Reset & CSR Readback | M2 | `TODO` | `TODO` | — |
| `T02` | `LEN = 0` No-op | M2 | `TODO` | `TODO` | — |
| `T03` | Single-word Copy (`LEN = 1`) | M4 | `TODO` | `TODO` | — |
| `T04` | Multi-word Copy (`LEN = 5`) | M4 | `TODO` | `TODO` | — |
| `T05` | Max Boundary Block (`LEN = 128`) | M4 | `TODO` | `TODO` | — |
| `T06` | 9-bit `RANGE` Overflow Reject | M2 | `TODO` | `TODO` | — |
| `T07` | Source/Dest `OVERLAP` Reject | M2 | `TODO` | `TODO` | — |
| `T08` | Data Patterns (`00/FF/AA/55/Addr`) | M1 | `TODO` | `TODO` | — |
| `T09` | Read Wait-State (`1, 2, 7` cycles) | M1 & M4 | `TODO` | `TODO` | — |
| `T10` | Write Wait-State (`1, 2, 7` cycles) | M1 & M4 | `TODO` | `TODO` | — |
| `T11` | Random Wait-State (20 Fixed Seeds) | M5 | `TODO` | `TODO` | — |
| `T12` | Delayed `HLDA` Grant | M3 | `TODO` | `TODO` | — |
| `T13` | `BUS_TIMEOUT` Recovery | M3 | `TODO` | `TODO` | — |
| `T14` | `MEM_TIMEOUT` Boundary (`N-1` vs `N`) | M4 | `TODO` | `TODO` | — |
| `T15` | Mid-Transaction `rst_n` Cancel | M4 | `TODO` | `TODO` | — |
| `T16` | Write/START Ignored While `BUSY` | M2 | `TODO` | `TODO` | — |
| `T17` | Back-to-Back Distinct Tasks | M5 | `TODO` | `TODO` | — |
| `T18` | `IRQ` Mask, `W1C` & Same-Edge Priority | M2 | `TODO` | `TODO` | — |
| `T19` | Burst vs Cycle Stealing CPU Contention | M3 | `TODO` | `TODO` | — |
| `T20` | Reserved CSR Read-Zero / Write-Ignore | M2 | `TODO` | `TODO` | — |
