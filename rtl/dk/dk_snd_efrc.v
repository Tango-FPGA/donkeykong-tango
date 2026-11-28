// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_efrc.v -- an emitter follower and its RC output stage (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_efrc #(
    parameter [17:0] K_ON = 18'd146107,
    parameter [5:0] SH_ON = 6'd22,
    parameter [17:0] G_ON = 18'd256720,
    parameter [5:0] SH_GON = 6'd18,
    parameter [17:0] K_OFF = 18'd242373,
    parameter [5:0] SH_OFF = 6'd27,
    parameter [17:0] G_E = 18'd254036,
    parameter [5:0] SH_GE = 6'd18,
    parameter [17:0] G_OUT = 18'd188301,
    parameter [5:0] SH_GOUT = 6'd18
) (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire signed [31:0] vb,
    output wire signed [31:0] vf,
    output wire signed [31:0] vout
);
    // Constants
    localparam signed [31:0] VBE_EF = 32'sd46976205;

    // Register for the emitter follower voltage (signed V32)
    reg signed [31:0] vf_r;

    // Extended signals
    wire signed [63:0] vf64 = {{32{vf_r[31]}}, vf_r};
    wire signed [63:0] d64  = {{32{vb[31]}}, vb} - {{32{VBE_EF[31]}}, VBE_EF};

    // Multiplication function returning 64-bit result
    function signed [63:0] mul64;
        input signed [63:0] x;
        input [17:0] k;
        input [5:0] sh;
        begin
            mul64 = (x * $signed({1'b0, k})) >>> sh;
        end
    endfunction

    // vout
    wire signed [63:0] so64 = mul64(vf64, G_OUT, SH_GOUT);

    // comparison
    wire signed [63:0] se64 = mul64(vf64, G_E, SH_GE);

    // on flag
    wire on = d64 > se64;

    // target
    wire signed [63:0] t64 = mul64(d64, G_ON, SH_GON);
    wire signed [63:0] tgt64 = on ? t64 : 64'sd0;

    // RC step
    wire signed [63:0] diff64 = tgt64 - vf64;
    wire signed [63:0] sk64 = mul64(diff64, on ? K_ON : K_OFF, on ? SH_ON : SH_OFF);
    wire signed [31:0] nxt = vf_r + sk64[31:0];

    // Outputs
    assign vf   = vf_r;
    assign vout = so64[31:0];

    // Unused high bits sink
    wire unused = &{1'b0, so64[63:32], sk64[63:32]};

    // Sequential logic
    always @(posedge clk) begin
        if (reset)
            vf_r <= 32'sd0;
        else if (ce_au)
            vf_r <= nxt;
    end

endmodule
`default_nettype wire
