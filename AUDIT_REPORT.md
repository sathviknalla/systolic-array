# Sparse Systolic Array Accelerator — Audit Report (Step 0 Corrected)

**Repository:** `https://github.com/sathviknalla/systolic-array`  
**Audit Date:** 2026-12-23  
**Summary Verdict:** Functional RTL-vs-Python verification **PASS** across `4×4` (100 RTL runs), `8×8` (100 RTL runs), and `16×16` (20 RTL runs); Artix-7 FPGA OOC **fails `8.30 ns` (120.48 MHz) with output delays** (**WNS = `-2.139 ns`**, ~95.8 MHz realized); Sky130A ASIC is **DRC/LVS clean; setup timing met at TT and FF, fails at SS** (DRV violations listed verbatim below). Legacy 155 ns SAIF power reports remain **invalid**.

---

## 1. Step 0 Fixes Applied
1. **`golden_model.py` rewritten to drive actual RTL (`tb_golden_compare.v`):** Writes deterministic random signed INT8 vectors, simulates `systolic_array.v` via Icarus Verilog, compares every output element, `total_cycles`, and `skip_count` against Python, exits non-zero on mismatch.
   - `4×4`: **PASS (100 RTL runs)** (11 cycles)
   - `8×8`: **PASS (100 RTL runs)** (23 cycles)
   - `16×16`: **PASS (20 RTL runs)** (47 cycles)
2. **`total_cycles` ignores spurious mid-run `start` pulses:** Updated to `else if (load_en) total_cycles <= 1; else if (shift_en) total_cycles <= total_cycles + 1;`.
3. **Directed `-128` clamp and mid-run `start` ignore tests added** to `tb_systolic_array.v`. All 4 configs (`4×4`/`8×8` × `GATE=0`/`1`) **PASS**.
4. **`asic_sky130/config.json` fixed** to reference `"dir::../<file>.v"`.
5. **Reproducible `run_vivado.tcl` and `constraints.xdc` committed** and re-run on current RTL.
6. **Legacy SAIF/power reports flagged** in `reports/LEGACY_WARNING.md` (old 13 Sep run matched ~15% of nets over 155 ns and compared different workloads).

---

## 2. FPGA Implementation (Vivado 2025.2, Artix-7 `xc7a100tcsg324-1`, `4×4 GATE=1`, OOC)
- **Constraint:** `constraints.xdc` — `create_clock -period 8.300` (120.48 MHz) + `set_output_delay -clock clk 1.500 [all_outputs]`
- **Post-Route Results (`reports/timing.rpt`, `util.rpt`, `power_impl.rpt`):**
  - **WNS:** **`-2.139 ns`** (`TNS = -264.318 ns`, **203 / 2,235** failing endpoints; 10.439 ns critical path → **~95.8 MHz** realized Fmax)
  - **WHS:** **`+0.014 ns`** (`THS = 0.000 ns`, 0 hold failures)
  - **Slice LUTs:** **3,542** (5.59%), **Slice Registers:** **1,147** (0.90%), **DSPs:** **0**
  - **Power (vectorless @ 120.48 MHz target):** **65.0 mW** dynamic, **84.0 mW** static, **149.0 mW** total
- **Honest IO constraint disclosure:** `check_timing` reports **`no_output_delay (0)`** and **`no_input_delay (258)`**.
- **4×4 throughput at realized 95.8 MHz:** Peak = **3.07 GOPS**, Effective (11 cyc) = **1.11 GOPS**. (`8×8` and `16×16` GOPS are un-synthesized projections only.)

---

## 3. ASIC Physical Design — Sky130A (`4×4 GATE=1`, LibreLane `Classic` flow)
**Status:** **DRC/LVS clean; setup timing met at TT and FF, fails at SS.** (NOT full timing/DRV signoff.)

| Check / Metric | Value | Status / Notes |
| :--- | :--- | :--- |
| Routing / Magic DRC / KLayout DRC | **0 / 0 / 0** | PASS |
| Magic-vs-KLayout XOR / Netgen LVS | **0 / 0** | PASS (0 device/net/property diffs) |
| Die / Core Area | **608,941 / 581,558 µm²** | 30,744 std cells (42.59% util) |
| Setup WNS (`nom_tt_025C_1v80`) | **`+5.132 ns`** | ~67.3 MHz typical |
| Setup WNS (`nom_ff_n40C_1v95`) | **`+7.568 ns`** | ~80.4 MHz fast |
| Setup WNS (`nom_ss_100C_1v60`) | **`-2.010 ns`** | 229 violations |
| Setup WNS (`max_ss_100C_1v60`) | **`-2.375 ns`** | 256 violations (~44.7 MHz worst-case SS) |
| Total Setup Violations (9 corners) | **689** | Exclusively SS corners @ 20 ns |
| Total Hold Violations (9 corners) | **0** | `min_ff_n40C_1v95`: `+0.105 ns` |
| Max Slew Violations (worst / `nom_tt`) | **3,610 / 236** | Reported verbatim from `metrics.json` |
| Max Cap Violations (worst / `nom_tt`) | **1 / 0** | SS corners only |
| Max Fanout Violations | **6** | All 9 corners |
| Total Power (`nom_tt_025C_1v80`, vectorless @ **50 MHz**) | **7.379 mW** | Internal 4.921 mW, Switching 2.457 mW, Leakage 612.3 nW |
| **GOPS/W @ 50 MHz (exact power clock)** | **216.8 GOPS/W peak** / **78.9 GOPS/W effective** | 1.60 GOPS peak, 0.582 GOPS effective (11 cyc), vectorless |
| Local GDSII | `systolic_array.gds` (41,801,960 B) | SHA256: `13badb37b656bd1a030b8896ca0db1885ed507736ffd786e8af22eba815cf3e3` |

---

## 4. Remaining Roadmap Work (Not Yet Completed)
- **Step 4:** Matched post-implementation Vivado `timesim` SAIF power sweep (`GATE=1` vs. `GATE=0`, 0/25/50/75/90% sparsity, ≥1,000 back-to-back matrices, ≥90% net match rate).
- **Step 3:** AXI-Stream data + AXI4-Lite control wrapper and SoC integration with RV32I core.
