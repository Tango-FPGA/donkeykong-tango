// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_expl.v -- one Radar Scope explosion circuit (two instances: enemy, my ship): a latch-triggered one-shot and envelope, diode-ORed with the noise into an emitter follower and its RC output (TRS2-03-SOU; constants: tools/dk_rs_snd_expl.py).
`default_nettype none
module dk_rs_snd_expl #(  
    parameter [17:0] K_T1 = 18'd139792,
    parameter [5:0]  SH_T1 = 6'd29,
    parameter [17:0] K_T0 = 18'd139774,
    parameter [5:0]  SH_T0 = 6'd28,
    parameter [17:0] K_CL1 = 18'd139774,
    parameter [5:0]  SH_CL1 = 6'd28,
    parameter [17:0] K_EC = 18'd147898,
    parameter [5:0]  SH_EC = 6'd36,
    parameter [17:0] K_ED = 18'd203358,
    parameter [5:0]  SH_ED = 6'd33,
    parameter [17:0] K_ON = 18'd256645,
    parameter [5:0]  SH_ON = 6'd25,
    parameter [17:0] G_ON = 18'd237098,
    parameter [5:0]  SH_GON = 6'd18,
    parameter [17:0] K_OFF = 18'd226533,
    parameter [5:0]  SH_OFF = 6'd27,
    parameter [17:0] G_E = 18'd226069,
    parameter [5:0]  SH_GE = 6'd18,
    parameter [17:0] G_OUT = 18'd188301,
    parameter [5:0]  SH_GOUT = 6'd18
) (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    input  wire noise,
    output wire signed [31:0] vout,
    output wire signed [31:0] vt,
    output wire signed [31:0] ve,
    output wire on,
    output wire signed [31:0] vf
);
    // Constants used in the spec
    localparam signed [31:0] V5      = 32'sd335544320; // 5 V
    localparam signed [31:0] VCL     = 32'sd40265318;  // 0.6 V
    localparam signed [31:0] VD      = 32'sd26843546;  // 0.4 V
    localparam signed [31:0] VBE     = 32'sd40265318;  // 0.6 V
    localparam signed [31:0] VBE_EF  = 32'sd46976205;  // 0.7 V
    localparam signed [31:0] VNOISE  = 32'sd335544320; // 5 V

    // State registers with power-up values
    reg signed [31:0] vt_r = 32'sd0, ve_r = 32'sd0, vf_r = 32'sd0, vout_r = 32'sd0;
    reg               on_r = 1'b0;
    reg               busy = 1'b0, lat_q = 1'b0, noise_q = 1'b0; // lat, noise captured on edge 0
    reg        [3:0]  cyc  = 4'd0;                    // cycle number of the update (edge 0 = the ce_au edge)
    // Register for RC step result of M3
    reg signed [31:0] se_reg;

    // Multiplication result from dk_rs_mulk
    wire signed [35:0] y;
    // unused high bits of y
    wire unused = &{1'b0, y[35:32]};

    // Registers to capture intermediate multiplier results (32-bit only)
    reg signed [31:0] vt_tmp_reg;
    reg signed [31:0] ve_tmp_reg;
    reg signed [31:0] vf_prime_reg;

    // Derived signals from OLD register values and captured inputs
    wire signed [31:0] us = lat_q ? V5 : 32'sd0;
    wire signed [31:0] vt_diff = us - vt_r;
    wire signed [31:0] p = lat_q ? (vt_diff >>> 1) : vt_diff;
    wire              clamp_flag = p < -VCL;
    wire signed [31:0] p_clamp = clamp_flag ? -VCL : p;
    wire              on_prime = p_clamp > VBE;
    wire signed [31:0] tgt = clamp_flag ? (us + VCL) : us;
    wire [17:0]       kv = clamp_flag ? K_CL1 : (lat_q ? K_T1 : K_T0);
    wire [5:0]        sv = clamp_flag ? SH_CL1 : (lat_q ? SH_T1 : SH_T0);

    // Diode-OR and efrc inputs
    wire signed [31:0] vn = noise_q ? VNOISE : 32'sd0;
    wire signed [31:0] vb = (ve_r - VD) > (vn - (VD <<< 1)) ? (ve_r - VD) : (vn - (VD <<< 1));
    wire signed [32:0] d  = {vb[31], vb} - {VBE_EF[31], VBE_EF};
    wire signed [35:0] d_ext = { {3{d[32]}}, d };
    // oe uses sign-extended se_reg
    wire              oe = $signed(d_ext) > $signed({{4{se_reg[31]}}, se_reg});

    // Temporary results from the multiplier (used at commit)
    wire signed [31:0] vt_prime = (clamp_flag && !lat_q) ? tgt : vt_r + vt_tmp_reg;
    wire signed [31:0] ve_prime = ve_r + ve_tmp_reg;
    wire signed [31:0] vf_prime = vf_prime_reg;

    // Operand, coefficient and shift selection for the single dk_rs_mulk instance
    wire signed [35:0] vf_p36 = {{4{vf_r[31]}}, vf_r} + y;
    wire signed [35:0] mx = (cyc == 4'd0) ? ($signed({{4{tgt[31]}}, tgt}) - $signed({{4{vt_r[31]}}, vt_r})) :
                            (cyc == 4'd1) ? (on_prime ? -$signed({{4{ve_r[31]}}, ve_r}) : ($signed({{4{V5[31]}}, V5}) - $signed({{4{ve_r[31]}}, ve_r}))) :
                            (cyc == 4'd2) ? $signed({{4{vf_r[31]}}, vf_r}) :
                            (cyc == 4'd3) ? d_ext :
                            (cyc == 4'd6) ? (oe ? (y - $signed({{4{vf_r[31]}}, vf_r})) : -$signed({{4{vf_r[31]}}, vf_r})) :
                            (cyc == 4'd9) ? vf_p36 :
                            36'sd0;
    wire [17:0] mk = (cyc == 4'd0) ? kv :
                    (cyc == 4'd1) ? (on_prime ? K_ED : K_EC) :
                    (cyc == 4'd2) ? G_E :
                    (cyc == 4'd3) ? G_ON :
                    (cyc == 4'd6) ? (oe ? K_ON : K_OFF) :
                    (cyc == 4'd9) ? G_OUT :
                    18'd0;
    wire [5:0] ms = (cyc == 4'd0) ? sv :
                    (cyc == 4'd1) ? (on_prime ? SH_ED : SH_EC) :
                    (cyc == 4'd2) ? SH_GE :
                    (cyc == 4'd3) ? SH_GON :
                    (cyc == 4'd6) ? (oe ? SH_ON : SH_OFF) :
                    (cyc == 4'd9) ? SH_GOUT :
                    6'd0;
    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));

    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0; cyc <= 4'd0; lat_q <= 1'b0; noise_q <= 1'b0;
            vt_r <= 32'sd0; ve_r <= 32'sd0; on_r <= 1'b0; vf_r <= 32'sd0; vout_r <= 32'sd0;
            vt_tmp_reg <= 32'sd0; ve_tmp_reg <= 32'sd0; vf_prime_reg <= 32'sd0; se_reg <= 32'sd0;
        end else if (ce_au) begin
            busy <= 1'b1; cyc <= 4'd0; lat_q <= lat; noise_q <= noise;
        end else if (busy) begin
            cyc <= cyc + 4'd1;
            // Capture intermediate results at the specified cycles
            if (cyc == 4'd3) vt_tmp_reg <= y[31:0];
            if (cyc == 4'd4) ve_tmp_reg <= y[31:0];
            if (cyc == 4'd5) se_reg <= y[31:0];
            if (cyc == 4'd9) vf_prime_reg <= vf_r + y[31:0];
            if (cyc == 4'd12) begin // commit on edge 13
                busy <= 1'b0;
                vt_r <= vt_prime;
                ve_r <= ve_prime;
                on_r <= on_prime;
                vf_r <= vf_prime;
                vout_r <= y[31:0];
            end
        end
    end

    assign vt = vt_r;
    assign ve = ve_r;
    assign on = on_r;
    assign vf = vf_r;
    assign vout = vout_r;
endmodule
`default_nettype wire
