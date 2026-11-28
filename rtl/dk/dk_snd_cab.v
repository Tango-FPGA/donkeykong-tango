// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_cab.v -- the cabinet tone stage before the limiter: a 140 Hz third-order high-pass and a first-order high cut, +4.0 dB (constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_cab (
    input  wire clk,
    input  wire reset,
    input  wire signed [15:0] x,
    input  wire x_stb,
    output wire signed [15:0] y,
    output wire y_stb
);
    // Local parameters (constants)
    localparam signed [31:0] B10  = 32'sd265975923;
    localparam signed [31:0] B11  = -32'sd531951847;
    localparam signed [31:0] B12  = 32'sd265975923;
    localparam signed [31:0] A11  = -32'sd531907182;
    localparam signed [31:0] A12  = 32'sd263561056;
    localparam signed [31:0] B20  = 32'sd165373778;
    localparam signed [31:0] B21  = -32'sd306616327;
    localparam signed [31:0] B22  = 32'sd141242549;
    localparam signed [31:0] A21  = -32'sd516632020;
    localparam signed [31:0] A22  = 32'sd248475577;
    localparam signed [29:0] VMAX = 30'sd536870911;

    // State machine states
    localparam IDLE   = 2'd0;
    localparam SEQ1   = 2'd1;
    localparam SEQ2   = 2'd2;
    localparam OUTPUT = 2'd3;

    // Registers
    reg [1:0]           state, next_state;
    reg signed [29:0]   v0, v0_next;
    reg signed [29:0]   x11, x11_next, x12, x12_next;
    reg signed [29:0]   y11, y11_next, y12, y12_next;
    reg signed [29:0]   x21, x21_next, x22, x22_next;
    reg signed [29:0]   y21, y21_next, y22, y22_next;
    reg signed [15:0]   y_reg, y_reg_next;
    reg                 y_stb_reg, y_stb_next;
    reg signed [29:0]   v1_r, v1_r_next; // register to hold v1 from SEQ1 for SEQ2

    // Continuous output assignments
    assign y     = y_reg;
    assign y_stb = y_stb_reg;

    // Section 1 products and accumulation
    wire signed [63:0] prodB10 = $signed(v0)  * $signed(B10);
    wire signed [63:0] prodB11 = $signed(x11) * $signed(B11);
    wire signed [63:0] prodB12 = $signed(x12) * $signed(B12);
    wire signed [63:0] prodA11 = $signed(y11) * $signed(A11);
    wire signed [63:0] prodA12 = $signed(y12) * $signed(A12);
    wire signed [63:0] acc1 = prodB10 + prodB11 + prodB12 - prodA11 - prodA12;

    wire signed [63:0] acc1_plus = acc1 + (1 << 27);
    wire signed [63:0] v1_raw = acc1_plus >>> 28;
    wire signed [29:0] v1_clamp_tmp = (v1_raw > $signed({34'b0, VMAX})) ? VMAX : v1_raw[29:0];
    wire signed [29:0] v1_clamp = (v1_clamp_tmp < -30'sd536870912) ? -30'sd536870912 : v1_clamp_tmp;

    // Section 2 products and accumulation
    wire signed [63:0] prodB20 = $signed(v1_r) * $signed(B20);
    wire signed [63:0] prodB21 = $signed(x21) * $signed(B21);
    wire signed [63:0] prodB22 = $signed(x22) * $signed(B22);
    wire signed [63:0] prodA21 = $signed(y21) * $signed(A21);
    wire signed [63:0] prodA22 = $signed(y22) * $signed(A22);
    wire signed [63:0] acc2 = prodB20 + prodB21 + prodB22 - prodA21 - prodA22;

    wire signed [63:0] acc2_plus = acc2 + (1 << 27);
    wire signed [63:0] v2_raw = acc2_plus >>> 28;
    wire signed [29:0] v2_clamp_tmp = (v2_raw > $signed({34'b0, VMAX})) ? VMAX : v2_raw[29:0];
    wire signed [29:0] v2_clamp = (v2_clamp_tmp < -30'sd536870912) ? -30'sd536870912 : v2_clamp_tmp;

    // Output stage calculation
    wire signed [29:0] y_prime_raw = (y21 + 30'sd2048) >>> 12;
    wire signed [15:0] y_prime_clamp = ($signed(y_prime_raw) > 30'sd32767) ? 16'sd32767 : (($signed(y_prime_raw) < -30'sd32768) ? -16'sd32768 : y_prime_raw[15:0]);

    // Next-state logic
    always @(*) begin
        // Default assignments
        next_state   = state;
        v0_next      = v0;
        x11_next     = x11;
        x12_next     = x12;
        y11_next     = y11;
        y12_next     = y12;
        x21_next     = x21;
        x22_next     = x22;
        y21_next     = y21;
        y22_next     = y22;
        y_reg_next   = y_reg;
        y_stb_next   = 1'b0;
        v1_r_next    = v1_r; // default

        case (state)
            IDLE: begin
                if (x_stb) begin
                    v0_next    = {{2{x[15]}}, x, 12'b0};
                    next_state = SEQ1;
                end
            end
            SEQ1: begin
                x12_next   = x11;
                x11_next   = v0;
                y12_next   = y11;
                y11_next   = v1_clamp;
                v1_r_next  = v1_clamp; // store for next stage
                next_state = SEQ2;
            end
            SEQ2: begin
                x22_next   = x21;
                x21_next   = v1_r; // use stored v1
                y22_next   = y21;
                y21_next   = v2_clamp;
                next_state = OUTPUT;
            end
            OUTPUT: begin
                y_reg_next   = y_prime_clamp;
                y_stb_next   = 1'b1;
                next_state   = IDLE;
            end
            default: begin
                next_state = state;
            end
        endcase
    end

    // Sequential logic
    always @(posedge clk) begin
        if (reset) begin
            state       <= IDLE;
            v0          <= 0;
            x11         <= 0;
            x12         <= 0;
            y11         <= 0;
            y12         <= 0;
            x21         <= 0;
            x22         <= 0;
            y21         <= 0;
            y22         <= 0;
            y_reg       <= 0;
            y_stb_reg   <= 0;
            v1_r        <= 0;
        end else begin
            state       <= next_state;
            v0          <= v0_next;
            x11         <= x11_next;
            x12         <= x12_next;
            y11         <= y11_next;
            y12         <= y12_next;
            x21         <= x21_next;
            x22         <= x22_next;
            y21         <= y21_next;
            y22         <= y22_next;
            y_reg       <= y_reg_next;
            y_stb_reg   <= y_stb_next;
            v1_r        <= v1_r_next;
        end
    end
endmodule
`default_nettype wire
