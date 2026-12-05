// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_s7.v -- the Radar Scope SOUND7 circuit (6H Q7): two CD4049 oscillators, the CV network, a 556 half and the output network dk_rs_snd_s7out (TRS2-03-SOU; constants: tools/dk_rs_snd_s7.py).
`default_nettype none
module dk_rs_snd_s7 (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire en,
    output wire signed [31:0] vout,
    output wire signed [31:0] fm_vc,
    output wire fm_g,
    output wire signed [31:0] cv,
    output wire signed [31:0] a_vc,
    output wire a_q,
    output wire signed [31:0] lfo_vc,
    output wire lfo_g,
    output wire signed [31:0] v45,
    output wire signed [31:0] v44,
    output wire signed [31:0] vh
);
    // Sequencing per spec dk_rs_mulk, "Sequencing a leaf around it".
    // Edge 0 is the ce_au edge; cycle n is the clock period after edge n, and cyc == n during it. The counter steps
    // on every clock, never on ce_au. The branch `if (cyc == n)` in the busy part runs on edge n + 1, so edge 7 (D)
    // is the `cyc == 3'd6` branch.

    // ## Constants (signed 32-bit)
    localparam signed [31:0] V5       = 32'sd335544320;   // 5 V
    localparam signed [31:0] VCLAMP   = 32'sd6710886;      // 0.1 V

    // FM oscillator constants
    localparam signed [31:0] FM_VT_UP  = 32'sd166497092;
    localparam signed [31:0] FM_VT_DN  = 32'sd196427645;
    localparam signed [31:0] FM_T_RAT  = 32'sd305040291;
    localparam signed [31:0] FM_T_CLL  = -32'sd610081;
    localparam signed [31:0] FM_T_CLH  = 32'sd31114110;
    localparam [17:0]       FM_K_SER  = 18'd174535;
    localparam [5:0]        FM_SH_SER = 6'd26;
    localparam [17:0]       FM_K_PAR  = 18'd191964;
    localparam [5:0]        FM_SH_PAR = 6'd26;

    // LFO oscillator constants
    localparam signed [31:0] LF_VT_UP  = 32'sd155424129;
    localparam signed [31:0] LF_VT_DN  = 32'sd199850197;
    localparam signed [31:0] LF_T_RAT  = 32'sd333724007;
    localparam signed [31:0] LF_T_CLL  = -32'sd36406;
    localparam signed [31:0] LF_T_CLH  = 32'sd1856719;
    localparam [17:0]       LF_K_SER  = 18'd225954;
    localparam [5:0]        LF_SH_SER = 6'd34;
    localparam [17:0]       LF_K_PAR  = 18'd227187;
    localparam [5:0]        LF_SH_PAR = 6'd34;

    // CV mix constants
    localparam signed [31:0] T00 = 32'sd63741768;
    localparam signed [31:0] T01 = 32'sd300594353;
    localparam [17:0]       K0  = 18'd222838;
    localparam [5:0]        SH0 = 6'd27;

    // 555 constants
    localparam [17:0] K_CH  = 18'd142978;
    localparam [17:0] K_DIS = 18'd195570;

    // ## State registers
    reg signed [31:0] fm_vc_r, cv_r, a_vc_r, lfo_vc_r;
    reg               fm_g_r, a_q_r, lfo_g_r;
    reg               busy, en_q;                // en captured on edge 0
    reg        [2:0]  cyc;                       // cycle number of the update (edge 0 = the ce_au edge)

    // Temporaries for committed values
    reg signed [31:0] fm_vc_t, cv_t, a_vc_t;
    reg               fm_g_t, a_q_t;

    // Result of the shared multiplier
    wire signed [35:0] y;                        // dk_rs_mulk result: the product issued three cycles earlier

    // ## Oscillator (FM) logic
    wire signed [31:0] fm_x    = fm_vc_r + (fm_g_r ? V5 : 32'sd0);
    wire              fm_g_new = fm_g_r ? (fm_x > FM_VT_DN) : (fm_x > FM_VT_UP);
    wire signed [31:0] fm_y_o  = fm_vc_r + (fm_g_new ? V5 : 32'sd0);
    wire signed [31:0] fm_r    = fm_g_new ? 32'sd0 : FM_T_RAT;
    wire signed [31:0] fm_t    = (fm_x < -VCLAMP) ? (fm_r + FM_T_CLL) : (fm_x > (V5 + VCLAMP)) ? (fm_r + FM_T_CLH) : (fm_g_new ? 32'sd0 : V5);
    wire signed [31:0] fm_diff = fm_t - fm_y_o;
    wire signed [35:0] fm_x_t  = {{4{fm_diff[31]}}, fm_diff};
    wire [17:0]       fm_coeff = (fm_x < -VCLAMP || fm_x > (V5 + VCLAMP)) ? FM_K_PAR : FM_K_SER;
    wire [5:0]        fm_shift = (fm_x < -VCLAMP || fm_x > (V5 + VCLAMP)) ? FM_SH_PAR : FM_SH_SER;

    // ## Oscillator (LFO) logic
    wire signed [31:0] lfo_x    = lfo_vc_r + (lfo_g_r ? V5 : 32'sd0);
    wire              lfo_g_new = lfo_g_r ? (lfo_x > LF_VT_DN) : (lfo_x > LF_VT_UP);
    wire signed [31:0] lfo_y_o  = lfo_vc_r + (lfo_g_new ? V5 : 32'sd0);
    wire signed [31:0] lfo_r    = lfo_g_new ? 32'sd0 : LF_T_RAT;
    wire signed [31:0] lfo_t    = (lfo_x < -VCLAMP) ? (lfo_r + LF_T_CLL) : (lfo_x > (V5 + VCLAMP)) ? (lfo_r + LF_T_CLH) : (lfo_g_new ? 32'sd0 : V5);
    wire signed [31:0] lfo_diff = lfo_t - lfo_y_o;
    wire signed [35:0] lfo_x_t  = {{4{lfo_diff[31]}}, lfo_diff};
    wire [17:0]       lfo_coeff = (lfo_x < -VCLAMP || lfo_x > (V5 + VCLAMP)) ? LF_K_PAR : LF_K_SER;
    wire [5:0]        lfo_shift = (lfo_x < -VCLAMP || lfo_x > (V5 + VCLAMP)) ? LF_SH_PAR : LF_SH_SER;

    // ## CV mix logic
    wire signed [31:0] t_cv   = fm_g_r ? T00 : T01;
    wire signed [35:0] cv_diff = {{4{t_cv[31]}}, t_cv} - {{4{cv_r[31]}}, cv_r};

    // ## 555 logic
    wire              q_new   = a_q_r ? (a_vc_r >= cv_r ? 1'b0 : 1'b1) : (a_vc_r <= (cv_r >>> 1) ? 1'b1 : 1'b0);
    wire signed [31:0] t_555   = q_new ? V5 : 32'sd0;
    wire signed [35:0] diff_555 = {{4{t_555[31]}}, t_555} - {{4{a_vc_r[31]}}, a_vc_r};

    // ## Multiplication schedule
    wire signed [35:0] mx = (cyc == 3'd0) ? fm_x_t :
                            (cyc == 3'd1) ? cv_diff :
                            (cyc == 3'd2) ? diff_555 :
                            (cyc == 3'd3) ? lfo_x_t :
                            36'sd0;
    wire [17:0]       mk = (cyc == 3'd0) ? fm_coeff :
                            (cyc == 3'd1) ? K0 :
                            (cyc == 3'd2) ? (q_new ? K_CH : K_DIS) :
                            (cyc == 3'd3) ? lfo_coeff :
                            18'd0;
    wire [5:0]        ms = (cyc == 3'd0) ? fm_shift :
                            (cyc == 3'd1) ? SH0 :
                            (cyc == 3'd2) ? (q_new ? 6'd26 : 6'd25) :
                            (cyc == 3'd3) ? lfo_shift :
                            6'd0;

    // Instantiate shared multiplier
    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));

    // ## Update logic
    always @(posedge clk) begin
        if (reset) begin
            busy        <= 1'b0; cyc         <= 3'd0; en_q      <= 1'b0;
            fm_vc_r     <= 32'sd0; fm_g_r    <= 1'b0; cv_r     <= 32'sd0; a_vc_r    <= 32'sd0; a_q_r     <= 1'b1;
            lfo_vc_r    <= 32'sd0; lfo_g_r   <= 1'b0; fm_vc_t  <= 32'sd0; fm_g_t   <= 1'b0; cv_t     <= 32'sd0; a_vc_t <= 32'sd0; a_q_t <= 1'b0;
        end else if (ce_au) begin // edge 0: start the update, capture the inputs
            busy    <= 1'b1; cyc <= 3'd0; en_q <= en;
        end else if (busy) begin // one step on every clock until edge 7
            cyc <= cyc + 3'd1;
            case (cyc)
                3'd3: begin // cycle 3: FM update
                    fm_vc_t <= fm_vc_r + $signed(y[31:0]);
                    fm_g_t  <= fm_g_new;
                end
                3'd4: begin // cycle 4: CV mix
                    cv_t <= cv_r + $signed(y[31:0]);
                end
                3'd5: begin // cycle 5: 555 (a_vc and a_q)
                    a_vc_t <= en_q ? a_vc_r + $signed(y[31:0]) : 32'sd0;
                    a_q_t  <= en_q ? q_new : 1'b1;
                end
                default: ;
            endcase
            if (cyc == 3'd6) begin // commit edge 7
                busy <= 1'b0;
                fm_vc_r <= fm_vc_t;
                fm_g_r  <= fm_g_t;
                cv_r    <= cv_t;
                a_vc_r  <= a_vc_t;
                a_q_r   <= a_q_t;
                lfo_vc_r <= lfo_vc_r + $signed(y[31:0]);
                lfo_g_r <= lfo_g_new;
            end
        end
    end
    wire unused = &{1'b0, y[35:32]};

    // ## Outputs
    assign fm_vc = fm_vc_r;
    assign fm_g  = fm_g_r;
    assign cv    = cv_r;
    assign a_vc  = a_vc_r;
    assign a_q   = a_q_r;
    assign lfo_vc = lfo_vc_r;
    assign lfo_g  = lfo_g_r;

    // External block outputs
    dk_rs_snd_s7out u_out (.clk(clk), .reset(reset), .ce_au(ce_au), .hi(!lfo_g_r), .q8(a_q_r & en), .v45(v45),
        .v44(v44), .vh(vh), .vo(vout));

endmodule
`default_nettype wire
