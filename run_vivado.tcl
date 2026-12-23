set part "xc7a100tcsg324-1"
set top "systolic_array"

read_verilog [list \
  systolic_array.v \
  pe_cell.v \
  cycle_ctrl.v \
  shiftbuf.v \
  requant_unit.v \
  skip_counter.v \
]
read_xdc constraints.xdc

synth_design -top $top -part $part -mode out_of_context -generic N=4 -generic K=4 -generic GATE=1
report_timing_summary -file reports/timing_synth.rpt
report_utilization -file reports/util_synth.rpt
report_power -file reports/power_synth.rpt

opt_design
place_design
route_design
report_timing_summary -file reports/timing.rpt
report_utilization -file reports/util.rpt
report_power -file reports/power_impl.rpt

exit
