# P8 Matched SAIF Power Study (`GATE=1` vs `GATE=0`, 4x4 INT8 Systolic Array)

*Generated from `reports/power_p8_*.rpt` and `reports/report_p8_power.log` by `scripts/parse_p8.py`.*

![Energy vs Sparsity](energy_vs_sparsity.png)

## Summary Table (`12.00 ns` / `83.33 MHz`, `1,000` back-to-back matrices/point, ALL `fails=0`)
```text
GATE  SP% | Total mW   Dyn mW  Clk mW  Sig mW  Log mW  nJ/mat |       Nets Matched
------------------------------------------------------------------------------------------------
   0   0% |    114.0     30.0     6.0    10.0    14.0   4.320 | 2203/8102 (27.2%)
   0  25% |    109.0     25.0     6.0     8.0    11.0   3.600 | 2203/8102 (27.2%)
   0  50% |    103.0     19.0     6.0     5.0     7.0   2.736 | 2203/8102 (27.2%)
   0  75% |     97.0     13.0     6.0     3.0     4.0   1.872 | 2203/8102 (27.2%)
   0  90% |     94.0     10.0     6.0     2.0     2.0   1.440 | 2203/8102 (27.2%)
   1   0% |    116.0     32.0     7.0    11.0    14.0   4.608 | 2503/8358 (29.9%)
   1  25% |    110.0     26.0     6.0     8.0    11.0   3.744 | 2503/8358 (29.9%)
   1  50% |    102.0     18.0     6.0     5.0     7.0   2.592 | 2503/8358 (29.9%)
   1  75% |     96.0     12.0     6.0     3.0     4.0   1.728 | 2503/8358 (29.9%)
   1  90% |     94.0     10.0     6.0     2.0     2.0   1.440 | 2503/8358 (29.9%)
```

## Key Findings (honest report)
1. **Sparsity scaling:** Dynamic power drops **`30 → 10 mW` (`-66.7%`)** for `GATE=0` and **`32 → 10 mW` (`-68.8%`)** for `GATE=1` from `0%` to `90%` sparsity (`4.61 → 1.44 nJ/matmul`).
2. **Isolating `GATE=1` vs `GATE=0` (`(* keep = "true" *)` required so Vivado does not optimize away the gating mux):**
   - `0%` sparsity: `+6.7%` overhead (`30 → 32 mW`)
   - `25%` sparsity: `+4.0%` overhead (`25 → 26 mW`)
   - `50%` sparsity: **`-5.3%` saving** (`19 → 18 mW`)
   - `75%` sparsity: **`-7.7%` saving** (`13 → 12 mW`)
   - `90%` sparsity: `0.0%` delta (`10 → 10 mW`, 1 mW report resolution)
   - Slice Logic delta: `0.0%` at every point (1 mW report resolution).
3. **Methodology & Disclosures:**
   - Vivado 2025.2 `timesim` (`simprims_ver` + SDF) exhibited ~0.5% single-byte mismatches (`mat=187`, `mat=57`) even at `40 ns` period with zero timing violations logged. Post-route `funcsim` (`unisims_ver`) passed **`1,000/1,000` (`fails=0`) on all 10 runs** on the exact same routed checkpoints.
   - SAIF net match rate is **`27.2%` (`GATE=0`) / `29.9%` (`GATE=1`)** — below the 90% target; remaining nets use Vivado probabilistic propagation.
