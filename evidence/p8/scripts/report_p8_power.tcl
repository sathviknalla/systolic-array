set sa_dir [pwd]
file mkdir "$sa_dir/reports"
foreach gate {1 0} {
    open_checkpoint "$sa_dir/build/routed_fix_g${gate}.dcp"
    foreach sp {0 25 50 75 90} {
        puts "=== REPORT POWER GATE=$gate SPARSITY=${sp}% ==="
        reset_switching_activity -all
        read_saif -strip_path tb_saif_netlist/dut "$sa_dir/saif/p8_g${gate}_s${sp}.saif"
        report_power -file "$sa_dir/reports/power_p8_g${gate}_s${sp}.rpt"
    }
    close_design
}
puts "=== ALL 10 POWER REPORTS DONE ==="
exit
