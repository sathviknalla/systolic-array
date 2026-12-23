set part "xc7a100tcsg324-1"
set script_dir [file dirname [info script]]
set repo_root  [file normalize "$script_dir/../../.."]
file mkdir build reports

foreach gate {0 1} {
    create_project -in_memory -part $part
    read_verilog [list \
        "$repo_root/systolic_array.v" \
        "$script_dir/pe_cell_keep.v" \
        "$repo_root/cycle_ctrl.v" \
        "$repo_root/shiftbuf.v" \
        "$repo_root/requant_unit.v" \
        "$repo_root/skip_counter.v" \
    ]
    create_clock -name clk -period 12.000 [get_ports clk]
    set_input_delay  -clock clk 1.500 [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay -clock clk 1.500 [get_ports -filter {DIRECTION == OUT}]
    synth_design -top systolic_array -part $part -mode out_of_context -generic N=4 -generic K=4 -generic GATE=$gate
    opt_design
    place_design
    route_design
    write_checkpoint -force "build/routed_fix_g${gate}.dcp"
    report_timing_summary -file "reports/timing_fix_g${gate}.rpt"
    report_utilization    -file "reports/util_fix_g${gate}.rpt"
    write_verilog -force -mode funcsim "build/dut_fix_g${gate}_funcsim.v"
    write_verilog -force -mode timesim -sdf_anno true -sdf_file "build/dut_fix_g${gate}.sdf" "build/dut_fix_g${gate}_timesim.v"
    write_sdf     -force -mode timesim -process_corner slow "build/dut_fix_g${gate}.sdf"
    close_design
}
puts "=== FIXED BUILDS DONE ==="
exit
