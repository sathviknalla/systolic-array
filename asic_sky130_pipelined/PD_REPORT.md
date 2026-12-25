# Sky130A Pipelined Systolic Array Physical Design Report (`sky130_pipe_200mhz_r2`)

Deeply pipelined **Baugh-Wooley CSA + O(1)-depth 32-bit carry-save accumulator + 4-bit nibble drain CPA + 5-stage requantizer + pipelined popcount skip counter** (`rtl_pipelined/`), keeping the original 12-cycle RTL untouched on `main`.

## Functional Verification (Icarus Verilog, `rtl_pipelined/tb_pipe_verify.v`)
- `4×4 GATE=1`: **508/508 PASS** (`total_cycles=29`, `errs=0`, `skip_errs=0`)
- `4×4 GATE=0`: **508/508 PASS** (`total_cycles=29`, `errs=0`, `skip_errs=0`)
- `8×8 GATE=1`: **108/108 PASS** (`total_cycles=41`, `errs=0`, `skip_errs=0`)
- `16×16 GATE=1`: **28/28 PASS** (`total_cycles=65`, `errs=0`, `skip_errs=0`)
- Includes `-128 × -128`, `-128 × 127`, `127 × 127`, all-zero, `94%` sparse, back-to-back runs, mid-run synchronous reset, and `shift_amt` sweep `0..16`.
- Yosys `pre_synth_chk`: **0 problems**.

## Comparison: Unpipelined Run 1 vs. Run 5 vs. Pipelined `sky130_pipe_200mhz_r2`

| Metric | Run 1 (Unpipelined, 20 ns) | Run 5 (Unpipelined, PDN Ring, 28 ns) | **Pipelined (`sky130_pipe_200mhz_r2`, 5.0 ns)** |
| :--- | ---: | ---: | ---: |
| **Die Area** | `620,466 µm²` (`0.62 mm²`) | `391,634 µm²` (`0.39 mm²`) | **`1,199,370 µm²` (`1.20 mm²`)** |
| **Core Area** | `593,454 µm²` | `371,076 µm²` | **`1,161,890 µm²`** |
| **Core Utilization (stdcell)** | `42.7%` | `65.7%` | **`50.3%`** |
| **Stdcell Count** | `31,272` | `27,894` | **`67,040`** |
| **Total Wirelength** | — | `605,380 µm` | **`1,566,769 µm`** |
| **Setup Slack — TT (`25°C, 1.80 V`)** | `+7.76 ns` | `+14.74 ns` (`75 MHz` max) | **`+1.26 ns` (`267 MHz` max TT)** |
| **Setup Slack — FF (`-40°C, 1.95 V`)** | `+10.71 ns` | `+17.97 ns` (`100 MHz` max) | **`+2.13 ns` (`348 MHz` max FF)** |
| **Setup Slack — SS (`nom_ss / max_ss`)** | `-1.54 ns` (99 vio) | `+1.77 / +1.32 ns` (`35.7 MHz` closed) | **`-1.30 / -1.61 ns` (`151–159 MHz` max SS)** |
| **Hold Slack (TT / FF / SS)** | `+0.32` TT | `+0.33 / +0.11 / +0.22 ns` | **`-0.18 / -0.004 / -0.49 ns` (504 vio, `act_in` I/O)** |
| **Vectorless Power (total)** | `8.15 mW` | `4.99 mW` (`28 ns`) | **`160.4 mW`** (`119.7` int / `40.7` sw @ `200 MHz`) |
| **Worst Static IR Drop (`1.80 V`)** | `0.51 mV` | `0.275 mV` | **`3.20 mV`** (`0.364 mV` avg) |
| **Route / Magic / KLayout DRC** | `0 / 0 / 0` | `0 / 0 / 0` | **`0 / 0 / 0`** |
| **Netgen LVS / KLayout XOR** | `0 / 0` | `0 / 0` | **`0 / 0`** |
| **Max Slew / Cap / Fanout** | `3,685 / 5 / 4` | `3,785 / 11 / 21` | `2,863 / 98 / 250` |

## Honest Disclosures
- **TT & FF closed at `200 MHz` (`5.0 ns`)** post-route (`+1.26 ns` TT, `+2.13 ns` FF). **SS (`100°C, 1.60 V`) does NOT close `200 MHz`** (`-1.30 ns` `nom_ss` / `-1.61 ns` `max_ss` → **`151–159 MHz`** post-route SS). Do **not** claim all-corner SS sign-off closure at `200 MHz`.
- **Hold violations (`504`)** are dominated by `act_in[...]` input-pin hold checks (`input_delay_min = 0.80 ns` vs `~1.3 ns` clock tree delay across `1.20 mm²`). `nom_ff` worst hold is `-0.004 ns` (`3.8 ps`).
- **Remaining DRVs:** `max_slew=2,863`, `max_cap=98`, `max_fanout=250`.
- Power is a **vectorless** OpenSTA estimate at `200 MHz`, not VCD/SAIF-annotated.
- `VSRC_LOC_FILES` was not set (block-level run, not full-chip padring).
- Full `systolic_array_pipe.gds` and `systolic_array_pipe.def` remain local in WSL2 (`~/asic_work/systolic_array_fast/runs/sky130_pipe_200mhz_r2/final/`); lightweight reports, config, SDC, and heatmaps are committed here.

## Post-Route Visualizations (`asic_sky130_pipelined/heatmaps/`)
- `layout_render.png` — KLayout final layout render showing the met4/met5 PDN core ring
- `placement_density_heatmap.png` — Active stdcell placement density from final DEF (`50,523` active cells)
- `routing_density_heatmap.png` — Routed metal vertex density from final DEF (`740,618` vertices)
- `ir_drop_heatmap.png` — VPWR static IR drop heatmap from OpenROAD PSM (`236,007` VPWR nodes)
