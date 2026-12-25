`timescale 1ns / 1ps

// Pipelined controller for systolic_array_pipe
// Matches exact pipeline latency: P0 + M1 + M2 + A1 + A2..A5 + R1..R3
module cycle_ctrl_pipe #(
    parameter N = 4,
    parameter K = 4
)(
    input  wire clk,
    input  wire rst,
    input  wire start,
    output reg  load_en,
    output reg  shift_en,
    output reg  drain_en,
    output reg  done
);
    // Compute cycles until last PE's last product is latched into (acc_sum, acc_cry):
    //   (2*N - 2) propagation hops + K elements + 5 pipeline stages (P0a, P0b, M1, M2, A1)
    localparam COMPUTE_CYCLES = (2*N - 2) + K + 5;
    // Drain cycles: 8-stage 4-bit nibble CPA (8) + R1, R2a, R2b, R3a, R3b (5) + 1 margin = 14
    // (also covers skip_counter_pipe S1..S4 + nibble pipeline flush)
    localparam DRAIN_CYCLES   = 14;

    // One-hot shift-register counter eliminates 16-bit comparator critical path entirely!
    localparam [1:0] IDLE    = 2'd0;
    localparam [1:0] LOAD    = 2'd1;
    localparam [1:0] COMPUTE = 2'd2;
    localparam [1:0] DRAIN   = 2'd3;

    reg [1:0] state;
    reg [COMPUTE_CYCLES-1:0] comp_sr;
    reg [DRAIN_CYCLES-1:0]   drain_sr;

    always @(posedge clk) begin
        if (rst) begin
            state    <= IDLE;
            comp_sr  <= {COMPUTE_CYCLES{1'b0}};
            drain_sr <= {DRAIN_CYCLES{1'b0}};
            load_en  <= 1'b0;
            shift_en <= 1'b0;
            drain_en <= 1'b0;
            done     <= 1'b0;
        end else begin
            load_en  <= 1'b0;
            shift_en <= 1'b0;
            drain_en <= 1'b0;
            done     <= 1'b0;

            case (state)
                IDLE: begin
                    if (start) begin
                        state   <= LOAD;
                        load_en <= 1'b1;
                    end
                end
                LOAD: begin
                    state    <= COMPUTE;
                    shift_en <= 1'b1;
                    comp_sr  <= {{(COMPUTE_CYCLES-1){1'b0}}, 1'b1};
                end
                COMPUTE: begin
                    if (comp_sr[COMPUTE_CYCLES-1]) begin
                        state    <= DRAIN;
                        drain_en <= 1'b1;
                        drain_sr <= {{(DRAIN_CYCLES-1){1'b0}}, 1'b1};
                    end else begin
                        shift_en <= 1'b1;
                        comp_sr  <= {comp_sr[COMPUTE_CYCLES-2:0], 1'b0};
                    end
                end
                DRAIN: begin
                    if (drain_sr[DRAIN_CYCLES-1]) begin
                        state <= IDLE;
                        done  <= 1'b1;
                    end else begin
                        drain_en <= 1'b1;
                        drain_sr <= {drain_sr[DRAIN_CYCLES-2:0], 1'b0};
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
