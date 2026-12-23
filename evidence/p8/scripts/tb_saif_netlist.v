`timescale 1ns/1ps

module tb_saif_netlist();
    localparam integer NUM_MAT = 1000;
    localparam real HALF_PERIOD = 6.00; // 12.00 ns period (83.33 MHz — clean margin on both GATE=1 & GATE=0)

    reg clk = 1'b0;
    reg rst = 1'b1;
    reg start = 1'b0;
    reg [127:0] act_in = 128'd0;
    reg [127:0] wgt_in = 128'd0;
    reg [4:0]   shift_amt = 5'd4;

    wire [127:0] c_out;
    wire [15:0]  skip_count;
    wire         done;
    wire [15:0]  total_cycles;

    systolic_array dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .act_in(act_in),
        .wgt_in(wgt_in),
        .shift_amt(shift_amt),
        .c_out(c_out),
        .skip_count(skip_count),
        .done(done),
        .total_cycles(total_cycles)
    );

    always #(HALF_PERIOD) clk = ~clk;

    reg [127:0] mem_act [0:NUM_MAT-1];
    reg [127:0] mem_wgt [0:NUM_MAT-1];
    reg [127:0] mem_exp [0:NUM_MAT-1];

    integer m;
    integer fails = 0;
    reg [1023:0] f_act, f_wgt, f_exp;

    initial begin
        if (!$value$plusargs("ACT=%s", f_act)) $fatal(1, "Missing +ACT=");
        if (!$value$plusargs("WGT=%s", f_wgt)) $fatal(1, "Missing +WGT=");
        if (!$value$plusargs("EXP=%s", f_exp)) $fatal(1, "Missing +EXP=");
        $readmemh(f_act, mem_act);
        $readmemh(f_wgt, mem_wgt);
        $readmemh(f_exp, mem_exp);

        // Reset (wait long enough for GSR in simprims_ver glbl)
        rst = 1'b1;
        repeat (15) @(posedge clk);
        rst = 1'b0;
        repeat (2) @(posedge clk);

        for (m = 0; m < NUM_MAT; m = m + 1) begin
            @(negedge clk);
            act_in = mem_act[m];
            wgt_in = mem_wgt[m];
            start  = 1'b1;
            @(negedge clk);
            start  = 1'b0;
            @(posedge done);
            @(negedge clk);
            if (c_out !== mem_exp[m]) begin
                fails = fails + 1;
                if (fails <= 5)
                    $display("[FAIL] mat=%0d exp=%032h got=%032h", m, mem_exp[m], c_out);
            end
        end

        if (fails == 0)
            $display("NETLIST_SIM PASS matrices=%0d fails=0", NUM_MAT);
        else
            $display("NETLIST_SIM FAIL matrices=%0d fails=%0d", NUM_MAT, fails);
        $finish;
    end
endmodule
