// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_walk.v -- the walk sound circuit (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_walk (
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
    output wire signed [31:0] vc,
    output wire signed [31:0] vh
);
    // Dummy wires for unconnected vo outputs
    /* verilator lint_off UNUSEDSIGNAL */
    wire signed [31:0] dummy_vo_invosc;
    wire signed [31:0] dummy_vo_555cv;
    /* verilator lint_on UNUSEDSIGNAL */

    // Instantiate submodules
    dk_snd_invosc #(
        .K_SER(18'd260096),
        .SH_SER(6'd31),
        .K_PAR(18'd143052),
        .SH_PAR(6'd30),
        .VT_UP(32'sd166497092),
        .VT_DN(32'sd196427645),
        .T_RAT(32'sd305040291),
        .T_CLL(-32'sd610081),
        .T_CLH(32'sd31114110)
    ) u_invosc (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .vc(osc_vc),
        .g(osc_g),
        .vo(dummy_vo_invosc)
    );

    dk_snd_cvmix #(
        .T00(32'sd149040317),
        .T01(32'sd199942064),
        .T10(32'sd207916289),
        .T11(32'sd259990040),
        .K0(18'd190698),
        .SH0(6'd28),
        .K1(18'd188089),
        .SH1(6'd28)
    ) u_cvmix (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .lat(lat),
        .o(~osc_g),
        .v(cv)
    );

    dk_snd_555cv #(
        .K_CH(18'd142978),
        .SH_CH(6'd26),
        .K_DIS(18'd195570),
        .SH_DIS(6'd25),
        .VOH(32'sd301989888)
    ) u_555cv (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .cv(cv),
        .vc(a_vc),
        .q(a_q),
        .vo(dummy_vo_555cv)
    );

    dk_snd_wpulse u_wpulse (
        .clk(clk),
        .reset(reset),
        .ce_au(ce_au),
        .lat(lat),
        .q6(a_q),
        .vc(vc),
        .vh(vh),
        .vs(vout)
    );
endmodule
`default_nettype wire
