# Sparse Systolic Array Accelerator

A Verilog-based parameterized `NxN` output-stationary systolic array for INT8 matrix multiplication. Implements **zero-gating** (operand isolation) inside each Processing Element (PE) to clamp multiplier inputs to zero on zero-valued or invalid cycles, with a configurable `GATE` parameter (`1` = gating enabled, `0` = ungated baseline).

---

## Project Highlights
* **Parameterized `NxN` Output-Stationary Core**: Configurable `N`, `K`, and `GATE` parameters, 32-bit signed accumulators, saturating arithmetic-shift requantization, and fixed latency (`1 + (2N - 2) + K` cycles).
* **RTL Bug Fixes**: Fixed `total_cycles` continuing past `done` and ignoring spurious mid-run `start` pulses (`else if (load_en) total_cycles <= 1; else if (shift_en) total_cycles <= total_cycles + 1;`).
* **True RTL-vs-Python Verification**:
  * `tb_systolic_array.v` (`4×4` & `8×8` × `GATE=0`/`1`): **ALL PASSED** (dense, sparse, `+127` saturation, **`-128` clamp**, all-zero padding isolation, mid-run `start` ignore, mid-run reset recovery, `total_cycles` hold-after-`done`, 100 back-to-back random signed trials).
  * `golden_model.py` (drives actual Icarus Verilog RTL via `tb_golden_compare.v`): **`4×4` (100 RTL runs PASS)**, **`8×8` (100 RTL runs PASS)**, **`16×16` (20 RTL runs PASS)** — verifies every output byte, `total_cycles`, and `skip_count`.
* **Fresh FPGA Run (Vivado 2025.2, Artix-7 `4×4 GATE=1`, `8.30 ns` target + `1.5 ns` output delay)**: **WNS = `-2.139 ns`** (203 / 2,235 failing endpoints; **~95.8 MHz** realized Fmax vs. 120.48 MHz target), **WHS = `+0.014 ns`**, **3,542 LUTs**, **1,147 FFs**, **0 DSPs**, **65.0 mW** vectorless dynamic power (`no_output_delay = 0`; `no_input_delay = 258`).
* **Sky130A ASIC Physical Design (`4×4 GATE=1`, LibreLane)**: **DRC/LVS clean; setup timing met at TT and FF, fails at SS** — **0** routing/Magic/KLayout DRC, **0** XOR, **0** LVS, **0** hold violations. Die area **608,941 µm²** (30,744 std cells). Setup WNS: **`+5.132 ns`** at `nom_tt` (~67.3 MHz), **`-2.375 ns`** at `max_ss` (~44.7 MHz). Power: **7.379 mW** (`nom_tt`, vectorless @ **50 MHz**).

---

## Throughput & Energy Summary (Honest Peak vs. Effective)

| Platform | Size | Clock | Peak GOPS (`2×N²×f`) | Effective GOPS (over `1+2N-2+K` cyc) | Power (vectorless) | Peak GOPS/W | Effective GOPS/W |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Artix-7 (measured)** | `4×4` | 95.8 MHz (realized) | **3.07 GOPS** | **1.11 GOPS** (11 cyc) | 65.0 mW (@ 120.5 MHz) | *mismatch clock* | *mismatch clock* |
| **Sky130A (measured)** | `4×4` | **50.0 MHz** (power clk) | **1.60 GOPS** | **0.582 GOPS** (11 cyc) | **7.379 mW** (@ 50 MHz) | **216.8 GOPS/W** | **78.9 GOPS/W** |
| Projection only | `8×8` | *un-synthesized* | 12.26 GOPS @ 95.8 MHz | 3.56 GOPS (23 cyc) | — | — | — |
| Projection only | `16×16` | *un-synthesized* | 49.05 GOPS @ 95.8 MHz | 8.35 GOPS (47 cyc) | — | — | — |

> `8×8` and `16×16` rows are **un-synthesized architectural projections** only — not measured Fmax or power.

---

## ASIC Physical Design Status (Sky130A, LibreLane `Classic` flow)
Status: **DRC/LVS clean; setup timing met at TT and FF, fails at SS.** Full details in [`AUDIT_REPORT.md`](AUDIT_REPORT.md) and `asic_sky130/metrics.json`.

| Metric | Value | Notes |
| :--- | :--- | :--- |
| **Routing / Magic DRC / KLayout DRC** | **0 / 0 / 0** | Clean |
| **Magic-vs-KLayout XOR / Netgen LVS** | **0 / 0** | Clean (0 device/net/property diffs) |
| **Die / Core Area** | **608,941 / 581,558 µm²** | 30,744 std cells (42.59% util) |
| **Setup WNS (`nom_tt_025C_1v80`)** | **+5.132 ns** @ 20 ns | ~67.3 MHz typical |
| **Setup WNS (`nom_ff_n40C_1v95`)** | **+7.568 ns** @ 20 ns | ~80.4 MHz fast |
| **Setup WNS (`max_ss_100C_1v60`)** | **-2.375 ns** @ 20 ns | **689** total setup violations (SS corners only) |
| **Hold WNS (`min_ff_n40C_1v95`)** | **+0.105 ns** | **0** hold violations across all 9 corners |
| **DRV Violations (worst corner)** | **3,610** slew / **1** cap / **6** fanout | 236 slew / 0 cap @ `nom_tt` |
| **Total Power (`nom_tt_025C_1v80`)** | **7.379 mW** | Vectorless @ **50 MHz** |

---

## Legacy Power Reports Warning
Old files in `reports/` (`power_dense.rpt`, `power_sparse.rpt`, `dense.saif`, `sparse.saif`) are **INVALID** — see [`reports/LEGACY_WARNING.md`](reports/LEGACY_WARNING.md). They matched ~15% of nets over 155 ns and compared different workloads. Prior `13.3%` / `33.3%` claims remain removed until a matched post-implementation `GATE=1` vs `GATE=0` SAIF sweep (Step 4) is completed.

---

## Repository Structure
```text
├── systolic_array.v       # Top-level NxN array (N, K, GATE)
├── pe_cell.v              # Processing Element with configurable zero-gating
├── cycle_ctrl.v           # FSM (IDLE -> LOAD -> COMPUTE -> DRAIN)
├── shiftbuf.v             # Kung 2D skew buffers
├── requant_unit.v         # Arithmetic shift right + INT8 saturation clamp
├── skip_counter.v         # Zero-gating pulse aggregation tree
├── tb_systolic_array.v    # Directed + 100 random signed testbench
├── tb_golden_compare.v    # Vector-driven RTL testbench for golden_model.py
├── golden_model.py        # True RTL-vs-Python verifier (4x4, 8x8, 16x16)
├── constraints.xdc        # Vivado constraint (8.30 ns + 1.5 ns output delay)
├── run_vivado.tcl         # Reproducible Vivado 2025.2 OOC script
├── reports/               # Fresh Vivado 2025.2 reports + LEGACY_WARNING.md
├── asic_sky130/           # LibreLane config.json (fixed dir::../), metrics.json, SDC
├── AUDIT_REPORT.md        # Full factual audit report
└── README.md              # Project documentation
```

## How to Run
```bash
# True RTL-vs-Python golden verification (4x4, 8x8, 16x16)
python golden_model.py

# Directed + random testbench (example: 4x4 GATE=1)
iverilog -Ptb_systolic_array.N=4 -Ptb_systolic_array.K=4 -Ptb_systolic_array.GATE=1 \
  -o sim_4_1.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_4_1.vvp

# Re-run Vivado 2025.2 OOC synth + impl
vivado -mode batch -nojournal -nolog -source run_vivado.tcl
```

## Note on Terminology
This architecture uses **zero-gating** (operand isolation), not **zero-skipping** (latency is fixed regardless of sparsity).
