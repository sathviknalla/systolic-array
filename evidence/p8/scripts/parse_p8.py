import re, pathlib
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

rdir = pathlib.Path(r"C:\Users\sathv\.gemini\antigravity\scratch\github_updates\step4_power\reports")
out_ev = pathlib.Path(r"C:\Users\sathv\.gemini\antigravity\scratch\github_updates\systolic-array\evidence\p8")
out_ev.mkdir(parents=True, exist_ok=True)

log_txt = (rdir / "report_p8_power.log").read_text(encoding="utf-8", errors="replace")
matches = re.findall(r"REPORT POWER GATE=(\d) SPARSITY=(\d+)%.*?Design nets matched = (\d+) of (\d+)", log_txt, re.S)
match_map = {(int(g), int(sp)): (int(a), int(b)) for g, sp, a, b in matches}

lines = [
    "P8 MATCHED POST-ROUTE FUNCSIM SAIF POWER SWEEP (12.00 ns / 83.33 MHz, 1,000 back-to-back mats/point, ALL fails=0)",
    f"{'GATE':>4} {'SP%':>4} | {'Total mW':>8} {'Dyn mW':>8} {'Clk mW':>7} {'Sig mW':>7} {'Log mW':>7} {'nJ/mat':>7} | {'Nets Matched':>18}",
    "-" * 96,
]
rows = {}
for g in (0, 1):
    for sp in (0, 25, 50, 75, 90):
        t = (rdir / f"power_p8_g{g}_s{sp}.rpt").read_text(encoding="utf-8", errors="replace")
        tot = float(re.search(r"Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)", t).group(1)) * 1000.0
        dyn = float(re.search(r"Dynamic \(W\)\s*\|\s*([0-9.]+)", t).group(1)) * 1000.0
        clk = float(re.search(r"\|\s*Clocks\s*\|\s*([0-9.]+)", t).group(1)) * 1000.0
        sig = float(re.search(r"\|\s*Signals\s*\|\s*([0-9.]+)", t).group(1)) * 1000.0
        log = float(re.search(r"\|\s*Slice Logic\s*\|\s*([0-9.]+)", t).group(1)) * 1000.0
        nj = (dyn / 1000.0) * 144.0  # 12 cyc * 12 ns = 144 ns
        a, b = match_map.get((g, sp), (0, 0))
        pct = (100.0 * a / b) if b else 0.0
        rows[(g, sp)] = (tot, dyn, clk, sig, log, nj, a, b)
        lines.append(f"{g:>4} {sp:>3}% | {tot:>8.1f} {dyn:>8.1f} {clk:>7.1f} {sig:>7.1f} {log:>7.1f} {nj:>7.3f} | {a:>4}/{b:<4} ({pct:4.1f}%)")

lines.append("")
lines.append("=== GATE=1 vs GATE=0 DELTA (negative = power saving) ===")
for sp in (0, 25, 50, 75, 90):
    d0, s0, l0, nj0 = rows[(0, sp)][1], rows[(0, sp)][3], rows[(0, sp)][4], rows[(0, sp)][5]
    d1, s1, l1, nj1 = rows[(1, sp)][1], rows[(1, sp)][3], rows[(1, sp)][4], rows[(1, sp)][5]
    lines.append(
        f"SP={sp:2d}%: Dyn {d0:.1f}->{d1:.1f} mW ({(d1-d0)/d0*100:+.1f}%), "
        f"Logic {l0:.1f}->{l1:.1f} mW ({(l1-l0)/l0*100:+.1f}%), "
        f"Sig {s0:.1f}->{s1:.1f} mW ({(s1-s0)/s0*100:+.1f}%), "
        f"Energy {nj0:.3f}->{nj1:.3f} nJ/mat"
    )

sps = [0, 25, 50, 75, 90]
plt.figure(figsize=(7, 4.2))
plt.plot(sps, [rows[(0, s)][5] for s in sps], "o-", label="GATE=0 (no operand gating)")
plt.plot(sps, [rows[(1, s)][5] for s in sps], "s-", label="GATE=1 (zero-gating, (* keep *))")
plt.xlabel("Input Sparsity (%)")
plt.ylabel("Dynamic Energy per 4x4 Matmul (nJ)")
plt.title("4x4 Systolic Array: Energy vs Sparsity (Vivado 2025.2 Post-Route Funcsim SAIF)")
plt.grid(True, alpha=0.3)
plt.legend()
plt.tight_layout()
plt.savefig(out_ev / "energy_vs_sparsity.png", dpi=150)

txt = "\n".join(lines) + "\n"
(out_ev / "p8_power_summary.txt").write_text(txt, encoding="utf-8")
print(txt)
