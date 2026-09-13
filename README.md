# Sparse Systolic Array Accelerator

A Verilog-based parameterized `NxN` output-stationary systolic array designed to accelerate INT8 Matrix Multiplication. This architecture specifically targets sparse workloads by implementing **operand isolation** within the Processing Elements (PEs) to drastically reduce dynamic switching power when multiplying zeroes.

---

## 🎯 Project Highlights
* **Architected a parameterized NxN output-stationary systolic array with zero-skipping PEs for INT8 matrix multiply, using operand isolation to force multiplier inputs to zero on skip/padding cycles.**
* **Validated correctness against an embedded Verilog native golden model across 4 trials spanning 0-100% sparsity, achieving 0 output mismatches with exact skip-count tracking.**
* **Closed post-route timing on Xilinx Artix-7 at 120 MHz using 3,538 LUTs and 1,146 FFs (5.6% LUT utilization), implementing multipliers in fabric logic rather than DSP macros to enable fine-grained input gating.**
* **Estimated dynamic power impact via SAIF-based switching analysis in Vivado, measuring a 13.3% dynamic power reduction (33.3% logic power) on sparse vs. dense workloads from operand isolation.**

---

## 🏗️ Architecture Diagram

The core implements a classic 2D systolic array with an added intelligence layer: pre-skewing data buffers and operand-isolating PEs.

```mermaid
flowchart LR
    subgraph Buffers [Pre-Skewing Shift Buffers]
        direction TB
        B0[Row 0 Delay: 0]
        B1[Row 1 Delay: 1]
        B2[Row 2 Delay: 2]
        B3[Row 3 Delay: 3]
    end

    subgraph Array [NxN PE Grid]
        direction TB
        PE00[PE 0,0] --- PE01[PE 0,1] --- PE02[PE 0,2] --- PE03[PE 0,3]
        PE10[PE 1,0] --- PE11[PE 1,1] --- PE12[PE 1,2] --- PE13[PE 1,3]
        PE20[PE 2,0] --- PE21[PE 2,1] --- PE22[PE 2,2] --- PE23[PE 2,3]
        PE30[PE 3,0] --- PE31[PE 3,1] --- PE32[PE 3,2] --- PE33[PE 3,3]
    end
    
    subgraph Post [Post-Processing]
        REQ[Requantization & Clamping]
        SKP[Skip Aggregation Tree]
    end

    Buffers -- "Skewed A (Activations)" --> Array
    Array -- "Accumulated C" --> REQ
    Array -. "Skip Pulses" .-> SKP
```

### Architectural Features
* **Output Stationary Dataflow**: The accumulator (C) remains fixed inside the PE while Activations (A) flow horizontally and Weights (B) flow vertically. This minimizes partial sum movement.
* **Hardware Skewing Buffer**: A matrix cannot be fed flat into a systolic array. The `shiftbuf.v` module implements the Kung 2D skew, automatically delaying row `i` and column `j` by `i+j` cycles.
* **Operand Isolation**: When an incoming activation or weight is `0`, or when the pipeline is pushing dummy padding bubbles, the PE's multiplier inputs are physically clamped to `8'sd0` using an internal gate (`do_mac ? a_in : 8'sd0`). This stops downstream toggle activity entirely.
* **LUT-Mapped Multipliers**: The design explicitly avoids monolithic DSP48E1 hard macros, forcing Vivado to synthesize multipliers using fabric LUTs. This allows the operand isolation gating logic to be applied at a fine-grained, per-input level, maximizing power savings.

---

## 📊 Synthesis & Performance Metrics
The design was synthesized and implemented Out-Of-Context (OOC) on **Vivado 2025.2**. Official Vivado reports (`timing.rpt`, `util.rpt`, `power.rpt`) are included in the repository.

| Metric | Result | Target Device |
| :--- | :--- | :--- |
| **Maximum Frequency** | 120.48 MHz (Constraint: 8.30 ns) | Xilinx Artix-7 (`xc7a100tcsg324-1`) |
| **Setup Slack (WNS)** | +0.101 ns (Clean) | Target Constraint: 8.30 ns |
| **Logic Utilization** | 3,538 Slice LUTs | Artix-7 |
| **Register Utilization** | 1,146 Slice Registers | Artix-7 |
| **DSP Utilization** | 0 DSPs (Fully LUT-mapped) | Artix-7 |

### ⚡ SAIF-Based Power Analysis
Power was measured physically using Vivado's SAIF (Switching Activity Interchange Format) flow. The testbench was run twice post-implementation—once for a Dense matrix, and once for a 75% Sparse matrix. The exact net toggles were logged and applied to the implemented netlist:

| Metric | Dense Workload (0% Sparsity) | Sparse Workload (75% Sparsity) | Delta (Savings) |
| :--- | :--- | :--- | :--- |
| **Core Logic Power** | 3.0 mW | 2.0 mW | **33.3%** Reduction |
| **Total Dynamic Power** | 15.0 mW | 13.0 mW | **13.3%** Reduction |

---

## 📂 Repository Structure
```text
|-- systolic_array.v      # Top-level integration wiring
|-- pe_cell.v             # Processing Element with operand isolation
|-- cycle_ctrl.v          # FSM sequencing (Load -> Compute -> Drain)
|-- shiftbuf.v            # Skew buffers for input staggering
|-- requant_unit.v        # Arithmetic shift right and saturation clamp
|-- skip_counter.v        # Aggregation tree for zero-skips
|-- tb_systolic_array.v   # Self-checking testbench with embedded Golden Model
|-- reports/              # Vivado physical implementation logs
|   |-- timing.rpt        # Official post-route timing report (120 MHz)
|   |-- util.rpt          # Official post-route utilization report
|   |-- power_dense.rpt   # Vivado power report for Dense SAIF run
|   |-- power_sparse.rpt  # Vivado power report for Sparse SAIF run
|   |-- dense.saif        # Raw physical toggle logs (0% Sparsity)
|   |-- sparse.saif       # Raw physical toggle logs (75% Sparsity)
|-- README.md             # Project documentation
```

## 🚀 How to Run & Simulate
1. Open Xilinx Vivado and create a new RTL Project.
2. Add all `.v` files to the project.
3. Set `tb_systolic_array.v` as the Top Simulation Module.
4. Run Behavioral Simulation. The testbench contains a mathematical Golden Model (nested for-loops) and will automatically test the hardware against 4 scenarios: Dense, Sparse, Saturation bounds, and Padding Isolation. It outputs `ALL TESTS PASSED!` to the TCL console if the hardware matches the golden model perfectly.
