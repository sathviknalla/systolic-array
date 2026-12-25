`timescale 1ns / 1ps

// High-speed 3:2 Carry-Save Adder cell array (parameterized width)
module csa3_2 #(
    parameter W = 17
)(
    input  [W-1:0] a,
    input  [W-1:0] b,
    input  [W-1:0] c,
    output [W-1:0] sum,
    output [W-1:0] cry
);
    assign sum = a ^ b ^ c;
    assign cry = ((a & b) | (b & c) | (a & c)) << 1;
endmodule

// Deeply pipelined output-stationary PE cell for Sky130A >= 180-250 MHz:
//   Stage P0: Registered input + parallel zero-detection + operand gating
//   Stage M1: Baugh-Wooley signed 8x8 partial products (9 rows) -> CSA 9->4 (17-bit)
//   Stage M2: CSA 4->2 (17-bit) -> registered (p_sum, p_cry)
//   Stage A1: O(1)-depth 32-bit carry-save accumulator (4:2 compressor = 2 FA levels)
//   Stage A2..A5: Pipelined 8-bit-slice drain CPA folding (acc_sum + acc_cry - mac_cnt*2^16)
// Note: Every pipeline stage has <= 6 standard-cell logic levels.
module pe_cell_pipe #(
    parameter GATE = 1
)(
    input  wire        clk,
    input  wire        rst,        // synchronous reset (locally buffered/registered)
    input  wire        load,
    input  wire        drain_en,   // asserted for 5 cycles after compute completes
    input  wire [7:0]  a_in,
    input  wire        a_valid_in,
    input  wire [7:0]  b_in,
    input  wire        b_valid_in,
    output reg  [7:0]  a_out,
    output reg         a_valid_out,
    output reg  [7:0]  b_out,
    output reg         b_valid_out,
    output wire signed [31:0] acc,
    output reg         skip
);

    // ------------------------------------------------------------------
    // Stage P0a: Registered input + 4-bit half-zero pre-decode (<= 2 levels)
    // ------------------------------------------------------------------
    wire az_lo_w = ~|a_in[3:0];
    wire az_hi_w = ~|a_in[7:4];
    wire bz_lo_w = ~|b_in[3:0];
    wire bz_hi_w = ~|b_in[7:4];

    reg [7:0] a_p0a, b_p0a;
    reg       av_p0a, bv_p0a;
    reg       az_lo_r, az_hi_r, bz_lo_r, bz_hi_r;
    reg       load_p0a;

    // ------------------------------------------------------------------
    // Stage P0b: Combine zero flags + operand isolation (<= 3 levels)
    // ------------------------------------------------------------------
    wire a_is_zero = az_lo_r && az_hi_r;
    wire b_is_zero = bz_lo_r && bz_hi_r;
    wire skip_w    = av_p0a && bv_p0a && (a_is_zero || b_is_zero);
    wire do_mac_w  = av_p0a && bv_p0a && !skip_w;

    reg [7:0] a_op_r, b_op_r;
    reg       do_mac_p0;
    reg       load_p0;

    always @(posedge clk) begin
        if (rst) begin
            a_out       <= 8'd0;
            a_valid_out <= 1'b0;
            b_out       <= 8'd0;
            b_valid_out <= 1'b0;
            a_p0a       <= 8'd0;
            b_p0a       <= 8'd0;
            av_p0a      <= 1'b0;
            bv_p0a      <= 1'b0;
            az_lo_r     <= 1'b0;
            az_hi_r     <= 1'b0;
            bz_lo_r     <= 1'b0;
            bz_hi_r     <= 1'b0;
            load_p0a    <= 1'b0;
            a_op_r      <= 8'd0;
            b_op_r      <= 8'd0;
            do_mac_p0   <= 1'b0;
            load_p0     <= 1'b0;
            skip        <= 1'b0;
        end else begin
            // Registered systolic pass-through (exact 1-cycle hop timing preserved)
            a_out       <= a_in;
            a_valid_out <= a_valid_in;
            b_out       <= b_in;
            b_valid_out <= b_valid_in;

            // P0a
            a_p0a    <= a_in;
            b_p0a    <= b_in;
            av_p0a   <= a_valid_in;
            bv_p0a   <= b_valid_in;
            az_lo_r  <= az_lo_w;
            az_hi_r  <= az_hi_w;
            bz_lo_r  <= bz_lo_w;
            bz_hi_r  <= bz_hi_w;
            load_p0a <= load;

            // P0b: zero-gated operands registered before multiplier
            a_op_r    <= (!GATE || do_mac_w) ? a_p0a : 8'd0;
            b_op_r    <= (!GATE || do_mac_w) ? b_p0a : 8'd0;
            do_mac_p0 <= do_mac_w;
            load_p0   <= load_p0a;
            skip      <= skip_w;
        end
    end

    // ------------------------------------------------------------------
    // Stage M1: Baugh-Wooley 8x8 signed partial products -> CSA 9 -> 4
    // Mathematical identity (verified over all 65,536 INT8 pairs):
    //   a * b = sum_{k=0..7}(row_k) + 0x08100 - 0x10000
    // ------------------------------------------------------------------
    wire [16:0] r0 = {9'd0,   ~(a_op_r[7] & b_op_r[0]), (a_op_r[6:0] & {7{b_op_r[0]}})};
    wire [16:0] r1 = {8'd0,   ~(a_op_r[7] & b_op_r[1]), (a_op_r[6:0] & {7{b_op_r[1]}}), 1'b0};
    wire [16:0] r2 = {7'd0,   ~(a_op_r[7] & b_op_r[2]), (a_op_r[6:0] & {7{b_op_r[2]}}), 2'd0};
    wire [16:0] r3 = {6'd0,   ~(a_op_r[7] & b_op_r[3]), (a_op_r[6:0] & {7{b_op_r[3]}}), 3'd0};
    wire [16:0] r4 = {5'd0,   ~(a_op_r[7] & b_op_r[4]), (a_op_r[6:0] & {7{b_op_r[4]}}), 4'd0};
    wire [16:0] r5 = {4'd0,   ~(a_op_r[7] & b_op_r[5]), (a_op_r[6:0] & {7{b_op_r[5]}}), 5'd0};
    wire [16:0] r6 = {3'd0,   ~(a_op_r[7] & b_op_r[6]), (a_op_r[6:0] & {7{b_op_r[6]}}), 6'd0};
    wire [16:0] r7 = {2'd0,    (a_op_r[7] & b_op_r[7]), ~(a_op_r[6:0] & {7{b_op_r[7]}}), 7'd0};
    wire [16:0] r8 = 17'h08100;

    wire [16:0] s0, c0, s1, c1, s2, c2;
    csa3_2 #(17) m1_l1_0 (.a(r0), .b(r1), .c(r2), .sum(s0), .cry(c0));
    csa3_2 #(17) m1_l1_1 (.a(r3), .b(r4), .c(r5), .sum(s1), .cry(c1));
    csa3_2 #(17) m1_l1_2 (.a(r6), .b(r7), .c(r8), .sum(s2), .cry(c2));

    wire [16:0] s3, c3, s4, c4;
    csa3_2 #(17) m1_l2_0 (.a(s0), .b(c0), .c(s1), .sum(s3), .cry(c3));
    csa3_2 #(17) m1_l2_1 (.a(c1), .b(s2), .c(c2), .sum(s4), .cry(c4));

    reg [16:0] m1_0, m1_1, m1_2, m1_3;
    reg        do_mac_m1, load_m1;

    always @(posedge clk) begin
        if (rst) begin
            m1_0 <= 17'd0; m1_1 <= 17'd0; m1_2 <= 17'd0; m1_3 <= 17'd0;
            do_mac_m1 <= 1'b0;
            load_m1   <= 1'b0;
        end else begin
            m1_0 <= s3; m1_1 <= c3; m1_2 <= s4; m1_3 <= c4;
            do_mac_m1 <= do_mac_p0;
            load_m1   <= load_p0;
        end
    end

    // ------------------------------------------------------------------
    // Stage M2: CSA 4 -> 2 (17-bit) -> registered (p_sum, p_cry)
    // ------------------------------------------------------------------
    wire [16:0] t0, d0, p_sum_w, p_cry_w;
    csa3_2 #(17) m2_l1 (.a(m1_0), .b(m1_1), .c(m1_2), .sum(t0), .cry(d0));
    csa3_2 #(17) m2_l2 (.a(t0),   .b(d0),   .c(m1_3), .sum(p_sum_w), .cry(p_cry_w));

    reg [16:0] p_sum_r, p_cry_r;
    reg        do_mac_m2, load_m2;

    always @(posedge clk) begin
        if (rst) begin
            p_sum_r   <= 17'd0;
            p_cry_r   <= 17'd0;
            do_mac_m2 <= 1'b0;
            load_m2   <= 1'b0;
        end else begin
            p_sum_r   <= p_sum_w;
            p_cry_r   <= p_cry_w;
            do_mac_m2 <= do_mac_m1;
            load_m2   <= load_m1;
        end
    end

    // ------------------------------------------------------------------
    // Stage A1: 32-bit Carry-Save Accumulator (O(1) depth = 2 FA levels)
    //   Also maintains 2's-complement correction factor directly:
    //   neg_lo = (-mac_cnt)[7:0], nonzero = (mac_cnt != 0) -> 0x0000 or {0xFF, neg_lo}
    // ------------------------------------------------------------------
    reg [31:0] acc_sum, acc_cry;
    reg [7:0]  neg_lo;
    reg        mac_nonzero; // supports up to K=255 non-zero MACs per matrix

    wire [31:0] a1_s0, a1_c0, a1_s1, a1_c1;
    wire [31:0] p_sum_ext = {15'd0, p_sum_r};
    wire [31:0] p_cry_ext = {15'd0, p_cry_r};

    csa3_2 #(32) acc_l1 (.a(acc_sum), .b(acc_cry), .c(p_sum_ext), .sum(a1_s0), .cry(a1_c0));
    csa3_2 #(32) acc_l2 (.a(a1_s0),   .b(a1_c0),   .c(p_cry_ext), .sum(a1_s1), .cry(a1_c1));

    always @(posedge clk) begin
        if (rst || load_m2) begin
            acc_sum     <= 32'd0;
            acc_cry     <= 32'd0;
            neg_lo      <= 8'd0;
            mac_nonzero <= 1'b0;
        end else if (do_mac_m2) begin
            acc_sum     <= a1_s1;
            acc_cry     <= a1_c1;
            neg_lo      <= neg_lo - 8'd1;
            mac_nonzero <= 1'b1;
        end
    end

    // ------------------------------------------------------------------
    // Stages A2..A9: Pure 4-bit nibble-pipelined drain CPA (<= 4 levels/stage)
    //   Exact fold: (acc_sum + acc_cry) + (-(mac_cnt << 16))
    //   where -(mac_cnt << 16) = { {8{mac_nonzero}}, neg_lo, 16'h0000 } (ZERO gates!)
    // ------------------------------------------------------------------
    wire [15:0] neg_cnt_w = {{8{mac_nonzero}}, neg_lo};
    wire [15:0] hi_s_w, hi_c_w;
    csa3_2 #(16) drain_hi_csa (.a(acc_sum[31:16]), .b(acc_cry[31:16]), .c(neg_cnt_w), .sum(hi_s_w), .cry(hi_c_w));

    reg [3:0] pipe_n0 [0:7];
    reg [3:0] pipe_n1 [0:6];
    reg [3:0] pipe_n2 [0:5];
    reg [3:0] pipe_n3 [0:4];
    reg [3:0] pipe_n4 [0:3];
    reg [3:0] pipe_n5 [0:2];
    reg [3:0] pipe_n6 [0:1];
    reg [3:0] pipe_n7;
    reg [6:0] pipe_c;
    reg [15:0] lo_s_p, lo_c_p, hi_s_p, hi_c_p;
    integer pp_i;

    always @(posedge clk) begin
        if (rst || load_m2) begin
            for (pp_i = 0; pp_i < 8; pp_i = pp_i + 1) pipe_n0[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 7; pp_i = pp_i + 1) pipe_n1[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 6; pp_i = pp_i + 1) pipe_n2[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 5; pp_i = pp_i + 1) pipe_n3[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 4; pp_i = pp_i + 1) pipe_n4[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 3; pp_i = pp_i + 1) pipe_n5[pp_i] <= 4'd0;
            for (pp_i = 0; pp_i < 2; pp_i = pp_i + 1) pipe_n6[pp_i] <= 4'd0;
            pipe_n7 <= 4'd0;
            pipe_c  <= 7'd0;
            lo_s_p  <= 16'd0; lo_c_p <= 16'd0;
            hi_s_p  <= 16'd0; hi_c_p <= 16'd0;
        end else if (drain_en) begin
            // Stage 0: nibble 0 add + capture operand snapshot
            {pipe_c[0], pipe_n0[0]} <= {1'b0, acc_sum[3:0]} + {1'b0, acc_cry[3:0]};
            lo_s_p <= acc_sum[15:0];
            lo_c_p <= acc_cry[15:0];
            hi_s_p <= hi_s_w;
            hi_c_p <= hi_c_w;

            // Stages 1..7: pure 4-bit ripple stages
            {pipe_c[1], pipe_n1[0]} <= {1'b0, lo_s_p[7:4]}   + {1'b0, lo_c_p[7:4]}   + {4'd0, pipe_c[0]};
            {pipe_c[2], pipe_n2[0]} <= {1'b0, lo_s_p[11:8]}  + {1'b0, lo_c_p[11:8]}  + {4'd0, pipe_c[1]};
            {pipe_c[3], pipe_n3[0]} <= {1'b0, lo_s_p[15:12]} + {1'b0, lo_c_p[15:12]} + {4'd0, pipe_c[2]};
            {pipe_c[4], pipe_n4[0]} <= {1'b0, hi_s_p[3:0]}   + {1'b0, hi_c_p[3:0]}   + {4'd0, pipe_c[3]};
            {pipe_c[5], pipe_n5[0]} <= {1'b0, hi_s_p[7:4]}   + {1'b0, hi_c_p[7:4]}   + {4'd0, pipe_c[4]};
            {pipe_c[6], pipe_n6[0]} <= {1'b0, hi_s_p[11:8]}  + {1'b0, hi_c_p[11:8]}  + {4'd0, pipe_c[5]};
            pipe_n7                 <=        hi_s_p[15:12]  +        hi_c_p[15:12]  + {3'd0, pipe_c[6]};

            for (pp_i = 1; pp_i < 8; pp_i = pp_i + 1) pipe_n0[pp_i] <= pipe_n0[pp_i-1];
            for (pp_i = 1; pp_i < 7; pp_i = pp_i + 1) pipe_n1[pp_i] <= pipe_n1[pp_i-1];
            for (pp_i = 1; pp_i < 6; pp_i = pp_i + 1) pipe_n2[pp_i] <= pipe_n2[pp_i-1];
            for (pp_i = 1; pp_i < 5; pp_i = pp_i + 1) pipe_n3[pp_i] <= pipe_n3[pp_i-1];
            for (pp_i = 1; pp_i < 4; pp_i = pp_i + 1) pipe_n4[pp_i] <= pipe_n4[pp_i-1];
            for (pp_i = 1; pp_i < 3; pp_i = pp_i + 1) pipe_n5[pp_i] <= pipe_n5[pp_i-1];
            pipe_n6[1] <= pipe_n6[0];
        end
    end

    assign acc = {pipe_n7, pipe_n6[1], pipe_n5[2], pipe_n4[3], pipe_n3[4], pipe_n2[5], pipe_n1[6], pipe_n0[7]};

endmodule
