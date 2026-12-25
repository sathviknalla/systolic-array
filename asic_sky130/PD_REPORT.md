# Sky130A RTL-to-GDSII Physical Design Report (`sky130_run2_pdn_ring`)

Executed with **LibreLane (OpenLane 2)** / **OpenROAD** / **Yosys** / **Magic** / **KLayout** / **Netgen** on the **Sky130A (130 nm)** PDK.

## Run 1 (Baseline) vs. Run 2 (PDN Core Ring + Higher Utilization)

| Metric | Run 1 (`FP_CORE_UTIL=35`, 20 ns) | Run 2 (`FP_CORE_UTIL=55`, PDN Ring, 22 ns) | Change |
| :--- | ---: | ---: | ---: |
| **Die Area** | `620,466 µm²` (`0.62 mm²`) | **`391,634 µm²` (`0.39 mm²`)** | **−36.9%** |
| **Core Area** | `593,454 µm²` | **`371,076 µm²`** | **−37.5%** |
| **Core Utilization (stdcell)** | `42.7%` | **`65.6%`** | **+22.9 pts** |
| **Stdcell Count** | `31,272` | **`27,861`** | **−10.9%** |
| **Total Wirelength** | — | **`605,724 µm`** | — |
| **Setup Slack — TT (`25°C, 1.80 V`)** | `+7.76 ns` | **`+5.88 ns`** | Met |
| **Setup Slack — FF (`-40°C, 1.95 V`)** | `+10.71 ns` | **`+8.44 ns`** | Met |
| **Setup Slack — SS (`100°C, 1.60 V`)** | `-1.54 ns` (99 vio) | **`-1.21 ns` (nom_ss) / `-1.59 ns` (max_ss, 152 vio)** | **Still fails SS** |
| **Hold Slack (worst / TT)** | `+0.11 ns` / `+0.32 ns` | **`+0.11 ns` / `+0.33 ns`** | Clean |
| **Vectorless Power (total)** | `8.15 mW` | **`6.35 mW`** (`4.29` int / `2.06` sw / `0.41 µW` leak) | **−22.1%** |
| **Worst Static IR Drop (`1.80 V`)** | `0.51 mV` | **`0.35 mV`** (`0.041 mV` avg) | **−31.8%** |
| **Route / Magic / KLayout DRC** | `0 / 0 / 0` | **`0 / 0 / 0`** | Clean |
| **Netgen LVS / KLayout XOR** | `0 / 0` | **`0 / 0`** | Clean |
| **Max Slew / Cap / Fanout** | `3,685 / 5 / 4` | `3,268 / 7 / 17` | Open DRVs |

## PDN Core Ring Configuration
- `FP_PDN_CORE_RING`: `true`
- Ring width: `3.1 µm` (V & H), spacing: `1.7 µm`, offset: `6 µm`
- Static IR drop analysis (`asic_sky130/irdrop.rpt`) across 67,815 VPWR nodes.
- Note: `VSRC_LOC_FILES` was not specified (block-level run, not full-chip padring).

## Post-Route Visualizations (`asic_sky130/heatmaps/`)
- `layout_render.png` — KLayout final layout render showing the met4/met5 PDN core ring
- `placement_density_heatmap.png` — Active stdcell placement density from final DEF (`22,550` active cells)
- `routing_density_heatmap.png` — Routed metal vertex density from final DEF (`369,851` vertices)
- `ir_drop_heatmap.png` — VPWR static IR drop heatmap from OpenROAD PSM (`net-VPWR.csv`)

## Honest Disclosures
- Slow-slow (`SS`, `100°C`, `1.60 V`) setup timing fails (`-1.21 ns` nom_ss / `-1.59 ns` max_ss). Do **not** describe this as full multi-corner sign-off timing closure.
- Power is a **vectorless** OpenSTA estimate, not VCD/SAIF-annotated.
- `systolic_array.gds` (`36.8 MB`) and `systolic_array.def` (`21.5 MB`) are generated locally by LibreLane (`sky130_run2_pdn_ring/final/`); lightweight reports, config, SDC, and heatmaps are committed here.
