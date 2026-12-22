# Sparse Systolic Array Accelerator — Complete Verification & Signoff Audit Report

**Repository:** `https://github.com/sathviknalla/systolic-array`  
**Audit Date:** 2026-12-22  
**Purpose:** Exhaustive factual summary of RTL fixes, functional verification, Python golden model sweep, prior Vivado 2025.2 FPGA implementation, and LibreLane (OpenLane 2) Sky130A ASIC RTL-to-GDSII physical design. All numbers are taken verbatim from tool outputs and committed report files (`reports/` and `asic_sky130/`).

---

## 1. RTL Fixes & Enhancements
1. **`total_cycles` counter bug fixed (`systolic_array.v`):**
   - Previously, `else if (!done) total_cycles <= total_cycles + 1;` caused `total_cycles` to keep counting after `done` pulsed.
   - Fixed to `else if (load_en || shift_en) total_cycles <= total_cycles + 1;`.
2. **Configurable zero-gating baseline (`pe_cell.v` + `systolic_array.v`):**
   - Added `parameter GATE = 1` passed from `systolic_array` down into every `pe_cell`:
     ```verilog
     wire signed [7:0] a_op = (!GATE || do_mac) ? a_in : 8'sd0;
     wire signed [7:0] b_op = (!GATE || do_mac) ? b_in : 8'sd0;
     ```
   - Enables apples-to-apples power comparison of `GATE=1` vs. `GATE=0` on the **same** sparse workload.
3. **Accumulator width check:**
   - Already **32-bit signed** (`output reg signed [31:0] acc`) — no overflow risk for 4-term (or much larger) INT8 MAC sums.
4. **Terminology fix:**
   - Renamed "zero-skipping" → **"zero-gating"** throughout documentation (latency is fixed at `1 + (2N - 2) + K` cycles regardless of sparsity).

---

## 2. Functional Verification (Icarus Verilog + Python Golden Model)
- **Testbench:** `tb_systolic_array.v` (parameterized `N`, `K`, `GATE`; exits via `$fatal(1)` on any mismatch).
- **Directed + Random Matrix Results:**

| Config | Directed Tests | Random Signed Trials (back-to-back) | Latency (cycles) | Result |
| :--- | :--- | :--- | :--- | :--- |
| `4x4, GATE=1` | Dense, Sparse, Sat (`+127*+127`), Zero Pad, Extreme (`-128*-128`, `-128*+127`), Mid-run Reset, `total_cycles` hold-after-`done` | 100 | 11 | **PASS** |
| `4x4, GATE=0` | Same 7 directed tests | 100 | 11 | **PASS** |
| `8x8, GATE=1` | Same 7 directed tests | 100 | 23 | **PASS** |
| `8x8, GATE=0` | Same 7 directed tests | 100 | 23 | **PASS** |

- **Zero-gated MAC counts observed:**
  - `4x4`: Test 1 (dense) = `0`, Test 2 (sparse) = `58`, Test 3 (sat) = `0`, Test 4 (all-zero valid) = `64`.
  - `8x8`: Test 1 (dense) = `0`, Test 2 (sparse) = `470`, Test 3 (sat) = `0`, Test 4 (all-zero valid) = `512`.
- **Python Golden Model (`golden_model.py`):**

| Size | MACs | Latency (cycles) | Theoretical Peak GOPS @ 120.48 MHz (2 ops/MAC/cycle) | 100 Random Signed Tests |
| :--- | :--- | :--- | :--- | :--- |
| `4x4` | 64 | 11 | **3.86 GOPS** | PASS |
| `8x8` | 512 | 23 | **15.42 GOPS** | PASS |
| `16x16` | 4,096 | 47 | **61.69 GOPS** | PASS |

**Not yet done (honest disclosure):**
- AXI-Stream data / AXI4-Lite control interface and valid/ready backpressure handshake are **not** yet implemented.
- **No** matched post-implementation SAIF comparison of `GATE=1` vs. `GATE=0` on the **same** sparse workload over thousands of cycles yet.

---

## 3. Legacy FPGA Synthesis & Power Status (Vivado 2025.2, Artix-7 `4x4` OOC)
From prior `reports/timing.rpt` and `reports/util.rpt` (`xc7a100tcsg324-1`, `8.30 ns` constraint):
- **Fmax:** `120.48 MHz` (`WNS = +0.101 ns`)
- **Utilization:** `3,538` Slice LUTs, `1,146` Slice Registers, `0` DSPs (LUT-mapped multipliers)
- **Legacy power report warning:** `reports/power_dense.rpt` and `reports/power_sparse.rpt` compared **different workloads** (dense vs. sparse) rather than `GATE=1` vs. `GATE=0`, and the SAIF matched only ~15% of post-implementation nets. The old `13.3%` dynamic / `33.3%` logic reduction claims have been **removed** from README and CV until re-measured properly.

---

## 4. ASIC Physical Design — Sky130A RTL-to-GDSII (LibreLane / OpenLane 2, `4x4 GATE=1`)
- **Toolchain (WSL2 Ubuntu 22.04, Nix 2.36.1):**
  - LibreLane (`Classic` flow, `run_tag = sky130_run1`)
  - Yosys `0.62`
  - OpenROAD `dcf36133a369abc8f3c5e5738cd4d82e4903c0e0`
  - KLayout `0.30.7`, Magic, Netgen
  - Sky130A PDK (`8afc8346a57fe1ab7934ba5a6056ea8b43078e71`) via Ciel
- **Config:** `asic_sky130/config.json` (`CLOCK_PERIOD = 20.0 ns` / 50 MHz target, `FP_CORE_UTIL = 35%`, `PL_TARGET_DENSITY_PCT = 45%`)
- **Full Metrics:** `asic_sky130/metrics.json`, `asic_sky130/systolic_array.sdc`, `asic_sky130/manufacturability.rpt`

### Check 1 — Physical Signoff Verification
| Check | Metric Key | Value | Status |
| :--- | :--- | :--- | :--- |
| Detailed Routing DRC | `route__drc_errors` | **0** | PASS |
| Magic DRC | `magic__drc_error__count` | **0** | PASS |
| KLayout DRC | `klayout__drc_error__count` | **0** | PASS |
| Magic vs KLayout XOR | `design__xor_difference__count` | **0** | PASS |
| Netgen LVS Errors | `design__lvs_error__count` | **0** | PASS |
| LVS Device Diffs | `design__lvs_device_difference__count` | **0** | PASS |
| LVS Net Diffs | `design__lvs_net_difference__count` | **0** | PASS |
| LVS Property Fails | `design__lvs_property_fail__count` | **0** | PASS |

### Check 2 — Area, Multi-Corner STA & Power
| Metric | Value | Notes |
| :--- | :--- | :--- |
| Die Area | **608,941 µm²** (`0.609 mm²`) | Sky130A `sky130_fd_sc_hd` |
| Core Area | **581,558 µm²** (`0.582 mm²`) | |
| Standard Cell Count | **30,744** | Utilization: **42.59%** |
| Setup WNS (`nom_tt_025C_1v80`) | **`+5.132 ns`** | Implied path ~14.87 ns (**~67.3 MHz** typical) |
| Setup WNS (`nom_ff_n40C_1v95`) | **`+7.568 ns`** | Implied path ~12.43 ns (**~80.4 MHz** fast) |
| Setup WNS (`nom_ss_100C_1v60`) | **`-2.010 ns`** | Worst-case SS slow corner @ 20 ns |
| Setup WNS (`max_ss_100C_1v60`) | **`-2.375 ns`** | Implied path ~22.38 ns (**~44.7 MHz** worst-case SS) |
| Hold WNS (`nom_tt_025C_1v80`) | **`+0.314 ns`** | |
| Hold WNS (`min_ff_n40C_1v95`) | **`+0.105 ns`** | |
| Hold WNS (`max_ss_100C_1v60`) | **`+0.881 ns`** | |
| Setup Violations (across 9 corners) | **689** | Exclusively in `ss_100C_1v60` corners @ 20 ns |
| Hold Violations (across 9 corners) | **0** | Clean across all 9 corners |
| Total Power (`nom_tt_025C_1v80`) | **7.379 mW** | Internal: 4.921 mW, Switching: 2.457 mW, Leakage: 612.3 nW |
| Peak Sky130A Throughput (`4x4` @ 67.3 MHz TT) | **~2.15 GOPS** | `2 * 16 PEs * 67.3 MHz` (~291 GOPS/W using nominal vectorless power) |

### Check 3 — Final Output Artifacts (Generated Locally in WSL2)
GDS/DEF/netlist binaries are omitted from Git due to size; exact sizes & SHA256 below:
- `gds/systolic_array.gds`: **41,801,960 bytes** — SHA256: `13badb37b656bd1a030b8896ca0db1885ed507736ffd786e8af22eba815cf3e3`
- `def/systolic_array.def`: **27,080,162 bytes**
- `nl/systolic_array.nl.v`: **7,369,138 bytes**
- `pnl/systolic_array.pnl.v`: **14,890,886 bytes**
- `sdc/systolic_array.sdc`: **83,647 bytes** (committed in `asic_sky130/`)
- `metrics.json`: **18,001 bytes** (committed in `asic_sky130/`)

---

## 5. Known Warnings & Honest Disclosures
- **Worst-case SS corner setup timing:** Closes at ~44.7 MHz (`max_ss_100C_1v60`: `-2.375 ns` @ 20 ns). Typical (`nom_tt_025C_1v80`) closes with `+5.132 ns` margin (~67.3 MHz).
- **Max Slew / Max Cap warnings:** OpenROAD reported max_slew violations in TT/SS and max_cap violations in SS corners (generic fallback SDC without custom IO delay files).
- **Power estimate caveat:** Sky130A `7.379 mW` is OpenSTA's vectorless typical-corner estimate (NOT VCD/SAIF-annotated). GOPS/W derived from it should be labeled as nominal/vectorless only.
- **No `VSRC_LOC_FILES`:** IR drop analysis ran without custom pad/bump voltage source locations.
- **Open-source Sky130A vs. Cadence Genus/Innovus:** This run uses **LibreLane (Yosys/OpenROAD/Magic/Netgen/KLayout)** on **Sky130A (130 nm)**, NOT Cadence Genus/Innovus.
