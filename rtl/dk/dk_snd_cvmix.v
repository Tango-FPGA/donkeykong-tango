// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_cvmix.v -- the CV node of one 556 half: the latch bit and the oscillator output through the sheet's resistor network (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_cvmix #(
    parameter [17:0] K0 = 18'd257941,
    parameter [5:0] SH0 = 6'd30,
    parameter signed [31:0] T00 = 32'sd145480754,
    parameter signed [31:0] T01 = 32'sd204142349,
    parameter [17:0] K1 = 18'd238835,
    parameter [5:0] SH1 = 6'd30,
    parameter signed [31:0] T10 = 32'sd190408086,
    parameter signed [31:0] T11 = 32'sd256984340
) (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    input  wire o,
    output wire signed [31:0] v
);
    // Output register
    reg signed [31:0] v_reg;
    assign v = v_reg;

    // Target voltage based on latch and oscillator output
    wire signed [31:0] t_val;
    assign t_val = lat ? (o ? T11 : T10) : (o ? T01 : T00);
    // Coefficient and shift selection
    wire [17:0] K_sel;
    assign K_sel = lat ? K1 : K0;
    wire [5:0] SH_sel;
    assign SH_sel = lat ? SH1 : SH0;

    // RC step intermediate calculations
    wire signed [63:0] d64 = {{32{t_val[31]}}, t_val} - {{32{v_reg[31]}}, v_reg};
    wire signed [63:0] p64 = d64 * $signed({46'd0, K_sel});
    wire signed [63:0] s64 = p64 >>> SH_sel;
    wire unused = &{1'b0, s64[63:32]};

    // RC step update on ce_au clock edge
    always @(posedge clk) begin
        if (reset) begin
            v_reg <= 32'd0;
        end else if (ce_au) begin
            v_reg <= v_reg + s64[31:0];
        end
    end
endmodule
`default_nettype wire
