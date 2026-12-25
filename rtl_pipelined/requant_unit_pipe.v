`timescale 1ns / 1ps

// 3-stage pipelined signed requantizer (every stage <= 4 gate levels):
//   Stage R1: Coarse shift (shift_amt[4:3] -> 0, 8, 16, 24)
//   Stage R2: Fine shift   (shift_amt[2:0] -> 0..7)
//   Stage R3: Signed saturation to [-128, 127] + registered output c_out
module requant_unit_pipe (
    input  wire               clk,
    input  wire               rst,
    input  wire signed [31:0] acc,
    input  wire [4:0]         shift_amt,
    output reg  signed [7:0]  c_out
);
    // Stage R1: coarse shift (0/8/16/24) with replicated select registers (low fanout)
    reg signed [31:0] r1_val;
    (* keep = "true" *) reg [2:0] r1_fine_a, r1_fine_b;
    always @(posedge clk) begin
        if (rst) begin
            r1_val    <= 32'sd0;
            r1_fine_a <= 3'd0;
            r1_fine_b <= 3'd0;
        end else begin
            case (shift_amt[4:3])
                2'd0: r1_val <= acc;
                2'd1: r1_val <= {{8{acc[31]}},  acc[31:8]};
                2'd2: r1_val <= {{16{acc[31]}}, acc[31:16]};
                2'd3: r1_val <= {{24{acc[31]}}, acc[31:24]};
            endcase
            r1_fine_a <= shift_amt[2:0];
            r1_fine_b <= shift_amt[2:0];
        end
    end

    // Stage R2a: shift by 0 or 4 (2:1 mux, <= 2 levels)
    reg signed [31:0] r2a_val;
    reg [1:0]         r2a_s;
    always @(posedge clk) begin
        if (rst) begin
            r2a_val <= 32'sd0;
            r2a_s   <= 2'd0;
        end else begin
            r2a_val[15:0]  <= r1_fine_a[2] ? r1_val[19:4] : r1_val[15:0];
            r2a_val[31:16] <= r1_fine_b[2] ? {{4{r1_val[31]}}, r1_val[31:20]} : r1_val[31:16];
            r2a_s          <= r1_fine_a[1:0];
        end
    end

    // Stage R2b: fine shift by 0..3 (4:1 mux, <= 3 levels)
    reg signed [31:0] r2_val;
    always @(posedge clk) begin
        if (rst) begin
            r2_val <= 32'sd0;
        end else begin
            case (r2a_s)
                2'd0: r2_val <= r2a_val;
                2'd1: r2_val <= {{1{r2a_val[31]}}, r2a_val[31:1]};
                2'd2: r2_val <= {{2{r2a_val[31]}}, r2a_val[31:2]};
                2'd3: r2_val <= {{3{r2a_val[31]}}, r2a_val[31:3]};
            endcase
        end
    end

    // Stage R3a: split 25-bit upper check into four 6-7 bit NOR/AND groups (<= 2 levels)
    reg [7:0] r3_data;
    reg       r3_sign;
    reg [3:0] r3_z, r3_o;
    always @(posedge clk) begin
        if (rst) begin
            r3_data <= 8'd0;
            r3_sign <= 1'b0;
            r3_z    <= 4'd0;
            r3_o    <= 4'd0;
        end else begin
            r3_data <= r2_val[7:0];
            r3_sign <= r2_val[31];
            r3_z[0] <= ~|r2_val[12:7];
            r3_z[1] <= ~|r2_val[18:13];
            r3_z[2] <= ~|r2_val[24:19];
            r3_z[3] <= ~|r2_val[31:25];
            r3_o[0] <=  &r2_val[12:7];
            r3_o[1] <=  &r2_val[18:13];
            r3_o[2] <=  &r2_val[24:19];
            r3_o[3] <=  &r2_val[31:25];
        end
    end

    // Stage R3b: combine 4-bit flags + signed clamp + registered c_out (<= 3 levels)
    wire ovf_pos = !r3_sign && !(&r3_z);
    wire ovf_neg =  r3_sign && !(&r3_o);

    always @(posedge clk) begin
        if (rst) begin
            c_out <= 8'sd0;
        end else if (ovf_pos) begin
            c_out <= 8'sd127;
        end else if (ovf_neg) begin
            c_out <= -8'sd128;
        end else begin
            c_out <= r3_data;
        end
    end
endmodule
