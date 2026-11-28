// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_trig.v -- a sound trigger one-shot and its envelope (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_trig #( 
    parameter [17:0] K_T1 = 18'd139792,
    parameter [5:0]  SH_T1 = 6'd29,
    parameter [17:0] K_T0 = 18'd139774,
    parameter [5:0]  SH_T0 = 6'd28,
    parameter [17:0] K_CL1 = 18'd139774,
    parameter [5:0]  SH_CL1 = 6'd28,
    parameter [17:0] G_T1 = 18'd131072,
    parameter [5:0]  SH_G  = 6'd18,
    parameter [17:0] K_EC = 18'd173072,
    parameter [5:0]  SH_EC = 6'd34,
    parameter [17:0] K_ED = 18'd237962,
    parameter [5:0]  SH_ED = 6'd31
) ( 
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire lat,
    output wire signed [31:0] vt,
    output wire signed [31:0] ve,
    output wire on
);
    // Local parameters for fixed point constants (V32 values)
    localparam signed [33:0] V5  = 34'd335544320; // 5 V
    localparam signed [33:0] VCL = 34'd40265318;  // 0.6 V
    // Internal registers
    reg signed [31:0] vt_r = 32'd0;
    reg signed [31:0] ve_r = 32'd0;
    reg             on_r = 1'b0;
    // Wires
    wire signed [33:0] vt34 = {{2{vt_r[31]}}, vt_r};
    wire signed [33:0] ve34 = {{2{ve_r[31]}}, ve_r};
    wire signed [33:0] us   = lat ? V5 : 34'd0;
    wire signed [33:0] d_p  = us - vt34;
    wire signed [127:0] pg128 = {{30{d_p[33]}}, d_p} * $signed({46'd0, G_T1});
    wire signed [127:0] pg_s  = pg128 >>> SH_G;
    wire signed [33:0] p     = lat ? pg_s[33:0] : d_p;
    wire                clamp = p < -VCL;
    wire signed [33:0] pp    = clamp ? -VCL : p;
    wire                on_n  = pp > VCL;
    wire signed [33:0] tgt   = clamp ? (us + VCL) : us;
    wire signed [17:0] k_v   = clamp ? K_CL1 : (lat ? K_T1 : K_T0);
    wire [5:0]         sh_v  = clamp ? SH_CL1 : (lat ? SH_T1 : SH_T0);
    wire signed [33:0] d_v   = tgt - vt34;
    wire signed [127:0] v128 = {{30{d_v[33]}}, d_v} * $signed({46'd0, k_v});
    wire signed [127:0] v_shift = v128 >>> sh_v;
    wire signed [63:0]  v_s   = v_shift[63:0];
    wire signed [31:0]  vt_rc = vt_r + v_s[31:0];
    wire signed [31:0]  vt_n  = (clamp && !lat) ? tgt[31:0] : vt_rc;
    wire signed [33:0]  e_t   = on_n ? 34'sd0 : V5;
    wire signed [17:0]  k_e   = on_n ? K_ED : K_EC;
    wire [5:0]          sh_e  = on_n ? SH_ED : SH_EC;
    wire signed [33:0]  d_e   = e_t - ve34;
    wire signed [127:0] e128  = {{30{d_e[33]}}, d_e} * $signed({46'd0, k_e});
    wire signed [127:0] e_shift = e128 >>> sh_e;
    wire signed [63:0]  e_s   = e_shift[63:0];
    wire signed [31:0]  ve_n  = ve_r + e_s[31:0];
    // unused sink to silence unused signal warnings
    wire unused = &{1'b0, pg_s[127:64], pg_s[63:34], v_shift[127:64], v_s[63:32], e_shift[127:64], e_s[63:32], tgt[33:32]};
    // Outputs
    assign vt = vt_r;
    assign ve = ve_r;
    assign on = on_r;
    // Sequential logic
    always @(posedge clk) begin
        if (reset) begin
            vt_r <= 32'd0;
            ve_r <= 32'd0;
            on_r <= 1'b0;
        end else if (ce_au) begin
            vt_r <= vt_n;
            ve_r <= ve_n;
            on_r <= on_n;
        end
    end
endmodule
`default_nettype wire
