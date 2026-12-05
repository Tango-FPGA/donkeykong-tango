// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_lpulse.v -- the laser circuit's pulse network and output coupling (TRS2-03-SOU; constants: tools/dk_rs_snd_laser.py).
`default_nettype none
module dk_rs_snd_lpulse (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    input  wire q,
    output wire signed [31:0] vc,
    output wire signed [31:0] vh,
    output wire signed [31:0] vs
);
    // Fixed constants
    localparam signed [31:0] V5      = 32'sd335544320; // 5 V
    localparam signed [31:0] VCL     = 32'sd40265318;  // 0.6 V
    localparam signed [31:0] K_HP    = 32'sd212467;    // HP coefficient

    // Registers with power-up values
    reg signed [31:0] vc_r = 32'sd0, vh_r = 32'sd0, vs_r = 32'sd0;
    reg busy = 1'b0, lat_q = 1'b0, q_q = 1'b0;
    reg [3:0] cyc = 4'd0;
    reg signed [31:0] hp_tmp = 32'sd0, vc_tmp = 32'sd0;

    // Derived signals
    wire signed [31:0] us = lat_q ? V5 : 32'sd0;

    // Constants selected by captured lat and q
    // Correct mapping per spec
    wire signed [31:0] G_N  = lat_q ? (q_q ? 32'sd144233 : 32'sd166971) : (q_q ? 32'sd169947 : 32'sd178329);
    wire signed [31:0] K_N  = lat_q ? (q_q ? 32'sd144027 : 32'sd242521) : (q_q ? 32'sd169705 : 32'sd259019);
    wire signed [31:0] K_CL = lat_q ? 32'sd166998 : 32'sd202529;

    // Multiplier interface
    wire signed [35:0] mx;
    wire [17:0] mk;
    wire [5:0]  ms;
    wire signed [35:0] y;

    // M1 operand: us - vc_r
    wire signed [31:0] diff32 = us - vc_r;
    wire signed [35:0] diff36 = $signed({{4{diff32[31]}}, diff32});

    // M1 result p (available at cycle 3)
    wire signed [35:0] p = (cyc == 4'd3) ? y : 36'd0;
    wire signed [31:0] p32 = p[31:0];

    // clamp threshold
    wire signed [31:0] nvcl = -VCL;
    wire signed [35:0] nvcl36 = $signed({{4{nvcl[31]}}, nvcl});
    wire cl_flag = (p < nvcl36);

    // M2 target difference
    wire signed [31:0] target_diff32 = cl_flag ? (us + VCL - vc_r) : diff32;
    wire signed [35:0] target_diff36 = $signed({{4{target_diff32[31]}}, target_diff32});

    // Compute multiplier operands based on cycle
    assign mx = (cyc == 4'd0)  ? diff36 :
                (cyc == 4'd3)  ? target_diff36 :
                (cyc == 4'd4)  ? $signed({{4{hp_tmp[31]}}, hp_tmp}) : 36'd0;
    assign mk = (cyc == 4'd0)  ? G_N[17:0] :
                (cyc == 4'd3)  ? (cl_flag ? K_CL[17:0] : K_N[17:0]) :
                (cyc == 4'd4)  ? K_HP[17:0] : 18'd0;
    assign ms = (cyc == 4'd0)  ? (q_q ? 6'd20 : 6'd18) :
                (cyc == 4'd3)  ? (cl_flag ? 6'd33 : (q_q ? 6'd33 : 6'd35)) :
                (cyc == 4'd4)  ? 6'd31 : 6'd0;

    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));

    // Unused high bits to satisfy lint
    wire unused = &{1'b0, y[35:32], G_N[31:18], K_N[31:18], K_CL[31:18]};

    always @(posedge clk) begin
        if (reset) begin
            busy   <= 1'b0;
            cyc    <= 4'd0;
            lat_q  <= 1'b0;
            q_q    <= 1'b0;
            vc_r   <= 32'sd0;
            vh_r   <= 32'sd0;
            vs_r   <= 32'sd0;
            hp_tmp <= 32'sd0;
            vc_tmp <= 32'sd0;
        end else if (ce_au) begin
            busy  <= 1'b1;
            cyc   <= 4'd0;
            lat_q <= lat;
            q_q   <= q;
        end else if (busy) begin
            if (cyc == 4'd3) begin
                hp_tmp <= (q_q ? 32'sd0 : (cl_flag ? -VCL : p32)) - vh_r;
            end
            if (cyc == 4'd6) begin
                vc_tmp <= vc_r + $signed(y[31:0]);
            end
            if (cyc == 4'd7) begin
                busy <= 1'b0;
                vc_r <= vc_tmp;
                vh_r <= vh_r + $signed(y[31:0]);
                vs_r <= hp_tmp >>> 1;
            end
            cyc <= cyc + 4'd1;
        end
    end

    assign vc = vc_r;
    assign vh = vh_r;
    assign vs = vs_r;

endmodule
`default_nettype wire
