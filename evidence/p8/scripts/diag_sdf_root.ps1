$ErrorActionPreference = "Stop"
$s4 = "C:\Users\sathv\.gemini\antigravity\scratch\github_updates\step4_power"
$vivbin = "C:\AMDDesignTools\2025.2\Vivado\bin"
Set-Location $s4

(Get-Content "tb_saif_netlist.v") -replace "NUM_MAT = 1000", "NUM_MAT = 200" | Set-Content "tb_200_sdf.v" -Encoding ascii
# Strip $sdf_annotate from a temp copy of dut_g0_timesim.v to test simprims_ver WITHOUT SDF
$no_sdf = (Get-Content "build\dut_g0_timesim.v") | Where-Object { $_ -notmatch '\$sdf_annotate' }
$no_sdf | Set-Content "build\dut_g0_timesim_noanno.v" -Encoding ascii

$cases = @(
    @{ name="H1_simprims_nosdf"; file="build\dut_g0_timesim_noanno.v"; xelab=@("-debug","off","-nosdf","-L","simprims_ver","-L","secureip") },
    @{ name="H2_transport_p0";   file="build\dut_g0_timesim.v";        xelab=@("-debug","off","-maxdelay","-transport_int_delays","-pulse_r","0","-pulse_int_r","0","-L","simprims_ver","-L","secureip") },
    @{ name="H3_mindelay";       file="build\dut_g0_timesim.v";        xelab=@("-debug","off","-mindelay","-L","simprims_ver","-L","secureip") }
)

foreach ($c in $cases) {
    "=== $($c.name) ==="
    & "$vivbin\xvlog.bat" -work "w_$($c.name)" "C:\AMDDesignTools\2025.2\Vivado\data\verilog\src\glbl.v" $c.file "tb_200_sdf.v" | Out-Null
    & "$vivbin\xelab.bat" @($c.xelab) -s "s_$($c.name)" "w_$($c.name).tb_saif_netlist" "w_$($c.name).glbl" | Out-Null
    @"
-testplusarg ACT=stim/act_s25.hex
-testplusarg WGT=stim/wgt_s25.hex
-testplusarg EXP=stim/exp_s25.hex
-runall
-log reports/$($c.name).log
"@ | Set-Content -Path "args_$($c.name).txt" -Encoding ascii
    & "$vivbin\xsim.bat" "s_$($c.name)" -f "args_$($c.name).txt" | Out-Null
    Get-Content "reports/$($c.name).log" | Select-String "FAIL|PASS|NETLIST_SIM" | Select-Object -First 6
}
