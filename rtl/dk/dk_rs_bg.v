// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_bg.v -- the Radar Scope blue background: the TRS02-CPU sheet's analog chain (the RC stages, the two CD4049UB amplifiers through dk_rs_amp_rom, the Q3 follower) as per-line fixed-point recurrences, giving the blue level (reference model: tools/dk_rs_bg.py).
`default_nettype none
module dk_rs_bg #( 
    parameter [3:0] V128_DLY = 4'd0
) (
    input  wire        clk,
    input  wire        reset,
    input  wire        line_stb,
    input  wire        v128,
    input  wire        noise_g,
    output wire [10:0] a1,
    input  wire [15:0] q1,
    output wire [10:0] a2,
    input  wire [15:0] q2,
    output reg  [7:0]  blue_level,
    output reg  [27:0] vg2,
    output reg         upd,
    output reg  [27:0] cv1,
    output reg  [27:0] cv2,
    output reg  [27:0] vg1,
    output reg  [27:0] vg3,
    output reg  [27:0] vc17
); 
    // Constants
    localparam [17:0] K1   = 18'd21651;
    localparam [17:0] K2   = 18'd3177;
    localparam [17:0] K17  = 18'd4236;
    localparam [17:0] F1   = 18'd7710;
    localparam signed [27:0] VHI  = 28'sd5033165;
    localparam signed [27:0] VB   = 28'sd3198157;
    localparam signed [27:0] XOFS = 28'sd1048576;

    // Internal registers
    reg [7:0]  sr;
    reg        busy;
    reg [3:0]  cyc;
    reg        v128_q, noise_q;
    reg [10:0] a1_r, a2_r;
    reg signed [27:0] cv1p, cv2p, x_reg, vg2p, vg1p;
    reg signed [27:0] vg3p;

    // Multiplier interface
    wire signed [35:0] mx;
    wire [17:0] mk;
    wire [5:0] ms;
    wire signed [35:0] y;
    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));

    // Derived signals
    wire [8:0] hist = {sr, v128_q};
    wire v_bit_local = hist[V128_DLY];
    wire v_sig_local = noise_q ^ v_bit_local;
    wire signed [27:0] t_local = v_sig_local ? 28'sd0 : VHI;

    // 28-bit unsigned inputs to 36-bit signed
    wire [27:0] vg2n = {5'd0, q1, 7'd0};
    wire [27:0] vg3n = {5'd0, q2, 7'd0};

    // Sum wires for product inputs
    wire signed [35:0] cv1_s = {{8{cv1[27]}}, cv1} + y;
    wire signed [35:0] cv2_s = {{8{cv2[27]}}, cv2} + y;
    wire signed [35:0] vg1_s = {{8{x_reg[27]}}, x_reg} + y;
    wire signed [35:0] vc17_s = {{8{vc17[27]}}, vc17} + y;

    // Wires to replace idx_func logic
    wire signed [28:0] xi = {cv1p[27], cv1p} - {cv2_s[27], cv2_s[27:0]} + {1'b0, XOFS};
    wire signed [28:0] xs = xi >>> 12;
    wire [10:0] a1_n = xi[28] ? 11'd0 : (xs > 29'd2047 ? 11'd2047 : xs[10:0]);
    wire [10:0] a2_n = vg2n[22:12];

    // Multiplier operand selection
    assign mx = (cyc==4'd0) ?
               ($signed({{8{t_local[27]}}, t_local}) - $signed({{8{cv1[27]}}, cv1})) :
              (cyc==4'd3) ?
               ($signed(cv1_s) - $signed({{8{cv2[27]}}, cv2}) - $signed({{8{vg1[27]}}, vg1})) :
              (cyc==4'd8 || cyc==4'd11) ?
               ($signed({{8{vg2n[27]}}, vg2n}) - $signed({{8{x_reg[27]}}, x_reg})) :
              (cyc==4'd10) ?
               ($signed({{8{vg3n[27]}}, vg3n}) - $signed({{8{vc17[27]}}, vc17})) :
               36'sd0;
    assign mk = (cyc==4'd0) ? K1 :
                (cyc==4'd3) ? K2 :
                (cyc==4'd8 || cyc==4'd11) ? F1 :
                (cyc==4'd10) ? K17 : 18'd0;
    assign ms = (cyc==4'd0) ? 6'd24 :
                (cyc==4'd3) ? 6'd24 :
                (cyc==4'd8 || cyc==4'd11) ? 6'd16 :
                (cyc==4'd10) ? 6'd24 : 6'd0;

    // LV calculation from vo (vo_wire)
    wire signed [27:0] vo_wire = vg3p - vc17_s[27:0] + VB;
    wire signed [32:0] vo_ext = {{5{vo_wire[27]}}, vo_wire};
    wire signed [32:0] temp_vo = (vo_ext << 5) + (vo_ext << 4) + (vo_ext << 1) + vo_ext;
    wire signed [32:0] lv_raw = temp_vo >>> 20;
    wire [7:0] blue_level_tmp = (lv_raw < 0) ? 8'd0 : ((lv_raw > 33'sd255) ? 8'd255 : lv_raw[7:0]);

    // Unused high bits from sums
    wire unused = &{1'b0, cv1_s[35:28], cv2_s[35:28], vg1_s[35:28], vc17_s[35:28]};

    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0;
            cyc <= 4'd0;
            v128_q <= 1'b0;
            noise_q <= 1'b0;
            sr <= 8'd0;
            upd <= 1'b0;
            a1_r <= 11'd0;
            a2_r <= 11'd0;
            cv1p <= 28'd0;
            cv2p <= 28'd0;
            x_reg <= 28'd0;
            vg2p <= 28'd0;
            vg1p <= 28'd0;
            vg3p <= 28'd0;
            cv1 <= 28'd0;
            cv2 <= 28'd0;
            vg1 <= 28'd0;
            vg2 <= 28'd0;
            vg3 <= 28'd0;
            vc17 <= 28'd0;
            blue_level <= 8'd0;
        end else begin
            upd <= 1'b0;
            if (line_stb) begin
                busy <= 1'b1;
                cyc <= 4'd0;
                v128_q <= v128;
                noise_q <= noise_g;
            end else if (busy) begin
                case (cyc)
                    4'd3: begin
                        cv1p <= cv1_s[27:0];
                    end
                    4'd6: begin
                        cv2p <= cv2_s[27:0];
                        x_reg <= cv1p - cv2_s[27:0];
                        a1_r <= a1_n;
                    end
                    4'd8: begin
                        vg2p <= vg2n;
                        a2_r <= a2_n;
                    end
                    4'd10: begin
                        vg3p <= vg3n;
                    end
                    4'd11: begin
                        vg1p <= vg1_s[27:0];
                    end
                    4'd13: begin
                        busy <= 1'b0;
                        upd <= 1'b1;
                        cv1 <= cv1p;
                        cv2 <= cv2p;
                        vg1 <= vg1p;
                        vg2 <= vg2p;
                        vg3 <= vg3p;
                        vc17 <= vc17_s[27:0];
                        blue_level <= blue_level_tmp;
                        sr <= {sr[6:0], v128_q};
                    end
                    default: ;
                endcase
                cyc <= cyc + 4'd1;
            end
        end
    end

    assign a1 = a1_r;
    assign a2 = a2_r;

endmodule
`default_nettype wire
