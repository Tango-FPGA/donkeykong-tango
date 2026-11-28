// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_mix.v -- the resistor mixer and the Q3 amplifier: stomp, jump, walk and the DAC path to 48 kHz PCM (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_mix (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire ce,
    input  wire signed [31:0] v_stomp,
    input  wire signed [31:0] v_jump,
    input  wire signed [31:0] v_walk,
    input  wire signed [19:0] dac_y,
    output wire signed [15:0] pcm,
    output wire pcm_stb,
    output wire signed [31:0] vm,
    output wire signed [31:0] vh,
    output wire signed [31:0] vo,
    output wire signed [31:0] hs,
    output wire signed [31:0] yh,
    output wire signed [31:0] ls
); 

// Parameters: (K, SH) pairs as per specification
localparam [17:0] K_NODE_K = 245920;   // G_NODE
localparam [5:0]  K_NODE_SH = 22;
localparam [17:0] K_F_K    = 152702;   // K_F
localparam [5:0]  K_F_SH   = 21;
localparam [17:0] K_A_K    = 223673;   // K_A
localparam [5:0]  K_A_SH   = 30;
localparam [17:0] K_O_K    = 148405;   // K_O
localparam [5:0]  K_O_SH   = 25;
localparam [17:0] K_HS_K   = 208505;   // K_HS
localparam [5:0]  K_HS_SH  = 21;
localparam [17:0] C_HS_K   = 132394;   // C_HS
localparam [5:0]  C_HS_SH  = 19;
localparam [17:0] K_LS_K   = 174774;   // K_LS
localparam [5:0]  K_LS_SH  = 24;
localparam [17:0] G_PCM_K  = 231682;   // G_PCM
localparam [5:0]  G_PCM_SH = 28;
localparam [17:0] G_LS_K   = 139009;   // G_LS
localparam [5:0]  G_LS_SH  = 28;
localparam [17:0] K_VR2_K  = 235930;   // K_VR2
localparam [5:0]  K_VR2_SH = 18;

// Internal registers
reg signed [35:0] acc_reg;
reg signed [31:0] vm_reg;
reg signed [31:0] vh_reg;
reg signed [31:0] vo_reg;
reg signed [31:0] hs_reg;
reg signed [31:0] yh_reg;
reg signed [31:0] ls_reg;
reg signed [31:0] n_reg;
reg signed [15:0] pcm_reg;
reg              pcm_stb_reg;
reg [1:0]        ph_reg;

wire signed [35:0] s = acc_reg + {{4{v_stomp[31]}}, v_stomp}
                     + {{4{v_jump[31]}}, v_jump}
                     + {{4{v_walk[31]}}, v_walk};

/* verilator lint_off UNUSEDSIGNAL */
function automatic signed [31:0] mul;
    input signed [35:0] x;
    input [17:0] K;
    input [5:0]  SH;
    reg signed [55:0] prod;
    reg signed [55:0] sh;
    begin
        prod = x * $signed({1'b0, K});
        sh = prod >>> SH;
        mul = sh[31:0];
    end
endfunction
/* verilator lint_on UNUSEDSIGNAL */

function automatic signed [31:0] rc_step;
    input signed [31:0] v;
    input signed [31:0] t;
    input [17:0] K;
    input [5:0]  SH;
    reg signed [32:0] diff;
    reg signed [35:0] diff36;
    reg signed [31:0] mult;
    begin
        diff   = t - v;
        diff36 = {{3{diff[32]}}, diff[32:0]};
        mult   = mul(diff36, K, SH);
        rc_step = v + mult;
    end
endfunction

// VIN calculation
wire signed [32:0] prod1 = ($signed({dac_y, 12'b0}) + $signed({{2{dac_y[19]}}, dac_y, 10'b0}));
wire signed [35:0] prod1_36 = {{3{prod1[32]}}, prod1};
wire signed [31:0] prod2 = mul(prod1_36, K_VR2_K, K_VR2_SH);
wire signed [35:0] vin = (s >>> 2) + $signed({{4{prod2[31]}}, prod2});

// Pre-computed signals
wire signed [31:0] a = vm_reg - vh_reg;
wire signed [31:0] vo_next = rc_step(vo_reg, a, K_O_K, K_O_SH);
wire signed [31:0] d_32 = vo_next - a - hs_reg;
wire signed [35:0] d_36 = {{4{d_32[31]}}, d_32};
wire signed [31:0] hs_next = hs_reg + mul(d_36, K_HS_K, K_HS_SH);
wire signed [31:0] yh_next = hs_reg + mul(d_36, C_HS_K, C_HS_SH);
wire signed [31:0] vm_next = rc_step(vm_reg, n_reg, K_F_K, K_F_SH);
wire signed [31:0] vh_next = rc_step(vh_reg, vm_next, K_A_K, K_A_SH);
wire signed [31:0] ls_next = rc_step(ls_reg, yh_reg, K_LS_K, K_LS_SH);
wire signed [31:0] pcm_val = mul({{4{yh_reg[31]}}, yh_reg}, G_PCM_K, G_PCM_SH) - mul({{4{ls_next[31]}}, ls_next}, G_LS_K, G_LS_SH);

assign vm  = vm_reg;
assign vh  = vh_reg;
assign vo  = vo_reg;
assign hs  = hs_reg;
assign yh  = yh_reg;
assign ls  = ls_reg;
assign pcm = pcm_reg;
assign pcm_stb = pcm_stb_reg;

always @(posedge clk) begin
    if (reset) begin
        acc_reg      <= 36'd0;
        vm_reg       <= 32'd0;
        vh_reg       <= 32'd0;
        vo_reg       <= 32'd0;
        hs_reg       <= 32'd0;
        yh_reg       <= 32'd0;
        ls_reg       <= 32'd0;
        n_reg        <= 32'd0;
        pcm_reg      <= 16'd0;
        pcm_stb_reg  <= 1'b0;
        ph_reg       <= 2'd0;
    end else begin
        pcm_stb_reg <= 1'b0;
        if (ce_au) begin
            if (!ce && ph_reg == 2'd0) begin
                acc_reg <= s;
            end else if (ce && ph_reg == 2'd0) begin
                n_reg <= mul(vin, K_NODE_K, K_NODE_SH);
                acc_reg <= 36'd0;
                ph_reg <= 2'd1;
            end else if (!ce && ph_reg == 2'd1) begin
                vm_reg <= vm_next;
                vh_reg <= vh_next;
                acc_reg <= s;
                ph_reg <= 2'd2;
            end else if (!ce && ph_reg == 2'd2) begin
                vo_reg <= vo_next;
                hs_reg <= hs_next;
                yh_reg <= yh_next;
                acc_reg <= s;
                ph_reg <= 2'd3;
            end else if (!ce && ph_reg == 2'd3) begin
                ls_reg <= ls_next;
                if (pcm_val > 32767)
                    pcm_reg <= 16'sh7fff;
                else if (pcm_val < -32768)
                    pcm_reg <= 16'sh8000;
                else
                    pcm_reg <= pcm_val[15:0];
                pcm_stb_reg <= 1'b1;
                acc_reg <= s;
                ph_reg <= 2'd0;
            end
        end
    end
end

endmodule
`default_nettype wire
