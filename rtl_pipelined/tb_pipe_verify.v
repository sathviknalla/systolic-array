`timescale 1ns / 1ps

module tb_pipe_verify #(
    parameter N = 4,
    parameter K = 4,
    parameter GATE = 1,
    parameter NTESTS = 500
);
    reg clk = 0;
    reg rst = 1;
    reg start = 0;
    reg [N*K*8-1:0] act_in = 0;
    reg [N*K*8-1:0] wgt_in = 0;
    reg [4:0] shift_amt = 0;
    wire [N*N*8-1:0] c_out;
    wire [15:0] skip_count;
    wire done;
    wire [15:0] total_cycles;

    systolic_array_pipe #(.N(N), .K(K), .GATE(GATE)) dut (
        .clk(clk), .rst(rst), .start(start),
        .act_in(act_in), .wgt_in(wgt_in), .shift_amt(shift_amt),
        .c_out(c_out), .skip_count(skip_count), .done(done), .total_cycles(total_cycles)
    );

    always #2 clk = ~clk;

    reg signed [7:0] A [0:N-1][0:K-1];
    reg signed [7:0] B [0:K-1][0:N-1];
    integer i, j, k, t, errs, skip_errs, exp_skips, acc, sh, got, exp_c, seed;
    integer cyc_seen;

    task run_one;
        input integer mode; // 0=random, 1=all_neg128, 2=all_127, 3=neg128_x_127, 4=all_zero, 5=sparse90
        input integer sa;
        begin
            exp_skips = 0;
            for (i = 0; i < N; i = i + 1) begin
                for (k = 0; k < K; k = k + 1) begin
                    case (mode)
                        0: A[i][k] = $random(seed);
                        1: A[i][k] = -8'sd128;
                        2: A[i][k] = 8'sd127;
                        3: A[i][k] = -8'sd128;
                        4: A[i][k] = 8'sd0;
                        5: A[i][k] = (($random(seed) & 32'hF) == 0) ? $random(seed) : 8'sd0;
                        default: A[i][k] = $random(seed);
                    endcase
                    act_in[(i*K+k)*8 +: 8] = A[i][k];
                end
            end
            for (k = 0; k < K; k = k + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    case (mode)
                        0: B[k][j] = $random(seed);
                        1: B[k][j] = -8'sd128;
                        2: B[k][j] = 8'sd127;
                        3: B[k][j] = 8'sd127;
                        4: B[k][j] = 8'sd0;
                        5: B[k][j] = (($random(seed) & 32'hF) == 0) ? $random(seed) : 8'sd0;
                        default: B[k][j] = $random(seed);
                    endcase
                    wgt_in[(j*K+k)*8 +: 8] = B[k][j];
                end
            end
            for (i = 0; i < N; i = i + 1)
                for (j = 0; j < N; j = j + 1)
                    for (k = 0; k < K; k = k + 1)
                        if (A[i][k] == 0 || B[k][j] == 0)
                            exp_skips = exp_skips + 1;

            shift_amt = sa[4:0];
            @(posedge clk); start = 1;
            @(posedge clk); start = 0;
            wait(done === 1'b1);
            @(posedge clk);
            cyc_seen = total_cycles;

            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    acc = 0;
                    for (k = 0; k < K; k = k + 1)
                        acc = acc + $signed(A[i][k]) * $signed(B[k][j]);
                    sh = acc >>> sa;
                    if (sh > 127) exp_c = 127;
                    else if (sh < -128) exp_c = -128;
                    else exp_c = sh;
                    got = $signed(c_out[(i*N+j)*8 +: 8]);
                    if (got !== exp_c) begin
                        $display("FAIL N=%0d GATE=%0d mode=%0d t=%0d (%0d,%0d): got=%0d exp=%0d acc=%0d sa=%0d",
                                 N, GATE, mode, t, i, j, got, exp_c, acc, sa);
                        errs = errs + 1;
                        if (errs >= 10) $fatal(1);
                    end
                end
            end
            if (skip_count !== exp_skips[15:0]) begin
                $display("SKIP FAIL N=%0d GATE=%0d mode=%0d t=%0d: got=%0d exp=%0d",
                         N, GATE, mode, t, skip_count, exp_skips);
                skip_errs = skip_errs + 1;
                if (skip_errs >= 10) $fatal(1);
            end
        end
    endtask

    initial begin
        seed = 32'hC0FFEE42;
        errs = 0;
        skip_errs = 0;
        t = 0;
        repeat(6) @(posedge clk);
        rst = 0;
        repeat(4) @(posedge clk);

        // Directed extremes (including -128 clamping and shift amounts)
        run_one(1, 0);   // -128 * -128 -> clamp +127
        run_one(1, 10);  // -128 * -128 >> 10
        run_one(2, 0);   // 127 * 127 -> clamp +127
        run_one(3, 0);   // -128 * 127 -> clamp -128
        run_one(3, 9);   // -128 * 127 >> 9
        run_one(4, 0);   // all zero
        run_one(5, 0);   // 94% sparse

        // Random back-to-back trials
        for (t = 1; t <= NTESTS; t = t + 1) begin
            run_one((t % 5 == 0) ? 5 : 0, t % 17);
        end

        // Mid-run reset test followed by clean run
        shift_amt = 5'd0;
        @(posedge clk); start = 1;
        @(posedge clk); start = 0;
        repeat(5) @(posedge clk);
        rst = 1;
        repeat(6) @(posedge clk);
        rst = 0;
        repeat(4) @(posedge clk);
        run_one(0, 7);

        if (errs == 0 && skip_errs == 0)
            $display("PASS N=%0d K=%0d GATE=%0d tests=%0d+8 total_cycles=%0d errs=0 skip_errs=0",
                     N, K, GATE, NTESTS, cyc_seen);
        else begin
            $display("FAIL N=%0d K=%0d GATE=%0d errs=%0d skip_errs=%0d", N, K, GATE, errs, skip_errs);
            $fatal(1);
        end
        $finish;
    end
endmodule
