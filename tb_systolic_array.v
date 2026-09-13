`timescale 1ns/1ps

module tb_systolic_array();
    parameter N = 4;
    parameter K = 4;
    
    reg clk, rst, start;
    reg [4:0] shift_amt;
    reg [7:0] A [0:N-1][0:K-1];
    reg [7:0] B [0:K-1][0:N-1];
    
    wire [N*N*8-1:0] c_out_flat;
    wire [15:0] skip_count;
    wire done;
    wire [15:0] total_cycles;
    
    // Flatten arrays for module input
    reg [N*K*8-1:0] act_in_flat;
    reg [N*K*8-1:0] wgt_in_flat;
    
    integer i, j, k;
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
        .N(N), .K(K)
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
    reg signed [7:0] golden_c [0:N-1][0:N-1];
    reg signed [31:0] shifted;
    integer expected_skips;
    integer fail_count = 0;

    task run_test;
        input integer test_num;
        input integer expect_skips;
        begin
            expected_skips = expect_skips;
            
            // Compute Golden Model
            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    golden_acc[i][j] = 0;
                    for (k = 0; k < K; k = k + 1) begin
                        golden_acc[i][j] = golden_acc[i][j] + $signed(A[i][k]) * $signed(B[k][j]);
                    end
                    shifted = golden_acc[i][j] >>> shift_amt;
                    if (shifted > 127) golden_c[i][j] = 8'sd127;
                    else if (shifted < -128) golden_c[i][j] = -8'sd128;
                    else golden_c[i][j] = shifted[7:0];
                end
            end
            
            // Run RTL
            @(posedge clk);
            start = 1;
            @(posedge clk);
            start = 0;
            
            wait(done);
            @(posedge clk);
            
            // Verify
            $display("Test %0d Complete. Latency: %0d cycles.", test_num, total_cycles);
            if (skip_count !== expected_skips) begin
                $display("  [FAIL] Skip count mismatch. Expected %0d, Got %0d", expected_skips, skip_count);
                fail_count = fail_count + 1;
            end
            
            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    if ($signed(c_out_flat[(i*N+j)*8 +: 8]) !== golden_c[i][j]) begin
                        $display("  [FAIL] C[%0d][%0d] mismatch. Expected %0d, Got %0d", 
                            i, j, golden_c[i][j], $signed(c_out_flat[(i*N+j)*8 +: 8]));
                        fail_count = fail_count + 1;
                    end
                end
            end
        end
    endtask

    initial begin
        clk = 0; rst = 1; start = 0; shift_amt = 2;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k]=0;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j]=0;
        
        #20 rst = 0;
        
        // 1. Dense (0% sparsity)
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = (i+k+1);
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = (j+k+1);
        run_test(1, 0); // 0 skips expected
        
        // 2. Sparse (75% sparsity)
        expected_skips = 0;
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) begin A[i][k] = ((i+k)%4==0) ? 5 : 0; end
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) begin B[k][j] = ((j+k)%3==0) ? 7 : 0; end
        for (i=0; i<N; i=i+1) for (j=0; j<N; j=j+1) for (k=0; k<K; k=k+1) begin
            if (A[i][k]==0 || B[k][j]==0) expected_skips = expected_skips + 1;
        end
        run_test(2, expected_skips);
        
        // 3. Saturation
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = 8'sd127;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 8'sd127;
        run_test(3, 0);
        
        // 4. Padding isolation (Catch Sec 6 bug)
        // Send a 1x1 matrix of valid data in a 4x4 array
        // Rest are zeroes, which are technically valid=1 padded zeroes for testing sparsity
        // But the pipeline skew itself injects valid=0 padding.
        // We will make ALL inputs 0, which means valid=1 but data=0.
        // This will result in N*N*K skips (4*4*4 = 64 skips).
        // If the bug exists, skip count will be WAY higher due to invalid padding.
        for (i=0; i<N; i=i+1) for (k=0; k<K; k=k+1) A[i][k] = 0;
        for (k=0; k<K; k=k+1) for (j=0; j<N; j=j+1) B[k][j] = 0;
        run_test(4, N*N*K);
        
        if (fail_count == 0) $display("ALL TESTS PASSED!");
        else $display("FAILED with %0d errors.", fail_count);
        $finish;
    end
endmodule
