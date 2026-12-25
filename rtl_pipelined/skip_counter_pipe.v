`timescale 1ns / 1ps

// Ultra-short critical-path skip counter (every stage <= 4 gate levels):
//   S1: 2-bit popcounts (0..2)
//   S2: pair sum (0..4)
//   S3: quad sum (0..8)
//   S4: remaining reduction (for N=4: 0..16 -> 5 bits)
//   S5: 4x4-bit nibble-pipelined 16-bit accumulator (4-bit adders only!)
module skip_counter_pipe #(
    parameter N = 4
)(
    input  wire            clk,
    input  wire            rst,
    input  wire            clear,
    input  wire [N*N-1:0]  skip_pulses,
    output wire [15:0]     skip_count
);
    localparam TOTAL = N * N;
    localparam P2 = (TOTAL + 1) / 2;
    localparam P4 = (P2 + 1) / 2;
    localparam P8 = (P4 + 1) / 2;

    reg [1:0] s1 [0:P2-1];
    reg [2:0] s2 [0:P4-1];
    reg [3:0] s3 [0:P8-1];
    reg [8:0] step_sum;

    integer i;
    reg [8:0] tmp;
    always @(posedge clk) begin
        if (rst || clear) begin
            for (i = 0; i < P2; i = i + 1) s1[i] <= 2'd0;
            for (i = 0; i < P4; i = i + 1) s2[i] <= 3'd0;
            for (i = 0; i < P8; i = i + 1) s3[i] <= 4'd0;
            step_sum <= 9'd0;
        end else begin
            for (i = 0; i < P2; i = i + 1)
                s1[i] <= ((2*i < TOTAL) ? skip_pulses[2*i] : 1'b0)
                       + ((2*i+1 < TOTAL) ? skip_pulses[2*i+1] : 1'b0);
            for (i = 0; i < P4; i = i + 1)
                s2[i] <= ((2*i < P2) ? {1'b0, s1[2*i]} : 3'd0)
                       + ((2*i+1 < P2) ? {1'b0, s1[2*i+1]} : 3'd0);
            for (i = 0; i < P8; i = i + 1)
                s3[i] <= ((2*i < P4) ? {1'b0, s2[2*i]} : 4'd0)
                       + ((2*i+1 < P4) ? {1'b0, s2[2*i+1]} : 4'd0);
            tmp = 9'd0;
            for (i = 0; i < P8; i = i + 1)
                tmp = tmp + {5'd0, s3[i]};
            step_sum <= tmp;
        end
    end

    // 4-bit nibble-pipelined 16-bit accumulator
    reg [3:0] sk0, sk1, sk2, sk3;
    reg [3:0] sk0_d1, sk0_d2, sk0_d3, sk1_d1, sk1_d2, sk2_d1;
    reg       sc0, sc1, sc2;
    reg [3:0] add1_r, add2_r;
    reg       add3_r;

    always @(posedge clk) begin
        if (rst || clear) begin
            sk0 <= 4'd0; sk1 <= 4'd0; sk2 <= 4'd0; sk3 <= 4'd0;
            sk0_d1 <= 4'd0; sk0_d2 <= 4'd0; sk0_d3 <= 4'd0;
            sk1_d1 <= 4'd0; sk1_d2 <= 4'd0; sk2_d1 <= 4'd0;
            sc0 <= 1'b0; sc1 <= 1'b0; sc2 <= 1'b0;
            add1_r <= 4'd0; add2_r <= 4'd0; add3_r <= 1'b0;
        end else begin
            {sc0, sk0} <= {1'b0, sk0} + {1'b0, step_sum[3:0]};
            add1_r     <= step_sum[7:4];
            add2_r     <= {3'd0, step_sum[8]};

            {sc1, sk1} <= {1'b0, sk1} + {1'b0, add1_r} + {4'd0, sc0};
            sk0_d1     <= sk0;
            add3_r     <= add2_r[0];

            {sc2, sk2} <= {1'b0, sk2} + {4'd0, add3_r} + {4'd0, sc1};
            sk1_d1     <= sk1;
            sk0_d2     <= sk0_d1;

            sk3    <= sk3 + {3'd0, sc2};
            sk2_d1 <= sk2;
            sk1_d2 <= sk1_d1;
            sk0_d3 <= sk0_d2;
        end
    end

    assign skip_count = {sk3, sk2_d1, sk1_d2, sk0_d3};
endmodule
