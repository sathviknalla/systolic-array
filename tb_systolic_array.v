`timescale 1ns/1ps

module tb_systolic_array();
    parameter N = 4;
    parameter K = 4;
    parameter GATE = 1;
    parameter NUM_RAND = 100;

    reg clk, rst, start;
    reg [4:0] shift_amt;
    reg signed [7:0] A [0:N-1][0:K-1];
    reg signed [7:0] B [0:K-1][0:N-1];

    wire [N*N*8-1:0] c_out_flat;
    wire [15:0] skip_count;
    wire done;
    wire [15:0] total_cycles;

    reg [N*K*8-1:0] act_in_flat;
    reg [N*K*8-1:0] wgt_in_flat;

    integer i, j, k, t;
    always @(*) begin
        for (i = 0; i < N; i = i + 1) begin
            for (k = 0; k < K; k = k + 1) begin
                act_in_flat[(i*K + k)*8 +: 8] = A[i][k];
            end
        end
        for (j = 0; j < N; j = j + 1) begin
            for (k = 0; k < K; k = k + 1) begin
                wgt_in_flat[(j*K + k)*8 +: 8] = B[k][j];
            end
        end
    end

    systolic_array #(
        .N(N), .K(K), .GATE(GATE)
    ) dut (
        .clk(clk), .rst(rst), .start(start),
        .act_in(act_in_flat), .wgt_in(wgt_in_flat),
        .shift_amt(shift_amt),
        .c_out(c_out_flat),
        .skip_count(skip_count),
        .done(done),
        .total_cycles(total_cycles)
    );

    always #5 clk = ~clk;

    reg signed [31:0] golden_acc [0:N-1][0:N-1];
    reg signed [7:0]  golden_c   [0:N-1][0:N-1];
    reg signed [31:0] shifted;
    integer expected_skips;
    integer fail_count = 0;
    integer seed = 32'h5A17_C0DE;
    integer cycles_after_done;
    integer expected_latency;

    task compute_golden;
        begin
            expected_skips = 0;
            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    golden_acc[i][j] = 0;
                    for (k = 0; k < K; k = k + 1) begin
                        golden_acc[i][j] = golden_acc[i][j] + A[i][k] * B[k][j];
                        if (A[i][k] == 0 || B[k][j] == 0)
                            expected_skips = expected_skips + 1;
                    end
                    shifted = golden_acc[i][j] >>> shift_amt;
                    if (shifted > 127)       golden_c[i][j] = 8'sd127;
                    else if (shifted < -128) golden_c[i][j] = -8'sd128;
                    else                     golden_c[i][j] = shifted[7:0];
                end
            end
        end
    endtask

    task run_test;
        input integer test_num;
        input integer verbose;
        begin
            compute_golden();

            @(posedge clk);
            start = 1;
            @(posedge clk);
            start = 0;

            wait(done);
            @(posedge clk);

            expected_latency = 1 + (2*N - 2) + K;
            if (verbose)
                $display("Test %0d Complete. Latency: %0d cycles, zero-gated MACs: %0d",
                         test_num, total_cycles, skip_count);

            if (total_cycles !== expected_latency) begin
                $display("  [FAIL] Test %0d total_cycles mismatch. Expected %0d, Got %0d",
                         test_num, expected_latency, total_cycles);
                fail_count = fail_count + 1;
            end

            if (skip_count !== expected_skips) begin
                $display("  [FAIL] Test %0d zero-gate count mismatch. Expected %0d, Got %0d",
                         test_num, expected_skips, skip_count);
                fail_count = fail_count + 1;
            end

            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    if ($signed(c_out_flat[(i*N+j)*8 +: 8]) !== golden_c[i][j]) begin
                        $display("  [FAIL] Test %0d C[%0d][%0d] mismatch. Expected %0d, Got %0d",
                            test_num, i, j, golden_c[i][j], $signed(c_out_flat[(i*N+j)*8 +: 8]));
                        fail_count = fail_count + 1;
                    end
                end
            end
        end
    endtask

    initial begin
        clk = 0; rst = 1; start = 0; shift_amt = 2;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = 0;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 0;

        #20 rst = 0;

        // 1. Dense (0% sparsity)
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = ((i+k) % 12) + 1;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = ((j+k) % 12) + 1;
        run_test(1, 1);

        // Verify total_cycles holds steady after done
        cycles_after_done = total_cycles;
        repeat (5) @(posedge clk);
        if (total_cycles !== cycles_after_done) begin
            $display("  [FAIL] total_cycles kept counting after done (%0d -> %0d)",
                     cycles_after_done, total_cycles);
            fail_count = fail_count + 1;
        end

        // 2. Sparse (~75% sparsity)
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = ((i+k)%4==0) ? 8'sd5 : 8'sd0;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = ((j+k)%3==0) ? 8'sd7 : 8'sd0;
        run_test(2, 1);

        // 3. Positive saturation (+127 * +127)
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = 8'sd127;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 8'sd127;
        run_test(3, 1);

        // 3b. Negative saturation clamp (-128 * +127, shift_amt = 2 -> clamps to -128)
        shift_amt = 2;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = -8'sd128;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 8'sd127;
        run_test(31, 1);
        for (i=0; i<N; i=i+1) for (j=0; j<N; j=j+1) begin
            if ($signed(c_out_flat[(i*N+j)*8 +: 8]) !== -8'sd128) begin
                $display("  [FAIL] Test 3b expected clamp -128 at C[%0d][%0d], got %0d",
                         i, j, $signed(c_out_flat[(i*N+j)*8 +: 8]));
                fail_count = fail_count + 1;
            end
        end

        // 3c. Mid-run start pulse must NOT reset total_cycles or corrupt output
        shift_amt = 2;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = ((i+k)%7) + 1;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = ((j+k)%5) + 1;
        compute_golden();
        @(posedge clk); start = 1;
        @(posedge clk); start = 0;
        repeat (3) @(posedge clk);
        start = 1; @(posedge clk); start = 0; // spurious start mid-run
        wait(done); @(posedge clk);
        expected_latency = 1 + (2*N - 2) + K;
        if (total_cycles !== expected_latency) begin
            $display("  [FAIL] Test 3c mid-run start corrupted total_cycles: expected %0d, got %0d",
                     expected_latency, total_cycles);
            fail_count = fail_count + 1;
        end
        for (i=0; i<N; i=i+1) for (j=0; j<N; j=j+1) begin
            if ($signed(c_out_flat[(i*N+j)*8 +: 8]) !== golden_c[i][j]) begin
                $display("  [FAIL] Test 3c C[%0d][%0d] mismatch after mid-run start", i, j);
                fail_count = fail_count + 1;
            end
        end
        $display("Test 3b (-128 clamp) and 3c (mid-run start ignore) Complete.");

        // 4. All-zero valid inputs (padding isolation check)
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = 8'sd0;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 8'sd0;
        run_test(4, 1);

        // 5. Extreme INT8 values: -128 * -128 and -128 * 127
        shift_amt = 8;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = -8'sd128;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = ((k+j)%2 == 0) ? -8'sd128 : 8'sd127;
        run_test(5, 1);

        // 6. Mid-run reset recovery test
        @(posedge clk);
        start = 1;
        @(posedge clk);
        start = 0;
        repeat (3) @(posedge clk);
        rst = 1;
        repeat (2) @(posedge clk);
        rst = 0;
        // Back-to-back run immediately after reset recovery
        shift_amt = 4;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = -8'sd17 + i - k;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 8'sd9 - j + k;
        run_test(6, 1);

        // 7. Back-to-back random signed trials (no reset between runs)
        for (t = 0; t < NUM_RAND; t = t + 1) begin
            shift_amt = $random(seed) & 5'h0F;
            for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1)
                A[i][k] = ($random(seed) % 4 == 0) ? 8'sd0 : $random(seed);
            for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1)
                B[k][j] = ($random(seed) % 4 == 0) ? 8'sd0 : $random(seed);
            run_test(100 + t, 0);
        end
        $display("Random signed tests (%0dx%0d, GATE=%0d): %0d trials complete.", N, K, GATE, NUM_RAND);

        if (fail_count == 0) begin
            $display("ALL TESTS PASSED (%0dx%0d, GATE=%0d)!", N, K, GATE);
            $finish;
        end else begin
            $display("FAILED with %0d errors.", fail_count);
            $fatal(1);
        end
    end
endmodule
