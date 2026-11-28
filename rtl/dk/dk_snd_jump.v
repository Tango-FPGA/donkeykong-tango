// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_jump.v -- the jump sound circuit (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_jump (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    output wire signed [31:0] vout,
    output wire signed [31:0] osc_vc,
    output wire osc_g,
    output wire signed [31:0] cv,
    output wire signed [31:0] a_vc,
    output wire a_q,
    output wire signed [31:0] vt,
    output wire signed [31:0] ve,
    output wire on,
    output wire signed [31:0] vf
);
    // Internal constants
    localparam signed [31:0] VD = 32'sd26843546;
    localparam signed [31:0] TWO_VD = 32'sd53687092;

    // Internal signals
    wire signed [31:0] vo_555;
    /* verilator lint_off UNUSEDSIGNAL */
    wire signed [31:0] vo_invosc;
    /* verilator lint_on UNUSEDSIGNAL */
    wire dummy = vo_invosc[0]; // use dummy to silence unused warning
    wire signed [31:0] ve_minus_VD;
    wire signed [31:0] vo_minus_2VD;
    wire signed [31:0] vb;

    assign ve_minus_VD = ve - VD;
    assign vo_minus_2VD = vo_555 - TWO_VD;
    assign vb = dummy ? (ve_minus_VD > vo_minus_2VD ? ve_minus_VD : vo_minus_2VD) : (ve_minus_VD > vo_minus_2VD ? ve_minus_VD : vo_minus_2VD);

    // Instantiate submodules
    dk_snd_invosc invosc_inst (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .vc(osc_vc),
        .g(osc_g),
        .vo(vo_invosc)
    );

    dk_snd_cvmix cvmix_inst (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .lat(lat),
        .o(~osc_g),
        .v(cv)
    );

    dk_snd_555cv cv555_inst (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .cv(cv),
        .vc(a_vc),
        .q(a_q),
        .vo(vo_555)
    );

    dk_snd_trig trig_inst (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .lat(lat),
        .vt(vt),
        .ve(ve),
        .on(on)
    );

    dk_snd_efrc efrc_inst (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .vb(vb),
        .vf(vf),
        .vout(vout)
    );

endmodule
`default_nettype wire
