// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_laser.v -- the Radar Scope laser circuit (6H Q0 SOUND0, its 556 half enabled by SOUND6): the CD4049 oscillator, the CV network, the 556 half and the pulse network dk_rs_snd_lpulse (TRS2-03-SOU; constants: tools/dk_rs_snd_laser.py).
`default_nettype none
module dk_rs_snd_laser (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    input  wire en,
    output wire signed [31:0] vout,
    output wire signed [31:0] osc_vc,
    output wire osc_g,
    output wire signed [31:0] cv,
    output wire signed [31:0] a_vc,
    output wire a_q,
    output wire signed [31:0] vc,
    output wire signed [31:0] vh
);
    // Sequencing per spec dk_rs_mulk, "Sequencing a leaf around it".
    // Edge 0 is the ce_au edge; cycle n is the clock period after edge n, and cyc == n during it. The counter steps
    // on every clock, never on ce_au. The branch `if (cyc == n)` in the busy part runs on edge n + 1, so edge 6 (D)
    // is the `cyc == 3'd5` branch.
    // Constants (signed 32-bit)
    localparam signed [31:0] V5      = 32'sd335544320;    // 5 V
    localparam signed [31:0] VCLAMP  = 32'sd6710886;      // 0.1 V
    localparam signed [31:0] VT_UP   = 32'sd166497092;
    localparam signed [31:0] VT_DN   = 32'sd196427645;
    localparam signed [31:0] T_RAT   = 32'sd305040291;
    localparam signed [31:0] T_CLL   = 32'sd0 - 32'd610081;
    localparam signed [31:0] T_CLH   = 32'sd31114110;
    localparam signed [31:0] K_PAR   = 32'sd216716;
    localparam signed [31:0] SH_PAR  = 32'sd29;
    localparam signed [31:0] K_SER   = 32'sd197018;
    localparam signed [31:0] SH_SER  = 32'sd29;
    localparam signed [31:0] K0      = 32'sd190698;
    localparam signed [31:0] SH0     = 32'sd28;
    localparam signed [31:0] T00     = 32'sd149040317;
    localparam signed [31:0] T01     = 32'sd199942064;
    localparam signed [31:0] K_CH    = 32'sd235337;
    localparam signed [31:0] SH_CH   = 32'sd25;
    localparam signed [31:0] K_DIS   = 32'sd160267;
    localparam signed [31:0] SH_DIS  = 32'sd23;

    // Registers for leaf state
    reg signed [31:0] osc_vc_r, cv_r, a_vc_r;
    reg               osc_g_r, a_q_r;
    reg               busy, en_q;                // en captured on edge 0
    reg        [2:0]  cyc;                       // cycle number of the update (edge 0 = the ce_au edge)
    wire signed [35:0] y;                        // dk_rs_mulk result: the product issued three cycles earlier

    // Temporary registers for commit
    reg signed [31:0] osc_vc_tmp;
    reg              osc_g_tmp;
    reg signed [31:0] cv_tmp;

    // ----- Compute invosc (cycle 0) -----
    wire signed [31:0] x = osc_vc_r + (osc_g_r ? V5 : 32'sd0);
    wire g_prime = osc_g_r ? (x > VT_DN) : (x > VT_UP);
    wire signed [31:0] y_inv = osc_vc_r + (g_prime ? V5 : 32'sd0);
    wire signed [31:0] r = g_prime ? 32'sd0 : T_RAT;
    wire signed [31:0] t_inv = (x < -VCLAMP) ? (r + T_CLL) :
                                (x > V5 + VCLAMP) ? (r + T_CLH) :
                                (g_prime ? 32'sd0 : V5);
    wire signed [31:0] diff32_inv = t_inv - y_inv;
    wire signed [35:0] diff36_inv = $signed({{4{diff32_inv[31]}}, diff32_inv});
    wire [17:0] coeff_k_inv = (x < -VCLAMP) || (x > V5 + VCLAMP) ? K_PAR[17:0] : K_SER[17:0];
    wire [5:0]  shift_sh_inv = (x < -VCLAMP) || (x > V5 + VCLAMP) ? SH_PAR[5:0] : SH_SER[5:0];

    // ----- Compute cvmix (cycle 1) -----
    wire signed [31:0] t_cvmix = osc_g_r ? T00 : T01; // NOT osc_g
    wire signed [31:0] diff32_cvmix = t_cvmix - cv_r;
    wire signed [35:0] diff36_cvmix = $signed({{4{diff32_cvmix[31]}}, diff32_cvmix});
    wire [17:0] coeff_k_cvmix = K0[17:0];
    wire [5:0]  shift_sh_cvmix = SH0[5:0];

    // ----- Compute 555 (cycle 2) -----
    wire q_prime = a_q_r ? (a_vc_r >= cv_r ? 1'b0 : 1'b1) :
                    (a_vc_r <= (cv_r >>> 1) ? 1'b1 : 1'b0);
    wire signed [31:0] t_555 = q_prime ? V5 : 32'sd0;
    wire signed [31:0] diff32_555 = t_555 - a_vc_r;
    wire signed [35:0] diff36_555 = $signed({{4{diff32_555[31]}}, diff32_555});
    wire [17:0] coeff_k_555 = q_prime ? K_CH[17:0] : K_DIS[17:0];
    wire [5:0]  shift_sh_555 = q_prime ? SH_CH[5:0] : SH_DIS[5:0];

    // ----- Multiplier interface -----
    wire signed [35:0] mx = (cyc == 3'd0) ? diff36_inv :
                            (cyc == 3'd1) ? diff36_cvmix :
                            (cyc == 3'd2) ? diff36_555 : 36'd0;
    wire [17:0] mk = (cyc == 3'd0) ? coeff_k_inv :
                      (cyc == 3'd1) ? coeff_k_cvmix :
                      (cyc == 3'd2) ? coeff_k_555 : 18'd0;
    wire [5:0]  ms = (cyc == 3'd0) ? shift_sh_inv :
                      (cyc == 3'd1) ? shift_sh_cvmix :
                      (cyc == 3'd2) ? shift_sh_555 : 6'd0;

    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));
    wire unused_y = &{1'b0, y[35:32]};

    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0; cyc <= 3'd0; en_q <= 1'b0;
            osc_vc_r <= 32'sd0; osc_g_r <= 1'b0; cv_r <= 32'sd0; a_vc_r <= 32'sd0; a_q_r <= 1'b1;
            osc_vc_tmp <= 32'sd0; osc_g_tmp <= 1'b0; cv_tmp <= 32'sd0;
        end else if (ce_au) begin
            busy <= 1'b1; cyc <= 3'd0; en_q <= en;
        end else if (busy) begin
            cyc <= cyc + 3'd1;
            if (cyc == 3'd3) begin // cycle 3 (M1 result)
                osc_vc_tmp <= osc_vc_r + $signed(y[31:0]);
                osc_g_tmp <= g_prime;
            end
            if (cyc == 3'd4) begin // cycle 4 (M2 result)
                cv_tmp <= cv_r + $signed(y[31:0]);
            end
            if (cyc == 3'd5) begin // commit at edge 6
                osc_vc_r <= osc_vc_tmp;
                osc_g_r <= osc_g_tmp;
                cv_r <= cv_tmp;
                if (en_q) begin
                    a_vc_r <= a_vc_r + $signed(y[31:0]);
                    a_q_r <= q_prime;
                end else begin
                    a_vc_r <= 32'sd0;
                    a_q_r <= 1'b1;
                end
                busy <= 1'b0;
            end
        end
    end

    dk_rs_snd_lpulse u_lpulse (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(lat), .q(a_q_r & en), .vc(vc), .vh(vh), .vs(vout));

    assign osc_vc = osc_vc_r;
    assign osc_g = osc_g_r;
    assign cv = cv_r;
    assign a_vc = a_vc_r;
    assign a_q = a_q_r;
endmodule
`default_nettype wire
