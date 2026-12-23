# Sparse Systolic Array Accelerator — Audit Report (Step 0 Complete)

**Repository:** `https://github.com/sathviknalla/systolic-array`  
**Audit Date:** 2026-12-23  
**Summary Verdict:** True RTL-vs-Python verification **PASS** across `4×4` (100 runs, 12 cyc), `8×8` (100 runs, 24 cyc), and `16×16` (20 runs, 48 cyc). Registered `c_out`/`done` closed **Artix-7 `8.300 ns` (120.48 MHz) with ALL inputs & outputs timed** (**WNS `+0.184 ns`**, **0 / 3,640 failing endpoints**, `no_input_delay = 0`, `no_output_delay = 0`). Sky130A **`sky130_run2`** (run directly from `asic_sky130/config.json`) is **DRC/LVS clean; setup timing met at TT and FF, fails at SS**.

---

## 1. Step 0 Fixes Verified
1. **XDC input delays fixed:** `set_input_delay -clock clk 1.500 [get_ports -filter {DIRECTION == IN && NAME != clk}]`. Confirmed `no_input_delay (0)` and `no_output_delay (0)`.
2. **`c_out` and `done` registered in `systolic_array.v`:** Breaks `acc → requant_unit → c_out` path; latency updated to `2*N + K` (**12 / 24 / 48** cycles) everywhere.
3. **`total_cycles` ignores mid-run `start` pulses:** Updated to `else if (load_en) total_cycles <= 1; else if (shift_en || done_raw) total_cycles <= total_cycles + 1;`.
4. **True RTL-vs-Python verifier (`golden_model.py` + `tb_golden_compare.v`):**
   - `4×4`: **PASS (100 RTL runs, 12 cyc)**
   - `8×8`: **PASS (100 RTL runs, 24 cyc)**
   - `16×16`: **PASS (20 RTL runs, 48 cyc)**
5. **`tb_systolic_array.v` (`4×4`/`8×8` × `GATE=0`/`1`):** **ALL PASSED** (incl. `-128` clamp and mid-run `start` ignore).
6. **LibreLane `asic_sky130/config.json` `dir::../` paths verified end-to-end** by running `sky130_run2` directly inside `asic_sky130/`.
7. **Legacy SAIF/power reports flagged** in `reports/LEGACY_WARNING.md`.

---

## 2. FPGA Implementation (Vivado 2025.2, Artix-7 `xc7a100tcsg324-1`, `4×4 GATE=1`, OOC)
- **Constraint:** `constraints.xdc` — `create_clock -period 8.300` (120.48 MHz), `1.5 ns` input & output delays on all ports.
- **Post-Route Results (`reports/timing.rpt`, `util.rpt`, `power_impl.rpt`):**
  - **Untimed check:** **`checking no_input_delay (0)`**, **`checking no_output_delay (0)`**
  - **WNS:** **`+0.184 ns`** (`TNS = 0.000 ns`, **0 / 3,640** failing endpoints)
  - **WHS:** **`+0.058 ns`** (`THS = 0.000 ns`, **0 / 3,640** failing endpoints)
  - **WPWS:** `+3.650 ns` (0 / 1,276 failing endpoints)
  - **Slice LUTs:** **3,532** (5.57%), **Slice Registers:** **1,276** (1.01%), **DSPs:** **0**
  - **Power (vectorless @ 120.48 MHz):** **63.0 mW** dynamic, **84.0 mW** static, **147.0 mW** total
- **Measured `4×4` throughput @ 120.48 MHz:** Peak = **3.86 GOPS**, Effective (12 cyc) = **1.29 GOPS**.
- **Un-synthesized projections @ 120.48 MHz:** `8×8` = 15.42 peak / **5.14** eff. (24 cyc); `16×16` = 61.69 peak / **20.56** eff. (48 cyc).

---

## 3. ASIC Physical Design — Sky130A (`4×4 GATE=1`, `sky130_run2`)
**Status:** **DRC/LVS clean; setup timing met at TT and FF, fails at SS.**

| Check / Metric | Value | Status / Notes |
| :--- | :--- | :--- |
| Routing / Magic DRC / KLayout DRC | **0 / 0 / 0** | PASS |
| Magic-vs-KLayout XOR / Netgen LVS | **0 / 0** | PASS (0 device/net/property diffs) |
| Die / Core Area | **620,466 / 593,454 µm²** | 31,272 std cells (42.71% util) |
| Setup WNS (`nom_tt_025C_1v80`) | **`+7.759 ns`** | ~81.7 MHz typical |
| Setup WNS (`nom_ff_n40C_1v95`) | **`+10.710 ns`** | ~107.6 MHz fast |
| Setup WNS (`nom_ss_100C_1v60`) | **`-1.541 ns`** | 99 violations |
| Setup WNS (`max_ss_100C_1v60`) | **`-1.871 ns`** | 141 violations (~45.7 MHz worst-case SS) |
| Total Setup / Hold Violations (9 corners) | **314 / 0** | Setup SS-only @ 20 ns; `min_ff` hold `+0.109 ns` |
| Max Slew / Cap / Fanout Violations | **3,685 (123 TT) / 5 (0 TT) / 4** | Verbatim from `metrics.json` |
| Total Power (`nom_tt_025C_1v80`, vectorless @ **50 MHz**) | **8.155 mW** | Internal 5.500 mW, Switching 2.654 mW, Leakage 623.0 nW |
| Local GDSII | `systolic_array.gds` (42,355,090 B) | SHA256: `a97172fb75bd50afd9f9e047b9f2bf881dfc853703033f199f3cc14c4cf83d61` |
