// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_stomp.v -- the stomp sound circuit (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_stomp (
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
    // Constants
    localparam signed [31:0] VNOISE = 32'sd335544320;
    localparam signed [31:0] VD = 32'sd26843546;

    // Combinational logic
    wire signed [31:0] vn = noise ? VNOISE : 32'sd0;
    wire signed [31:0] ve_minus_vd = ve - VD;
    wire signed [31:0] vn_minus_2vd = vn - 2 * VD;
    wire signed [31:0] vb = ve_minus_vd > vn_minus_2vd ? ve_minus_vd : vn_minus_2vd;

    // Instances
    dk_snd_trig #(
        .K_EC (246495),
        .SH_EC (34),
        .K_ED (169453),
        .SH_ED (30)
    ) trig_inst (
        .clk   (clk),
        .reset (reset),
        .ce_au (ce_au),
        .lat   (lat),
        .vt    (vt),
        .ve    (ve),
        .on    (on)
    );

    dk_snd_efrc #(
        .K_ON (256645),
        .SH_ON (25),
        .G_ON (237098),
        .K_OFF (226533),
        .G_E (226069)
    ) efrc_inst (
        .clk   (clk),
        .reset (reset),
        .ce_au (ce_au),
        .vb    (vb),
        .vf    (vf),
        .vout  (vout)
    );

endmodule
`default_nettype wire
