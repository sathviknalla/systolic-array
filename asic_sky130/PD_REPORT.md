# Sky130A RTL-to-GDSII Physical Design Report (`sky130_run5_closed`)

Executed with **LibreLane (OpenLane 2)** / **OpenROAD** / **Yosys** / **Magic** / **KLayout** / **Netgen** on the **Sky130A (130 nm)** PDK.

## Run 1 (Baseline) vs. Run 5 (PDN Core Ring + All-Corner Timing Closure)

| Metric | Run 1 (`FP_CORE_UTIL=35`, 20 ns, 20% IO) | Run 5 (`FP_CORE_UTIL=55`, PDN Ring, 28 ns, 7% IO) | Change |
| :--- | ---: | ---: | ---: |
| **Die Area** | `620,466 µm²` (`0.62 mm²`) | **`391,634 µm²` (`0.39 mm²`)** | **−36.9%** |
| **Core Area** | `593,454 µm²` | **`371,076 µm²`** | **−37.5%** |
| **Core Utilization (stdcell)** | `42.7%` | **`65.7%`** | **+23.0 pts** |
| **Stdcell Count** | `31,272` | **`27,894`** | **−10.8%** |
| **Total Wirelength** | — | **`605,380 µm`** | — |
| **Setup Slack — TT (`25°C, 1.80 V`)** | `+7.76 ns` | **`+14.74 ns`** | **Met** |
| **Setup Slack — FF (`-40°C, 1.95 V`)** | `+10.71 ns` | **`+17.97 ns`** | **Met** |
| **Setup Slack — SS (`nom_ss / max_ss`)** | `-1.54 ns` (99 vio) | **`+1.77 ns` / `+1.32 ns` (0 vio)** | **CLOSED** |
| **Total Setup Violations (all 9 corners)** | `99+` | **`0`** | **CLOSED** |
| **Hold Slack (worst / TT / SS / FF)** | `+0.11` / `+0.32` | **`+0.095` / `+0.33` / `+0.22` / `+0.11 ns` (0 vio)** | **CLOSED** |
| **Vectorless Power (total)** | `8.15 mW` | **`4.99 mW`** (`3.37` int / `1.62` sw / `0.41 µW` leak) | **−38.8%** |
| **Worst Static IR Drop (`1.80 V`)** | `0.51 mV` | **`0.275 mV`** (`0.031 mV` avg) | **−46.1%** |
| **Route / Magic / KLayout DRC** | `0 / 0 / 0` | **`0 / 0 / 0`** | **Clean** |
| **Netgen LVS / KLayout XOR** | `0 / 0` | **`0 / 0`** | **Clean** |
| **Max Slew / Cap / Fanout** | `3,685 / 5 / 4` | `3,785 / 11 / 21` | Open DRVs |

## PDN Core Ring & SDC Configuration
- `CLOCK_PERIOD`: `28.0 ns` (`35.7 MHz`), `IO_DELAY_CONSTRAINT`: `7` (`1.96 ns` input + `1.96 ns` output)
- `FP_PDN_CORE_RING`: `true` (width `3.1 µm`, spacing `1.7 µm`, offset `6 µm`)
- Static IR drop analysis (`asic_sky130/irdrop.rpt`) across 67,771 VPWR nodes.

## Post-Route Visualizations (`asic_sky130/heatmaps/`)
- `layout_render.png` — KLayout final layout render showing the met4/met5 PDN core ring
- `placement_density_heatmap.png` — Active stdcell placement density from final DEF (`22,583` active cells)
- `routing_density_heatmap.png` — Routed metal vertex density from final DEF (`370,580` vertices)
- `ir_drop_heatmap.png` — VPWR static IR drop heatmap from OpenROAD PSM (`net-VPWR.csv`)

## Honest Disclosures
- **Setup & Hold timing:** **0 violations** across all 9 corners (`min/nom/max` × `TT/FF/SS`).
- **Remaining DRVs:** `max_slew` (`3,785`), `max_cap` (`11`), `max_fanout` (`21`) remain open (primarily high-fanout unbuffered/long nets in the standard-cell sky130_fd_sc_hd run).
- Power is a **vectorless** OpenSTA estimate (`28 ns` period), not VCD/SAIF-annotated.
- `VSRC_LOC_FILES` was not set (block-level run, not full-chip padring).
