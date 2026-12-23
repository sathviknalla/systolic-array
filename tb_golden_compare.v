`timescale 1ns/1ps

module tb_golden_compare();
    parameter N = 4;
    parameter K = 4;
    parameter GATE = 1;
    parameter NUM_CASES = 100;

    reg clk, rst, start;
    reg [4:0] shift_amt;
    reg [N*K*8-1:0] act_in_flat;
    reg [N*K*8-1:0] wgt_in_flat;

    wire [N*N*8-1:0] c_out_flat;
    wire [15:0] skip_count;
    wire done;
    wire [15:0] total_cycles;

    systolic_array #(.N(N), .K(K), .GATE(GATE)) dut (
        .clk(clk), .rst(rst), .start(start),
        .act_in(act_in_flat), .wgt_in(wgt_in_flat),
        .shift_amt(shift_amt),
        .c_out(c_out_flat),
        .skip_count(skip_count),
        .done(done),
        .total_cycles(total_cycles)
    );

    always #5 clk = ~clk;

    integer fd_a, fd_b, fd_s, fd_out, c, i, k, j, rc;
    reg [7:0] byte_val;

    initial begin
        clk = 0; rst = 1; start = 0; shift_amt = 0;
        act_in_flat = 0; wgt_in_flat = 0;

        fd_a = $fopen("vec_a.hex", "r");
        fd_b = $fopen("vec_b.hex", "r");
        fd_s = $fopen("vec_shift.hex", "r");
        fd_out = $fopen("rtl_out.hex", "w");
        if (fd_a == 0 || fd_b == 0 || fd_s == 0 || fd_out == 0) begin
            $display("FAIL: Could not open vector files.");
            $fatal(1);
        end

        repeat (2) @(posedge clk);
        rst = 0;

        for (c = 0; c < NUM_CASES; c = c + 1) begin
            rc = $fscanf(fd_s, "%h\n", shift_amt);
            for (i = 0; i < N; i = i + 1) begin
                for (k = 0; k < K; k = k + 1) begin
                    rc = $fscanf(fd_a, "%h\n", byte_val);
                    act_in_flat[(i*K + k)*8 +: 8] = byte_val;
                end
            end
            for (j = 0; j < N; j = j + 1) begin
                for (k = 0; k < K; k = k + 1) begin
                    rc = $fscanf(fd_b, "%h\n", byte_val);
                    wgt_in_flat[(j*K + k)*8 +: 8] = byte_val;
                end
            end

            @(posedge clk); start = 1;
            @(posedge clk); start = 0;
            wait(done);
            @(posedge clk);

            $fwrite(fd_out, "%04x %04x", total_cycles, skip_count);
            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    $fwrite(fd_out, " %02x", c_out_flat[(i*N + j)*8 +: 8]);
                end
            end
            $fwrite(fd_out, "\n");
        end

        $fclose(fd_a);
        $fclose(fd_b);
        $fclose(fd_s);
        $fclose(fd_out);
        $finish;
    end
endmodule
