// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_wpulse.v -- the walk circuit's pulse and its filter (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_wpulse (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    input  wire q6,
    output wire signed [31:0] vc,
    output wire signed [31:0] vh,
    output wire signed [31:0] vs
);
    /* Local parameters */
    // V32 constants
    localparam signed [31:0] V5     = 32'd335544320;   // 5 V
    localparam signed [31:0] VCL    = 32'd40265318;    // 0.6 V
    localparam signed [31:0] NEG_VCL = -32'd40265318;   // -VCL

    // G_N values
    localparam [17:0] G_N_VAL_L0_Q0 = 18'd178329;  // shift 18
    localparam [5:0]  G_N_SH_L0_Q0  = 6'd18;
    localparam [17:0] G_N_VAL_L0_Q1 = 18'd169947;  // shift 20
    localparam [5:0]  G_N_SH_L0_Q1  = 6'd20;
    localparam [17:0] G_N_VAL_L1_Q0 = 18'd166971;  // shift 18
    localparam [5:0]  G_N_SH_L1_Q0  = 6'd18;
    localparam [17:0] G_N_VAL_L1_Q1 = 18'd144233;  // shift 20
    localparam [5:0]  G_N_SH_L1_Q1  = 6'd20;

    // K_N values
    localparam [17:0] K_N_VAL_L0_Q0 = 18'd230555; // shift 31
    localparam [5:0]  K_N_SH_L0_Q0  = 6'd31;
    localparam [17:0] K_N_VAL_L0_Q1 = 18'd151043; // shift 29
    localparam [5:0]  K_N_SH_L0_Q1  = 6'd29;
    localparam [17:0] K_N_VAL_L1_Q0 = 18'd215870; // shift 31
    localparam [5:0]  K_N_SH_L1_Q0  = 6'd31;
    localparam [17:0] K_N_VAL_L1_Q1 = 18'd256384; // shift 30
    localparam [5:0]  K_N_SH_L1_Q1  = 6'd30;

    // K_CL values (by lat)
    localparam [17:0] K_CL_VAL_L0 = 18'd180254; // shift 29
    localparam [5:0]  K_CL_SH_L0  = 6'd29;
    localparam [17:0] K_CL_VAL_L1 = 18'd148635; // shift 29
    localparam [5:0]  K_CL_SH_L1  = 6'd29;

    // Other constants
    localparam [17:0] K_HP_VAL    = 18'd212467; // shift 31
    localparam [5:0]  K_HP_SH     = 6'd31;
    localparam [17:0] G_DIV_VAL   = 18'd131072; // shift 18
    localparam [5:0]  G_DIV_SH    = 6'd18;
    localparam [17:0] K_LP_VAL    = 18'd162756; // shift 22
    localparam [5:0]  K_LP_SH     = 6'd22;

    /* Parameter selection based on inputs */
    wire [17:0] G_N_VAL;
    wire [5:0]  G_N_SH;
    assign G_N_VAL = (lat & q6) ? G_N_VAL_L1_Q1 :
                     (lat & ~q6) ? G_N_VAL_L1_Q0 :
                     (~lat & q6) ? G_N_VAL_L0_Q1 :
                                   G_N_VAL_L0_Q0;
    assign G_N_SH  = (lat & q6) ? G_N_SH_L1_Q1 :
                     (lat & ~q6) ? G_N_SH_L1_Q0 :
                     (~lat & q6) ? G_N_SH_L0_Q1 :
                                   G_N_SH_L0_Q0;

    wire [17:0] K_N_VAL;
    wire [5:0]  K_N_SH;
    assign K_N_VAL = (lat & q6) ? K_N_VAL_L1_Q1 :
                     (lat & ~q6) ? K_N_VAL_L1_Q0 :
                     (~lat & q6) ? K_N_VAL_L0_Q1 :
                                   K_N_VAL_L0_Q0;
    assign K_N_SH  = (lat & q6) ? K_N_SH_L1_Q1 :
                     (lat & ~q6) ? K_N_SH_L1_Q0 :
                     (~lat & q6) ? K_N_SH_L0_Q1 :
                                   K_N_SH_L0_Q0;

    wire [17:0] K_CL_VAL;
    wire [5:0]  K_CL_SH;
    assign K_CL_VAL = lat ? K_CL_VAL_L1 : K_CL_VAL_L0;
    assign K_CL_SH  = lat ? K_CL_SH_L1  : K_CL_SH_L0;

    /* Registers */
    reg signed [31:0] vc_reg;
    reg signed [31:0] vh_reg;
    reg signed [31:0] vs_reg;

    /* Output assignments */
    assign vc = vc_reg;
    assign vh = vh_reg;
    assign vs = vs_reg;

    /* Helper wires for combinational logic (old values already in registers) */
    // us computation
    wire signed [31:0] us = lat ? V5 : 32'd0;
    // Step 1: p calculation
    wire signed [32:0] d1 = {us[31], us} - {vc_reg[31], vc_reg};
    wire signed [63:0] pp1 = $signed(d1) * $signed({46'd0, G_N_VAL});
    wire signed [63:0] ps1 = pp1 >>> G_N_SH;
    wire signed [31:0] p_raw = ps1[31:0];
    wire signed [31:0] p = (p_raw < NEG_VCL) ? NEG_VCL : p_raw;
    // Select K and SH for vc step based on p_raw
    wire [17:0] K_val_vc = (p_raw < NEG_VCL) ? K_CL_VAL : K_N_VAL;
    wire [5:0]  K_sh_vc  = (p_raw < NEG_VCL) ? K_CL_SH : K_N_SH;
    // Step 1 target for vc
    wire signed [31:0] target_vc = (p_raw < NEG_VCL) ? (us + VCL) : us;
    // Step 2: vc update
    wire signed [32:0] d2 = {target_vc[31], target_vc} - {vc_reg[31], vc_reg};
    wire signed [63:0] pp2 = $signed(d2) * $signed({46'd0, K_val_vc});
    wire signed [63:0] ps2 = pp2 >>> K_sh_vc;
    wire signed [31:0] new_vc = vc_reg + ps2[31:0];
    // Step 3: vh update
    wire signed [31:0] vq = q6 ? 32'd0 : p;
    wire signed [32:0] d3 = {vq[31], vq} - {vh_reg[31], vh_reg};
    wire signed [63:0] pp3 = $signed(d3) * $signed({46'd0, K_HP_VAL});
    wire signed [63:0] ps3 = pp3 >>> K_HP_SH;
    wire signed [31:0] new_vh = vh_reg + ps3[31:0];
    // hp is 33-bit d3 truncated to 32 bits
    wire signed [31:0] hp = d3[31:0];
    // Step 4: vs target computation
    wire signed [63:0] pp_hp_div = $signed(hp) * $signed({46'd0, G_DIV_VAL});
    wire signed [63:0] ps_hp_div = pp_hp_div >>> G_DIV_SH;
    wire signed [31:0] target_vs = ps_hp_div[31:0];
    // Step 4: vs update
    wire signed [32:0] d4 = {target_vs[31], target_vs} - {vs_reg[31], vs_reg};
    wire signed [63:0] pp4 = $signed(d4) * $signed({46'd0, K_LP_VAL});
    wire signed [63:0] ps4 = pp4 >>> K_LP_SH;
    wire signed [31:0] new_vs = vs_reg + ps4[31:0];

    /* Unused wire sink to keep Verilator from warning about unused bits of wide products */
    wire unused = &{1'b0, ps1[63:32], ps2[63:32], ps3[63:32], ps_hp_div[63:32], ps4[63:32]};

    /* Sequential logic */
    always @(posedge clk) begin
        if (reset) begin
            vc_reg <= 32'd0;
            vh_reg <= 32'd0;
            vs_reg <= 32'd0;
        end else if (ce_au) begin
            vc_reg <= new_vc;
            vh_reg <= new_vh;
            vs_reg <= new_vs;
        end
    end
endmodule
`default_nettype wire
