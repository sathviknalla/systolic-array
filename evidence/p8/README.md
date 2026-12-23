# P8 Matched SAIF Power Study (`GATE=1` vs `GATE=0`, 4x4 INT8 Systolic Array)

*Generated from `reports/power_p8_*.rpt` and `reports/report_p8_power.log` by `scripts/parse_p8.py`.*

![Energy vs Sparsity](energy_vs_sparsity.png)

## Summary Table (`12.00 ns` / `83.33 MHz`, `1,000` back-to-back matrices/point, ALL `fails=0`)
```text
GATE  SP% | Total mW   Dyn mW  Clk mW  Sig mW  Log mW  nJ/mat |       Nets Matched
------------------------------------------------------------------------------------------------
   0   0% |    114.0     30.0     6.0    10.0    14.0   5.040 | 2203/8102 (27.2%)
   0  25% |    109.0     25.0     6.0     8.0    11.0   4.200 | 2203/8102 (27.2%)
   0  50% |    103.0     19.0     6.0     5.0     7.0   3.192 | 2203/8102 (27.2%)
   0  75% |     97.0     13.0     6.0     3.0     4.0   2.184 | 2203/8102 (27.2%)
   0  90% |     94.0     10.0     6.0     2.0     2.0   1.680 | 2203/8102 (27.2%)
   1   0% |    116.0     32.0     7.0    11.0    14.0   5.376 | 2503/8358 (29.9%)
   1  25% |    110.0     26.0     6.0     8.0    11.0   4.368 | 2503/8358 (29.9%)
   1  50% |    102.0     18.0     6.0     5.0     7.0   3.024 | 2503/8358 (29.9%)
   1  75% |     96.0     12.0     6.0     3.0     4.0   2.016 | 2503/8358 (29.9%)
   1  90% |     94.0     10.0     6.0     2.0     2.0   1.680 | 2503/8358 (29.9%)
```

*Energy/matmul uses the actual `tb_saif_netlist.v` loop cadence of `14 cycles/matmul × 12.00 ns = 168 ns` (12 core compute cycles + 2 handshake cycles).*

## Key Findings (honest report)
**Gating saving is NOT demonstrated.** The ungated array (`GATE=0`) shows the same sparsity power drop as the gated array (`GATE=1`):
1. **Sparsity scaling:** Dynamic power drops **`30 → 10 mW` (`-66.7%`)** for `GATE=0` (`5.040 → 1.680 nJ/matmul`) and **`32 → 10 mW` (`-68.8%`)** for `GATE=1` (`5.376 → 1.680 nJ/matmul`) from `0%` to `90%` sparsity.
2. **Isolating `GATE=1` vs `GATE=0` (`(* keep = "true" *)` required so Vivado does not optimize away the gating mux):**
   - `0%` sparsity: `+6.7%` overhead (`30 → 32 mW`)
   - `25%` sparsity: `+4.0%` overhead (`25 → 26 mW`)
   - `50%` sparsity: `-5.3%` (`19 → 18 mW`, 1 mW resolution)
   - `75%` sparsity: `-7.7%` (`13 → 12 mW`, 1 mW resolution)
   - `90%` sparsity: `0.0%` delta (`10 → 10 mW`, 1 mW resolution)
   - Slice Logic delta: `0.0%` at every point (1 mW report resolution).
3. **Methodology & Disclosures (SDF timing simulation is NOT verified):**
   - Vivado 2025.2 `timesim` (`simprims_ver` + SDF) exhibited ~0.5% single-byte mismatches (`mat=187`, `mat=57`) even at `40 ns` period with zero timing violations logged. Stripping `$sdf_annotate` (`H1_simprims_nosdf`) made `simprims_ver` PASS `200/200` (`fails=0`), isolating the mismatch to `$sdf_annotate("build/dut_g0.sdf",,,,"tool_control")` back-annotation of `dut_g0.sdf` (`19,140` negative `SETUPHOLD` values) in `xsim` 2025.2.
   - Therefore post-implementation SDF timing simulation is **NOT** claimed as verified; the 10-point SAIF sweep used post-route `funcsim` (`unisims_ver`, all `1,000/1,000` `fails=0`).
   - SAIF net match rate is **`27.2%` (`GATE=0`) / `29.9%` (`GATE=1`)** — below the 90% target; remaining nets use Vivado probabilistic propagation.
