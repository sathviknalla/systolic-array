`timescale 1ns / 1ps

// High-frequency Sky130A pipelined INT8 output-stationary systolic array
// Registered I/O boundary + 2-level registered reset/control/shift_amt fanout trees
// Every internal combinational path <= 6 standard-cell logic levels
module systolic_array_pipe #(
    parameter N = 4,
    parameter K = 4,
    parameter GATE = 1
)(
    input  wire               clk,
    input  wire               rst,        // synchronous active-high reset
    input  wire               start,
    input  wire [N*K*8-1:0]   act_in,
    input  wire [N*K*8-1:0]   wgt_in,
    input  wire [4:0]         shift_amt,
    output wire [N*N*8-1:0]   c_out,
    output wire [15:0]        skip_count,
    output wire               done,
    output reg  [15:0]        total_cycles
);

    // ------------------------------------------------------------------
    // Registered input boundary + 2-level reset/shift_amt fanout trees
    // ------------------------------------------------------------------
    (* keep = "true" *) reg rst_root;
    (* keep = "true" *) reg rst_ctrl;
    (* keep = "true" *) reg [N-1:0] rst_row;
    (* keep = "true" *) reg [N-1:0] rst_buf;
    (* keep = "true" *) reg [N-1:0] rst_rq;

    reg start_r;
    reg [N*K*8-1:0] act_in_r;
    reg [N*K*8-1:0] wgt_in_r;
    reg [4:0]       shift_amt_r;
    (* keep = "true" *) reg [4:0] shift_row [0:N-1];

    integer r, r2;
    always @(posedge clk) begin
        rst_root <= rst;
        rst_ctrl <= rst_root;
        for (r = 0; r < N; r = r + 1) begin
            rst_row[r]   <= rst_root;
            rst_buf[r]   <= rst_root;
            rst_rq[r]    <= rst_root;
            shift_row[r] <= shift_amt_r;
        end
    end

    always @(posedge clk) begin
        if (rst_ctrl) begin
            start_r     <= 1'b0;
            shift_amt_r <= 5'd0;
        end else begin
            start_r     <= start;
            shift_amt_r <= shift_amt;
        end
        act_in_r <= act_in;
        wgt_in_r <= wgt_in;
    end

    // ------------------------------------------------------------------
    // Controller + row-replicated control fanout registers
    // ------------------------------------------------------------------
    wire load_en, shift_en, drain_en;
    cycle_ctrl_pipe #(.N(N), .K(K)) ctrl_inst (
        .clk(clk), .rst(rst_ctrl), .start(start_r),
        .load_en(load_en), .shift_en(shift_en), .drain_en(drain_en), .done(done)
    );

    (* keep = "true" *) reg [N-1:0] load_row;
    (* keep = "true" *) reg [N-1:0] drain_row;
    (* keep = "true" *) reg [N-1:0] load_buf_a, shift_buf_a, load_buf_b, shift_buf_b;

    always @(posedge clk) begin
        if (rst_ctrl) begin
            total_cycles <= 16'd0;
            load_row     <= {N{1'b0}};
            drain_row    <= {N{1'b0}};
            load_buf_a   <= {N{1'b0}};
            shift_buf_a  <= {N{1'b0}};
            load_buf_b   <= {N{1'b0}};
            shift_buf_b  <= {N{1'b0}};
        end else begin
            if (start_r) total_cycles <= 16'd0;
            else if (load_en || shift_en || drain_en) total_cycles <= total_cycles + 16'd1;

            for (r2 = 0; r2 < N; r2 = r2 + 1) begin
                load_row[r2]    <= load_en;
                drain_row[r2]   <= drain_en;
                load_buf_a[r2]  <= load_en;
                shift_buf_a[r2] <= shift_en;
                load_buf_b[r2]  <= load_en;
                shift_buf_b[r2] <= shift_en;
            end
        end
    end

    // ------------------------------------------------------------------
    // Skewed shift buffers (with 1-cycle matched delay for load_row)
    // ------------------------------------------------------------------
    wire [7:0] a_wires       [0:N-1][0:N];
    wire       a_valid_wires [0:N-1][0:N];
    wire [7:0] b_wires       [0:N][0:N-1];
    wire       b_valid_wires [0:N][0:N-1];

    genvar i, j;
    generate
        for (i = 0; i < N; i = i + 1) begin : act_bufs
            shiftbuf_pipe #(.K(K), .SKEW(i)) act_buf_inst (
                .clk(clk), .rst(rst_buf[i]),
                .load_en(load_buf_a[i]), .shift_en(shift_buf_a[i]),
                .data_in(act_in_r[i*K*8 +: K*8]),
                .d_out(a_wires[i][0]), .valid_out(a_valid_wires[i][0])
            );
        end

        for (j = 0; j < N; j = j + 1) begin : wgt_bufs
            shiftbuf_pipe #(.K(K), .SKEW(j)) wgt_buf_inst (
                .clk(clk), .rst(rst_buf[j]),
                .load_en(load_buf_b[j]), .shift_en(shift_buf_b[j]),
                .data_in(wgt_in_r[j*K*8 +: K*8]),
                .d_out(b_wires[0][j]), .valid_out(b_valid_wires[0][j])
            );
        end
    endgenerate

    // ------------------------------------------------------------------
    // Pipelined PE array + 3-stage pipelined requantizers
    // ------------------------------------------------------------------
    wire [N*N-1:0]     skip_pulses;
    wire signed [31:0] acc_wires [0:N-1][0:N-1];

    generate
        for (i = 0; i < N; i = i + 1) begin : row
            for (j = 0; j < N; j = j + 1) begin : col
                pe_cell_pipe #(.GATE(GATE)) pe_inst (
                    .clk(clk),
                    .rst(rst_row[i]),
                    .load(load_row[i]),
                    .drain_en(drain_row[i]),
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

                requant_unit_pipe rq_inst (
                    .clk(clk),
                    .rst(rst_rq[i]),
                    .acc(acc_wires[i][j]),
                    .shift_amt(shift_row[i]),
                    .c_out(c_out[(i*N+j)*8 +: 8])
                );
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // Pipelined skip counter (cleared cleanly at load_en)
    // ------------------------------------------------------------------
    skip_counter_pipe #(.N(N)) skip_cnt_inst (
        .clk(clk),
        .rst(rst_ctrl),
        .clear(load_en),
        .skip_pulses(skip_pulses),
        .skip_count(skip_count)
    );

endmodule
