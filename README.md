# Sparse Systolic Array Accelerator

A Verilog-based parameterized `NxN` output-stationary systolic array for INT8 matrix multiplication. It implements **zero-gating** (operand isolation) inside each Processing Element (PE) to clamp multiplier inputs to zero on zero-valued or padding cycles, and includes a configurable `GATE` parameter (`1` = gating enabled, `0` = ungated baseline) for apples-to-apples power comparisons.

---

## Project Highlights
* **Parameterized `NxN` Output-Stationary Architecture**: Supports configurable `N`, `K`, and `GATE` parameters with 32-bit signed accumulators (no overflow risk for 4-term or larger INT8 sums) and saturating arithmetic-shift requantization.
* **Zero-Gating (Operand Isolation)**: Forces multiplier inputs to `8'sd0` when either operand is zero or invalid (`valid=0`), leaving cycle latency unchanged (`1 + (2N - 2) + K` cycles).
* **Self-Checking Verification**: Verified with Icarus Verilog across `4x4` and `8x8` configurations with both `GATE=1` and `GATE=0` — covering dense, sparse, saturation (`+127*+127`), extreme negative (`-128*-128`, `-128*+127`), all-zero padding isolation, mid-run reset recovery, `total_cycles` stability after `done`, and 100 back-to-back random signed trials per configuration (`0` mismatches).
* **Python Golden Model & Sweep**: `golden_model.py` validates random signed matrices across `4x4`, `8x8`, and `16x16` sizes and reports cycle latency and peak throughput.
* **Artix-7 FPGA Implementation**: Closed post-route timing in Vivado 2025.2 (`xc7a100tcsg324-1`) at 120.48 MHz (WNS `+0.101 ns`) using 3,538 LUTs, 1,146 FFs, and 0 DSPs (fabric multipliers for per-input gating).

---

## Verification & Parameter Sweep

### Icarus Verilog Simulation Results
| Config | Directed Tests | Random Signed Trials | Latency (cycles) | Result |
| :--- | :--- | :--- | :--- | :--- |
| `4x4, GATE=1` | Dense, Sparse, Sat, Pad, `-128`, Reset | 100 (back-to-back) | 11 | PASS |
| `4x4, GATE=0` | Dense, Sparse, Sat, Pad, `-128`, Reset | 100 (back-to-back) | 11 | PASS |
| `8x8, GATE=1` | Dense, Sparse, Sat, Pad, `-128`, Reset | 100 (back-to-back) | 23 | PASS |
| `8x8, GATE=0` | Dense, Sparse, Sat, Pad, `-128`, Reset | 100 (back-to-back) | 23 | PASS |

### Theoretical Parameter Sweep (Peak @ 120.48 MHz)
| Size | MACs | Latency (cycles) | Peak GOPS (2 ops/MAC/cycle) | Python Golden Model |
| :--- | :--- | :--- | :--- | :--- |
| `4x4` | 64 | 11 | 3.86 | PASS (100 rand) |
| `8x8` | 512 | 23 | 15.42 | PASS (100 rand) |
| `16x16` | 4096 | 47 | 61.69 | PASS (100 rand) |

---

## Synthesis & Implementation Metrics (Prior 4x4 OOC Run)
Synthesized and implemented Out-Of-Context (OOC) in **Vivado 2025.2** on Xilinx Artix-7 (`xc7a100tcsg324-1`). Reports are in `reports/`.

| Metric | Result | Target Device |
| :--- | :--- | :--- |
| **Maximum Frequency** | 120.48 MHz (Constraint: 8.30 ns) | `xc7a100tcsg324-1` |
| **Setup Slack (WNS)** | +0.101 ns | Target: 8.30 ns |
| **Logic Utilization** | 3,538 Slice LUTs | Artix-7 |
| **Register Utilization** | 1,146 Slice Registers | Artix-7 |
| **DSP Utilization** | 0 DSPs (LUT-mapped) | Artix-7 |

### Power Analysis Status (Needs Re-Measurement)
The legacy `reports/power_dense.rpt` and `reports/power_sparse.rpt` compared **different workloads** (dense vs. sparse) rather than `GATE=1` vs. `GATE=0` on the **same** sparse workload, and the SAIF matched only ~15% of post-implementation nets. Prior headline percentages (`13.3%` dynamic / `33.3%` logic) have been **removed** until a full post-implementation SAIF comparison of `GATE=1` vs. `GATE=0` over thousands of cycles on identical sparse input data is run.

---

## ASIC Physical Design (Sky130A, LibreLane / OpenLane 2, `4x4 GATE=1`)
Full RTL-to-GDSII signoff completed using **LibreLane** (Yosys `0.62`, OpenROAD `dcf36133a`, Magic, Netgen, KLayout `0.30.7`) on **Sky130A (`sky130_fd_sc_hd`)**. Full audit details in [`AUDIT_REPORT.md`](AUDIT_REPORT.md) and raw metrics in `asic_sky130/`.

| Metric | Result | Notes |
| :--- | :--- | :--- |
| **Routing / Magic DRC / KLayout DRC** | **0 / 0 / 0** | PASS |
| **Magic-vs-KLayout XOR / Netgen LVS** | **0 / 0** | PASS (0 device/net/property diffs) |
| **Die / Core Area** | **608,941 µm²** / **581,558 µm²** | 30,744 std cells (42.59% util) |
| **Setup WNS (`nom_tt_025C_1v80`)** | **+5.132 ns** @ 20 ns | **~67.3 MHz** typical (~2.15 GOPS peak) |
| **Setup WNS (`max_ss_100C_1v60`)** | **-2.375 ns** @ 20 ns | **~44.7 MHz** worst-case SS |
| **Hold WNS (`min_ff_n40C_1v95`)** | **+0.105 ns** | **0** hold violations across all 9 corners |
| **Total Power (`nom_tt_025C_1v80`)** | **7.379 mW** | 4.921 mW internal, 2.457 mW switching, 612.3 nW leakage (vectorless) |
| **GDSII** | `systolic_array.gds` (41.80 MB) | SHA256: `13badb37b656bd1a...15cf3e3` |

---

## Repository Structure
```text
|-- systolic_array.v      # Top-level NxN array (parameters: N, K, GATE)
|-- pe_cell.v             # Processing Element with configurable zero-gating (GATE)
|-- cycle_ctrl.v          # FSM sequencing (IDLE -> LOAD -> COMPUTE -> DRAIN)
|-- shiftbuf.v            # Kung 2D skew buffers
|-- requant_unit.v        # Arithmetic shift right and INT8 saturation clamp
|-- skip_counter.v        # Zero-gating pulse aggregation tree
|-- tb_systolic_array.v   # Self-checking testbench (parameterized N, K, GATE)
|-- golden_model.py       # Python golden model and 4x4/8x8/16x16 sweep
|-- reports/              # Legacy Vivado OOC implementation reports
|-- README.md             # Project documentation
```

## How to Run & Simulate (Icarus Verilog)
```bash
# 4x4 with zero-gating enabled
iverilog -Ptb_systolic_array.N=4 -Ptb_systolic_array.K=4 -Ptb_systolic_array.GATE=1 \
  -o sim_4_1.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_4_1.vvp

# 4x4 ungated baseline
iverilog -Ptb_systolic_array.N=4 -Ptb_systolic_array.K=4 -Ptb_systolic_array.GATE=0 \
  -o sim_4_0.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_4_0.vvp

# 8x8 with zero-gating enabled
iverilog -Ptb_systolic_array.N=8 -Ptb_systolic_array.K=8 -Ptb_systolic_array.GATE=1 \
  -o sim_8_1.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_8_1.vvp

# Python golden model sweep (4x4, 8x8, 16x16)
python golden_model.py
```

## Note on Terminology
This architecture uses **zero-gating** (operand isolation to suppress switching power), not **zero-skipping** (cycle latency is fixed regardless of sparsity).
