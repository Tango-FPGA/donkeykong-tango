// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_s7out.v -- the SOUND7 output network: the slow oscillator's follower charging C45, chopped by Tr8 at the 556 rate, and the C46 / R43 / R44 coupling (TRS2-03-SOU; constants: tools/dk_rs_snd_s7.py).
`default_nettype none
module dk_rs_snd_s7out (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire hi,
    input  wire q8,
    output wire signed [31:0] v45,
    output wire signed [31:0] v44,
    output wire signed [31:0] vh,
    output wire signed [31:0] vo
);
    // Local parameters
    localparam signed [31:0] VE_HI      = 32'sd288568115;
    localparam signed [31:0] VD         = 32'sd26843546;
    localparam signed [31:0] T_45P      = 32'sd157705830;
    localparam [17:0] K_45C_K = 18'd254170;
    localparam [5:0]  K_45C_SH = 6'd30;
    localparam [17:0] K_45P_K = 18'd254140;
    localparam [5:0]  K_45P_SH = 6'd29;
    localparam [17:0] K_45D_K = 18'd254170;
    localparam [5:0]  K_45D_SH = 6'd30;
    localparam [17:0] K_44_K   = 18'd154630;
    localparam [5:0]  K_44_SH  = 6'd21;
    localparam [17:0] K_46_K   = 18'd155300;
    localparam [5:0]  K_46_SH  = 6'd28;
    localparam [17:0] G_44_K   = 18'd227191;
    localparam [5:0]  G_44_SH  = 6'd19;
    // Registers
    reg signed [31:0] v45_r, v44_r, vh_r, vo_r;
    reg               busy, hi_q, q8_q;
    reg [2:0]         cyc;
    wire signed [35:0] y;
    reg signed [31:0] v45_t, v44_t, vh_t;
    reg               use_v45_r, use_v44_r;
    // Wires for spec logic
    wire ton = hi_q & (VE_HI > v45_r);
    wire use_v45 = (q8_q & (v45_r > VD)) | ton;
    wire signed [31:0] target_v45 = (q8_q & (v45_r > VD)) ? (ton ? T_45P : VD) : (ton ? VE_HI : 32'sd0);
    wire [17:0] k0 = (q8_q & (v45_r > VD)) ? (ton ? K_45P_K : K_45D_K) : (ton ? K_45C_K : 18'd0);
    wire [5:0]  sh0 = (q8_q & (v45_r > VD)) ? (ton ? K_45P_SH : K_45D_SH) : (ton ? K_45C_SH : 6'd0);
    wire use_v44 = ($signed(v45_r - VD) > v44_r);
    wire signed [31:0] m_candidate2 = q8_q ? VD : (v44_r + VD);
    wire signed [31:0] m_val = (v45_r < m_candidate2) ? v45_r : m_candidate2;
    // Sign-extended operand differences
    wire signed [35:0] x_t = {{4{target_v45[31]}}, target_v45} - {{4{v45_r[31]}}, v45_r};
    wire signed [31:0] dv = v45_r - VD;
    wire signed [35:0] x_44 = {{4{dv[31]}}, dv} - {{4{v44_r[31]}}, v44_r};
    wire signed [35:0] x_m = {{4{m_val[31]}}, m_val} - {{4{vh_r[31]}}, vh_r};
    // Multiplier operands
    wire signed [35:0] mx = (cyc == 3'd0) ? (use_v45 ? x_t : 36'sd0) :
                            (cyc == 3'd1) ? (use_v44 ? x_44 : 36'sd0) :
                            (cyc == 3'd2) ? x_m :
                            (cyc == 3'd3) ? x_m : 36'sd0;
    wire [17:0] mk = (cyc == 3'd0) ? (use_v45 ? k0 : 18'd0) :
                      (cyc == 3'd1) ? (use_v44 ? K_44_K : 18'd0) :
                      (cyc == 3'd2) ? K_46_K :
                      (cyc == 3'd3) ? G_44_K : 18'd0;
    wire [5:0]  ms = (cyc == 3'd0) ? (use_v45 ? sh0 : 6'd0) :
                      (cyc == 3'd1) ? (use_v44 ? K_44_SH : 6'd0) :
                      (cyc == 3'd2) ? K_46_SH :
                      (cyc == 3'd3) ? G_44_SH : 6'd0;
    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));
    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0; cyc <= 3'd0; hi_q <= 1'b0; q8_q <= 1'b0;
            v45_r <= 32'sd0; v44_r <= 32'sd0; vh_r <= 32'sd0; vo_r <= 32'sd0;
            v45_t <= 32'sd0; v44_t <= 32'sd0; vh_t <= 32'sd0;
            use_v45_r <= 1'b0; use_v44_r <= 1'b0;
        end else if (ce_au) begin
            busy <= 1'b1; cyc <= 3'd0; hi_q <= hi; q8_q <= q8;
        end else if (busy) begin
            case (cyc)
                3'd0: begin
                    use_v45_r <= use_v45;
                end
                3'd1: begin
                    use_v44_r <= use_v44;
                end
                3'd3: begin
                    v45_t <= v45_r + y[31:0];
                end
                3'd4: begin
                    v44_t <= v44_r + y[31:0];
                end
                3'd5: begin
                    vh_t <= vh_r + y[31:0];
                end
                3'd6: begin
                    busy <= 1'b0;
                    v45_r <= use_v45_r ? v45_t : v45_r;
                    vh_r <= vh_t;
                    vo_r <= y[31:0];
                    v44_r <= q8_q ? 32'd0 : (use_v44_r ? v44_t : v44_r);
                end
                default: ;
            endcase
            cyc <= cyc + 3'd1;
        end
    end
    wire unused = &{1'b0, y[35:32]};
    assign v45 = v45_r;
    assign v44 = v44_r;
    assign vh  = vh_r;
    assign vo  = vo_r;
endmodule
`default_nettype wire
