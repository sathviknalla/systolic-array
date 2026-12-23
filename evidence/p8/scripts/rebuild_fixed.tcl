set part "xc7a100tcsg324-1"
# 1. Check funcsim of existing routed_g0.dcp (before any RTL change)
open_checkpoint "build/routed_g0.dcp"
write_verilog -force -mode funcsim "build/dut_g0_funcsim.v"
close_design

# 2. Rebuild GATE=0 and GATE=1 with explicit pure-signed pe_cell
set rtl_dir "rtl_step4_fixed"
file mkdir $rtl_dir
file copy -force rtl_step4/systolic_array.v $rtl_dir/
file copy -force rtl_step4/cycle_ctrl.v $rtl_dir/
file copy -force rtl_step4/shiftbuf.v $rtl_dir/
file copy -force rtl_step4/requant_unit.v $rtl_dir/
file copy -force rtl_step4/skip_counter.v $rtl_dir/
file copy -force rtl_step4/constraints.xdc $rtl_dir/

set fp [open "$rtl_dir/pe_cell.v" w]
puts $fp {module pe_cell #(
    parameter GATE = 1
)(
    input clk,
    input rst,
    input load,
    input [7:0] a_in,
    input a_valid_in,
    input [7:0] b_in,
    input b_valid_in,
    output reg [7:0] a_out,
    output reg a_valid_out,
    output reg [7:0] b_out,
    output reg b_valid_out,
    output reg signed [31:0] acc,
    output skip
);
    wire a_is_zero = (a_in == 8'd0);
    wire b_is_zero = (b_in == 8'd0);
    assign skip = a_valid_in && b_valid_in && (a_is_zero || b_is_zero);
    wire do_mac = a_valid_in && b_valid_in && !skip;

    wire signed [7:0] a_s = $signed(a_in);
    wire signed [7:0] b_s = $signed(b_in);
    (* keep = "true" *) wire signed [7:0] a_op = (!GATE || do_mac) ? a_s : 8'sd0;
    (* keep = "true" *) wire signed [7:0] b_op = (!GATE || do_mac) ? b_s : 8'sd0;
    wire signed [15:0] prod = a_op * b_op;
    wire signed [31:0] prod_ext = {{16{prod[15]}}, prod};

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            acc <= 32'sd0;
            a_out <= 8'd0;
            a_valid_out <= 1'b0;
            b_out <= 8'd0;
            b_valid_out <= 1'b0;
        end else begin
            if (load) begin
                acc <= 32'sd0;
            end else if (do_mac) begin
                acc <= acc + prod_ext;
            end
            a_out <= a_in;
            a_valid_out <= a_valid_in;
            b_out <= b_in;
            b_valid_out <= b_valid_in;
        end
    end
endmodule}
close $fp

foreach gate {0 1} {
    create_project -in_memory -part $part
    read_verilog [list \
        "$rtl_dir/systolic_array.v" "$rtl_dir/pe_cell.v" "$rtl_dir/cycle_ctrl.v" \
        "$rtl_dir/shiftbuf.v" "$rtl_dir/requant_unit.v" "$rtl_dir/skip_counter.v" \
    ]
    read_xdc "$rtl_dir/constraints.xdc"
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
