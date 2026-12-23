# Sparse Systolic Array Accelerator

A Verilog-based parameterized `NxN` output-stationary systolic array for INT8 matrix multiplication. Implements **zero-gating** (operand isolation) inside each Processing Element (PE) to clamp multiplier inputs to zero on zero-valued or invalid cycles, with a configurable `GATE` parameter (`1` = gating enabled, `0` = ungated baseline) and registered `c_out` / `done` outputs.

---

## Project Highlights
* **Parameterized `NxN` Output-Stationary Core**: Configurable `N`, `K`, and `GATE`, 32-bit signed accumulators, saturating arithmetic-shift requantization, registered `c_out` & `done` outputs (breaking the `acc → requant → c_out` critical path), and fixed latency of **`2*N + K` cycles** (`12` for `4×4`, `24` for `8×8`, `48` for `16×16`).
* **True RTL-vs-Python Verification**:
  * `tb_systolic_array.v` (`4×4` & `8×8` × `GATE=0`/`1`): **ALL PASSED** (dense, sparse, `+127` / **`-128`** clamps, all-zero padding isolation, mid-run `start` ignore, mid-run reset recovery, `total_cycles` hold-after-`done`, 100 back-to-back random signed trials).
  * `golden_model.py` (drives actual Icarus Verilog RTL via `tb_golden_compare.v`): **`4×4` (100 RTL runs PASS, 12 cyc)**, **`8×8` (100 RTL runs PASS, 24 cyc)**, **`16×16` (20 RTL runs PASS, 48 cyc)**.
* **FPGA Post-Route Timing (Vivado 2025.2, Artix-7 `4×4 GATE=1`, `8.300 ns` = 120.48 MHz, ALL I/O timed)**: **WNS = `+0.184 ns`**, **WHS = `+0.058 ns`**, **0 / 3,640 failing endpoints**, **`no_input_delay = 0`**, **`no_output_delay = 0`**, **3,532 LUTs** (5.57%), **1,276 FFs** (1.01%), **0 DSPs**, **63.0 mW** vectorless dynamic power.
* **Sky130A ASIC Physical Design (`4×4 GATE=1`, LibreLane `sky130_run2`)**: **DRC/LVS clean; setup timing met at TT and FF, fails at SS** — reproduced directly from `asic_sky130/config.json`. **0** routing/Magic/KLayout DRC, **0** XOR, **0** LVS, **0** hold violations. Die area **620,466 µm²** (31,272 std cells). Setup WNS: **`+7.759 ns`** at `nom_tt` (~81.7 MHz), **`-1.871 ns`** at `max_ss` (~45.7 MHz). Power: **8.155 mW** (`nom_tt`, vectorless @ **50 MHz**).

---

## Throughput & Energy Summary (Peak vs. Effective)

| Platform | Size | Clock | Peak GOPS (`2×N²×f`) | Effective GOPS (`2×N³/(2N+K)×f`) | Power (vectorless) | Peak / Eff. GOPS/W |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Artix-7 (measured)** | `4×4` | **120.48 MHz** (closed) | **3.86 GOPS** | **1.29 GOPS** (12 cyc) | 63.0 mW (@ 120.48 MHz) | 61.2 / 20.4 (dyn.) |
| **Sky130A (measured)** | `4×4` | **50.0 MHz** (power clk) | **1.60 GOPS** | **0.533 GOPS** (12 cyc) | **8.155 mW** (@ 50 MHz) | 196.2 / 65.4 *(SS fails)* |
| Projection only | `8×8` | *un-synthesized* (@ 120.48 MHz) | 15.42 GOPS | 5.14 GOPS (24 cyc) | — | — |
| Projection only | `16×16` | *un-synthesized* (@ 120.48 MHz) | 61.69 GOPS | 20.56 GOPS (48 cyc) | — | — |

> `8×8` and `16×16` rows are **un-synthesized projections** only. Sky130A GOPS/W is a vectorless nominal estimate from a design that fails slow-corner (SS) timing at 50 MHz.

---

## ASIC Physical Design Status (Sky130A, `sky130_run2` from `asic_sky130/config.json`)
Status: **DRC/LVS clean; setup timing met at TT and FF, fails at SS.** Full details in [`AUDIT_REPORT.md`](AUDIT_REPORT.md) and `asic_sky130/metrics.json`.

| Metric | Value | Notes |
| :--- | :--- | :--- |
| **Routing / Magic DRC / KLayout DRC** | **0 / 0 / 0** | Clean |
| **Magic-vs-KLayout XOR / Netgen LVS** | **0 / 0** | Clean (0 device/net/property diffs) |
| **Die / Core Area** | **620,466 / 593,454 µm²** | 31,272 std cells (42.71% util) |
| **Setup WNS (`nom_tt_025C_1v80`)** | **+7.759 ns** @ 20 ns | ~81.7 MHz typical |
| **Setup WNS (`nom_ff_n40C_1v95`)** | **+10.710 ns** @ 20 ns | ~107.6 MHz fast |
| **Setup WNS (`max_ss_100C_1v60`)** | **-1.871 ns** @ 20 ns | **314** total setup violations (SS corners only) |
| **Hold WNS (`min_ff_n40C_1v95`)** | **+0.109 ns** | **0** hold violations across all 9 corners |
| **DRV Violations (worst / `nom_tt`)** | **3,685 / 123** slew, **5 / 0** cap, **4** fanout | From `metrics.json` |
| **Total Power (`nom_tt_025C_1v80`)** | **8.155 mW** | Vectorless @ **50 MHz** |

---

## Legacy Power Reports Warning
Old files in `reports/` (`power_dense.rpt`, `power_sparse.rpt`, `dense.saif`, `sparse.saif`) are **INVALID** — see [`reports/LEGACY_WARNING.md`](reports/LEGACY_WARNING.md). Prior `13.3%` / `33.3%` claims remain removed until a matched post-implementation `GATE=1` vs `GATE=0` SAIF sweep (Step 4) is completed.

---

## How to Run
```bash
# True RTL-vs-Python verification (4x4, 8x8, 16x16)
python golden_model.py

# Directed + random testbench (4x4 GATE=1)
iverilog -Ptb_systolic_array.N=4 -Ptb_systolic_array.K=4 -Ptb_systolic_array.GATE=1 \
  -o sim_4_1.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_4_1.vvp

# Re-run Vivado 2025.2 OOC synth + impl
vivado -mode batch -nojournal -nolog -source run_vivado.tcl

# Reproduce Sky130A run (from asic_sky130/)
cd asic_sky130 && librelane --run-tag sky130_run2 config.json
```

## Note on Terminology
This architecture uses **zero-gating** (operand isolation), not **zero-skipping** (latency is fixed regardless of sparsity).


## P8 Matched Post-Route SAIF Power Study (`evidence/p8/`)
**Gating saving is NOT demonstrated.** The ungated array (`GATE=0`) shows the same sparsity power drop as the gated array (`GATE=1`):
- **Sparsity scaling (`funcsim` SAIF, `12.00 ns`, `14` cyc/mat = `168 ns`, `1,000` mats/pt, ALL `fails=0`):** `GATE=0` drops **`30 → 10 mW` (`-66.7%`, `5.04 → 1.68 nJ/mat`)**; `GATE=1` drops **`32 → 10 mW` (`-68.8%`, `5.38 → 1.68 nJ/mat`)** from `0%` to `90%` sparsity. Slice Logic delta is `0.0%` at every point (1 mW resolution).
- **`GATE=1` vs `GATE=0` delta (isolated on identical workloads):** `+6.7%` (`0%`), `+4.0%` (`25%`), `-5.3%` (`50%`), `-7.7%` (`75%`), `0.0%` (`90%`).
- **Disclosure:** Post-implementation SDF timing simulation (`timesim`) is **NOT verified** (fails ~0.5% of matrices in `xsim` 2025.2 when `$sdf_annotate` is active; stripping `$sdf_annotate` passes `200/200`). SAIF net match rate is `27.2%` (`GATE=0`) / `29.9%` (`GATE=1`).

See [evidence/p8/README.md](evidence/p8/README.md) and [evidence/p8/energy_vs_sparsity.png](evidence/p8/energy_vs_sparsity.png).
