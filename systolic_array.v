module systolic_array #(
    parameter N = 4,
    parameter K = 4,
    parameter GATE = 1
)(
    input clk,
    input rst,
    input start,
    input [N*K*8-1:0] act_in,
    input [N*K*8-1:0] wgt_in,
    input [4:0] shift_amt,
    output [N*N*8-1:0] c_out,
    output [15:0] skip_count,
    output done,
    output reg [15:0] total_cycles
);

    wire load_en, shift_en;
    
    cycle_ctrl #(
        .N(N), .K(K)
    ) ctrl_inst (
        .clk(clk), .rst(rst), .start(start),
        .load_en(load_en), .shift_en(shift_en), .done(done)
    );
    
    // Cycle counter for testbench self-checking (ignores start while a run is active)
    always @(posedge clk or posedge rst) begin
        if (rst) total_cycles <= 0;
        else if (load_en) total_cycles <= 1;
        else if (shift_en) total_cycles <= total_cycles + 1;
    end

    wire [7:0] a_wires [0:N-1][0:N];
    wire       a_valid_wires [0:N-1][0:N];
    wire [7:0] b_wires [0:N][0:N-1];
    wire       b_valid_wires [0:N][0:N-1];

    genvar i, j;
    generate
        // Activation shift buffers (per row)
        for (i = 0; i < N; i = i + 1) begin : act_bufs
            shiftbuf #(
                .K(K), .SKEW(i)
            ) act_buf_inst (
                .clk(clk), .rst(rst),
                .load_en(load_en), .shift_en(shift_en),
                .data_in(act_in[i*K*8 +: K*8]),
                .d_out(a_wires[i][0]),
                .valid_out(a_valid_wires[i][0])
            );
        end
        
        // Weight shift buffers (per column)
        for (j = 0; j < N; j = j + 1) begin : wgt_bufs
            shiftbuf #(
                .K(K), .SKEW(j)
            ) wgt_buf_inst (
                .clk(clk), .rst(rst),
                .load_en(load_en), .shift_en(shift_en),
                .data_in(wgt_in[j*K*8 +: K*8]),
                .d_out(b_wires[0][j]),
                .valid_out(b_valid_wires[0][j])
            );
        end
    endgenerate

    wire [N*N-1:0] skip_pulses;
    wire signed [31:0] acc_wires [0:N-1][0:N-1];

    generate
        for (i = 0; i < N; i = i + 1) begin : row
            for (j = 0; j < N; j = j + 1) begin : col
                pe_cell #(
                    .GATE(GATE)
                ) pe_inst (
                    .clk(clk),
                    .rst(rst),
                    .load(load_en),
                    .a_in(a_wires[i][j]),
                    .a_valid_in(a_valid_wires[i][j]),
                    .b_in(b_wires[i][j]),
                    .b_valid_in(b_valid_wires[i][j]),
                    .a_out(a_wires[i][j+1]),
                    .a_valid_out(a_valid_wires[i][j+1]),
                    .b_out(b_wires[i+1][j]),
                    .b_valid_out(b_valid_wires[i+1][j]),
                    .acc(acc_wires[i][j]),
                    .skip(skip_pulses[i*N + j])
                );
                
                requant_unit rq_inst (
                    .acc(acc_wires[i][j]),
                    .shift_amt(shift_amt),
                    .c_out(c_out[(i*N+j)*8 +: 8])
                );
            end
        end
    endgenerate

    skip_counter #(.N(N)) skip_cnt_inst (
        .clk(clk),
        .rst(rst),
        .start(load_en),
        .skip_pulses(skip_pulses),
        .skip_count(skip_count)
    );

endmodule
