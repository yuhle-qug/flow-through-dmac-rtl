"""Vẽ 3 biểu đồ benchmark cho Chương 6 từ results/benchmark/benchmark_results.csv."""
from pathlib import Path
import sys

import matplotlib
matplotlib.use("Agg")  # chỉ lưu ra file PNG, không mở cửa sổ
import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
CSV = ROOT / "results" / "benchmark" / "benchmark_results.csv"
OUT = ROOT / "results" / "benchmark"
NAME = {"PIO": "PIO", "BURST": "Burst", "CYCLE_STEAL": "Cycle Stealing"}


def save(fig, name):
    fig.tight_layout()
    fig.savefig(OUT / name, dpi=200)
    plt.close(fig)
    print("Đã lưu", OUT / name)


def main():
    df = pd.read_csv(CSV)
    if (df["pass"] != 1).any():
        sys.exit("CSV có dòng pass=0, không vẽ.")  # trung thực: không vẽ số liệu từ lần chạy hỏng

    # Biểu đồ 1: số chu kỳ cho mỗi word theo LEN
    d = df[(df.ram_wait_cycles == 0) & df.cpu_workload.isin(["NONE", "SPARSE"])]
    fig, ax = plt.subplots()
    for mode, g in d.groupby("mode"):
        g = g.sort_values("len")
        ax.plot(g["len"], g["cycles_per_word"], marker="o", label=NAME[mode])
    ax.set_xscale("log", base=2)
    ax.set_xticks(sorted(d["len"].unique()), [str(x) for x in sorted(d["len"].unique())])
    ax.set_xlabel("LEN (số byte)")
    ax.set_ylabel("Chu kỳ / word")
    ax.legend()
    ax.grid(alpha=0.3)
    save(fig, "fig_cycles_per_word_vs_len.png")

    # Biểu đồ 2: độ trễ chờ bus lớn nhất của CPU khi CPU dùng bus liên tục
    d = df[(df.ram_wait_cycles == 0) & (df.cpu_workload == "CONTINUOUS")]
    t = d.pivot_table(index="len", columns="mode", values="cpu_req_latency_max")
    t = t.rename(columns=NAME)
    fig, ax = plt.subplots()
    t.plot(kind="bar", ax=ax, rot=0)
    ax.set_xlabel("LEN (số byte)")
    ax.set_ylabel("Độ trễ CPU lớn nhất (chu kỳ)")
    ax.grid(axis="y", alpha=0.3)
    save(fig, "fig_cpu_max_latency_vs_mode.png")

    # Biểu đồ 3: thông lượng theo số chu kỳ chờ của RAM
    d = df[(df["len"] == 128) & (df.cpu_workload == "SPARSE")]
    fig, ax = plt.subplots()
    for mode, g in d.groupby("mode"):
        g = g.sort_values("ram_wait_cycles")
        ax.plot(g["ram_wait_cycles"], g["throughput_bits_per_cyc"], marker="o", label=NAME[mode])
    ax.set_xticks([0, 1, 3])
    ax.set_xlabel("Số chu kỳ chờ của RAM")
    ax.set_ylabel("Thông lượng (bit / chu kỳ)")
    ax.legend()
    ax.grid(alpha=0.3)
    save(fig, "fig_throughput_vs_ram_wait.png")


if __name__ == "__main__":
    main()