# Parameterized INT8 Systolic Array Accelerator

Verilog implementation of a parameterized `N×N` output-stationary systolic array for INT8 matrix multiplication, with 32-bit signed accumulators, saturating arithmetic-shift requantization, registered `c_out` / `done` outputs (`2*N + K` cycle latency), zero-operand detection with skip counting, and a configurable `GATE` parameter (`1` = operand isolation mux, `0` = ungated baseline).

---

## Architecture Diagrams

### 1. Array Top-Level (`systolic_array.v`)
```mermaid
flowchart LR
    ACT(["act_in\n[N×K×8-bit]"]) --> ABUF["Activation Skew Buffers\nshiftbuf (N rows, SKEW=0..N-1)"]
    WGT(["wgt_in\n[N×K×8-bit]"]) --> BBUF["Weight Skew Buffers\nshiftbuf (N cols, SKEW=0..N-1)"]
    START(["start / rst / clk"]) --> CTRL["cycle_ctrl\n(load_en, shift_en, done_raw)"]
    CTRL --> ABUF
    CTRL --> BBUF
    ABUF -- "a[i][0], valid" --> MESH["N×N Output-Stationary PE Mesh\npe_cell #(GATE)\n32-bit signed acc per PE"]
    BBUF -- "b[0][j], valid" --> MESH
    CTRL -- "load_en" --> MESH
    MESH -- "acc[i][j]" --> RQ["requant_unit (N×N)\nacc >>> shift_amt\nclamp [-128, +127]"]
    SHIFT(["shift_amt[4:0]"]) --> RQ
    RQ --> REG["Output Register\nc_out, done\n(breaks crit. path)"]
    REG --> COUT(["c_out\n[N×N×8-bit]"])
    REG --> DONE(["done (2N+K cyc)"])
    MESH -- "skip[N×N]" --> SCNT["skip_counter"]
    SCNT --> SC(["skip_count[15:0]"])
```

### 2. Processing Element Internals (`pe_cell.v`)
```mermaid
flowchart LR
    AI(["a_in[7:0], a_valid"]) --> ZD["Zero Detect\n(a==0 || b==0)"]
    BI(["b_in[7:0], b_valid"]) --> ZD
    ZD --> SKIP(["skip"])
    ZD --> DM["do_mac =\na_valid & b_valid & !skip"]
    AI --> MUXA["GATE mux\na_op = (!GATE || do_mac) ? a_in : 0"]
    BI --> MUXB["GATE mux\nb_op = (!GATE || do_mac) ? b_in : 0"]
    DM --> MUXA
    DM --> MUXB
    MUXA --> MUL["Signed 8×8→16\nMultiplier"]
    MUXB --> MUL
    MUL --> ACC["32-bit signed acc\nload→0, do_mac→acc+prod"]
    AI --> REGA["a_out, a_valid_out"]
    BI --> REGB["b_out, b_valid_out"]
```

---

## Key Verified Results

| Area | Metric | Value | Notes |
| :--- | :--- | :--- | :--- |
| **RTL vs Python** | `golden_model.py` (`tb_golden_compare.v`) | `4×4` (100 runs, `12` cyc), `8×8` (100 runs, `24` cyc), `16×16` (20 runs, `48` cyc) | All PASS, `0` mismatches |
| **Directed + Random TB** | `tb_systolic_array.v` (`4×4`, `8×8` × `GATE=0/1`) | All PASS | Dense, sparse, `+127`/`-128` clamps, mid-run reset & `start` ignore |
| **Artix-7 Post-Route** | Vivado 2025.2 (`4×4`, `GATE=1`, `8.300 ns`) | **`120.48 MHz`**, WNS **`+0.184 ns`**, WHS `+0.058 ns` | `0/3,640` fail, `0` untimed ports, `3,532` LUT / `1,276` FF / `0` DSP |
| **Sky130A ASIC** | LibreLane `sky130_run2` (`4×4`, `GATE=1`, `20.0 ns`) | DRC/LVS/XOR/hold `0`, **`0.620 mm²`**, `31,272` cells | TT `+7.759 ns`, FF `+10.710 ns`, **SS `-1.871 ns` (`314` vio)**, `8.155 mW` @ 50 MHz |

### Throughput (Peak vs. Effective)

| Platform | Size | Clock | Peak GOPS (`2×N²×f`) | Effective GOPS (`2×N³/(2N+K)×f`) | Power (vectorless) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Artix-7 (measured)** | `4×4` | `120.48 MHz` (closed) | `3.86 GOPS` | `1.29 GOPS` (`12` cyc) | `63.0 mW` (@ `120.48 MHz`) |
| **Sky130A (measured)** | `4×4` | `50.0 MHz` (power clk) | `1.60 GOPS` | `0.533 GOPS` (`12` cyc) | `8.155 mW` (@ `50 MHz`, SS fails) |
| Projection only | `8×8` | *un-synthesized* (@ `120.48 MHz`) | `15.42 GOPS` | `5.14 GOPS` (`24` cyc) | — |
| Projection only | `16×16` | *un-synthesized* (@ `120.48 MHz`) | `61.69 GOPS` | `20.56 GOPS` (`48` cyc) | — |

---

## P8 Matched Post-Route SAIF Power Study (`evidence/p8/`)

**No clear saving from zero-gating.** The ungated array (`GATE=0`) shows the same sparsity power drop as the gated array (`GATE=1`):

![Energy vs Sparsity](evidence/p8/energy_vs_sparsity.png)

- **Setup:** Vivado 2025.2 post-route `funcsim` (`unisims_ver`), `12.00 ns` (`83.33 MHz`), `14` cycles/matmul (`168 ns`), `1,000` back-to-back `4×4` matrices/point, ALL `fails=0` (`(* keep = "true" *)` required on `a_op`/`b_op` in `evidence/p8/scripts/pe_cell_keep.v` so Vivado does not optimize away the gating mux).
- **`GATE=0` (ungated):** `30 → 25 → 19 → 13 → 10 mW` (**`5.04 → 1.68 nJ/mat`**, `-66.7%`) across `0/25/50/75/90%` sparsity.
- **`GATE=1` (zero-gating):** `32 → 26 → 18 → 12 → 10 mW` (**`5.38 → 1.68 nJ/mat`**, `-68.8%`).
- **`GATE=1` vs `GATE=0` delta:** `+6.7%` (`0%`), `+4.0%` (`25%`), `-5.3%` (`50%`), `-7.7%` (`75%`), `0.0%` (`90%`); Slice Logic delta `0.0%` at every point (`1 mW` report resolution).

---

## Honest Disclosures
- **Terminology:** This design uses **zero-gating** (operand isolation), not zero-skipping (latency is fixed regardless of sparsity).
- **SDF `timesim` NOT verified:** `simprims_ver` + SDF in `xsim` 2025.2 fails ~0.5% of matrices (`mat=187`, `mat=57`) even at `40 ns` period with 0 timing violations logged; stripping `$sdf_annotate` passes `200/200`. SAIF sweep used `funcsim` (`unisims_ver`).
- **SAIF net match rate:** `27.2%` (`GATE=0`) / `29.9%` (`GATE=1`); remaining nets use Vivado probabilistic propagation.
- **Sky130A ASIC:** DRC/LVS/XOR/hold clean, **fails slow-corner (SS) setup** (`314` vio) and has slew/cap DRV violations — **not** full multi-corner signoff.
- **Legacy power files:** Old reports in `reports/` (`power_dense.rpt`, `power_sparse.rpt`, `dense.saif`, `sparse.saif`) are **invalid** — see [reports/LEGACY_WARNING.md](reports/LEGACY_WARNING.md).

---

## Reproduce
```bash
# True RTL-vs-Python verification (4x4, 8x8, 16x16)
python3 golden_model.py

# Directed + random testbench (4x4 GATE=1)
iverilog -Ptb_systolic_array.N=4 -Ptb_systolic_array.K=4 -Ptb_systolic_array.GATE=1 \
  -o sim_4_1.vvp systolic_array.v pe_cell.v cycle_ctrl.v shiftbuf.v requant_unit.v skip_counter.v tb_systolic_array.v
vvp sim_4_1.vvp

# Vivado 2025.2 OOC synth + impl
vivado -mode batch -nojournal -nolog -source run_vivado.tcl

# Sky130A run (from asic_sky130/)
cd asic_sky130 && librelane --run-tag sky130_run2 config.json
```
