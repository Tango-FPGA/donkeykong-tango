// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_invosc.v -- a CD4049 inverter RC oscillator (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none

module dk_snd_invosc #(
    parameter [17:0] K_SER = 18'd188288,
    parameter [5:0]  SH_SER = 6'd31,
    parameter [17:0] K_PAR = 18'd189315,
    parameter [5:0]  SH_PAR = 6'd31,
    parameter signed [31:0] VT_UP  = 32'sd155424129,
    parameter signed [31:0] VT_DN  = 32'sd199850197,
    parameter signed [31:0] T_RAT  = 32'sd333724007,
    parameter signed [31:0] T_CLL  = -32'sd36406,
    parameter signed [31:0] T_CLH  = 32'sd1856719
) (
    input  wire        clk,
    input  wire        reset,
    input  wire        ce_au,
    output wire signed [31:0] vc,
    output wire        g,
    output wire signed [31:0] vo
);

    /*----- local constants -------------------------------------------------*/
    localparam signed [31:0] V5           = 32'sd335544320; // 5 V in V32
    localparam signed [31:0] VCLAMP       = 32'sd6710886;  // 0.1 V clamp
    localparam signed [31:0] V5_PLUS_VCLAMP = V5 + VCLAMP;   // 5 V + clamp
    localparam signed [31:0] NEG_VCLAMP   = -VCLAMP;

    /*----- registers -------------------------------------------------------*/
    reg signed [31:0] vc_reg = 32'sd0;
    reg              g_reg = 1'b0;

    /*----- combinational signals ------------------------------------------*/
    wire signed [32:0] vc_s = {vc_reg[31], vc_reg};          // sign-extend
    wire signed [32:0] x   = vc_s + (g_reg ? {1'b0, V5} : 33'd0);
    wire               g_next = g_reg ? (x > $signed({VT_DN[31], VT_DN})) : (x > $signed({VT_UP[31], VT_UP}));
    wire signed [32:0] y   = vc_s + (g_next ? {1'b0, V5} : 33'd0);
    wire signed [31:0] r   = g_next ? 32'd0 : T_RAT;

    /*----- t and coefficient selection ------------------------------------*/
    wire signed [31:0] t;
    wire [17:0]        K_sel;
    wire [5:0]         SH_sel;
    assign {t, K_sel, SH_sel} =
        (x < $signed({NEG_VCLAMP[31], NEG_VCLAMP})) ? {r + T_CLL, K_PAR, SH_PAR} :
        (x > $signed({V5_PLUS_VCLAMP[31], V5_PLUS_VCLAMP})) ? {r + T_CLH, K_PAR, SH_PAR} :
        {g_next ? 32'd0 : V5, K_SER, SH_SER};

    /*----- arithmetic: difference, product, shift ------------------------*/
    wire signed [33:0] d34    = $signed({t[31], t[31], t}) - $signed({y[32], y});
    wire signed [51:0] prod   = d34 * $signed({1'b0, K_sel});
    wire signed [51:0] shifted = prod >>> SH_sel;
    wire signed [31:0] delta  = shifted[31:0];
    wire unused = &{1'b0, shifted[51:32]};

    /*----- sequential logic ------------------------------------------------*/
    always @(posedge clk) begin
        if (reset) begin
            vc_reg <= 32'sd0;
            g_reg  <= 1'b0;
        end else if (ce_au) begin
            vc_reg <= vc_reg + delta;
            g_reg  <= g_next;
        end
    end

    /*----- outputs --------------------------------------------------------*/
    assign vc = vc_reg;
    assign g  = g_reg;
    assign vo = g_reg ? 32'sd0 : V5;

endmodule

`default_nettype wire
