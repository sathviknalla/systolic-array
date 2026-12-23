$ErrorActionPreference = "Stop"
$s4 = "C:\Users\sathv\.gemini\antigravity\scratch\github_updates\step4_power"
$vivbin = "C:\AMDDesignTools\2025.2\Vivado\bin"
Set-Location $s4

New-Item -ItemType Directory -Force -Path "saif","reports" | Out-Null
Remove-Item -Force "saif\p8_*.saif","reports\xsim_p8_*.log","reports\power_p8_*.rpt" -ErrorAction SilentlyContinue

foreach ($gate in @(1, 0)) {
    "=== COMPILING funcsim SNAPSHOT FOR GATE=$gate ==="
    & "$vivbin\xvlog.bat" -work "w_p8_g$gate" "C:\AMDDesignTools\2025.2\Vivado\data\verilog\src\glbl.v" "build\dut_fix_g${gate}_funcsim.v" "tb_saif_netlist.v"
    if ($LASTEXITCODE -ne 0) { throw "xvlog failed for GATE=$gate" }
    & "$vivbin\xelab.bat" -debug typical -L unisims_ver -L secureip -s "snap_p8_g$gate" "w_p8_g${gate}.tb_saif_netlist" "w_p8_g${gate}.glbl"
    if ($LASTEXITCODE -ne 0) { throw "xelab failed for GATE=$gate" }

    foreach ($sp in @(0, 25, 50, 75, 90)) {
        "=== RUNNING xsim funcsim GATE=$gate sp=${sp}% (1,000 mats) ==="
        $tcl = "saif_p8_g${gate}_s${sp}.tcl"
        @"
run 200ns
open_saif saif/p8_g${gate}_s${sp}.saif
log_saif [get_objects -r /tb_saif_netlist/dut/*]
run all
close_saif
exit
"@ | Set-Content -Path $tcl -Encoding ascii
        $opt = "args_p8_g${gate}_s${sp}.txt"
        @"
-tclbatch $tcl
-testplusarg ACT=stim/act_s${sp}.hex
-testplusarg WGT=stim/wgt_s${sp}.hex
-testplusarg EXP=stim/exp_s${sp}.hex
-log reports/xsim_p8_g${gate}_s${sp}.log
-wdb saif/dummy_p8_g${gate}_s${sp}.wdb
"@ | Set-Content -Path $opt -Encoding ascii
        & "$vivbin\xsim.bat" "snap_p8_g$gate" -f $opt | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "xsim failed for GATE=$gate sp=$sp" }
        $res = Get-Content "reports/xsim_p8_g${gate}_s${sp}.log" | Select-String "NETLIST_SIM"
        "  $res"
        Remove-Item -Force "saif\dummy_p8_g${gate}_s${sp}.wdb" -ErrorAction SilentlyContinue
    }
}

"=== RUNNING VIVADO read_saif + report_power (ALL 10 RUNS) ==="
& "$vivbin\vivado.bat" -mode batch -nojournal -log "reports/report_p8_power.log" -source report_p8_power.tcl
if ($LASTEXITCODE -ne 0) { throw "report_p8_power.tcl failed" }
"=== P8 SWEEP COMPLETE ==="
