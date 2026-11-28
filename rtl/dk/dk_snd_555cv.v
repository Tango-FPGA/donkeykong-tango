// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_555cv.v -- the 555 VCO of one 556 half: its timing capacitor charged and discharged between the thresholds its CV sets (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_555cv #(
    parameter [17:0] K_CH = 18'd200842,
    parameter [5:0] SH_CH = 6'd27,
    parameter [17:0] K_DIS = 18'd137435,
    parameter [5:0] SH_DIS = 6'd25,
    parameter signed [31:0] VOH = 32'sd301989888
) (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire signed [31:0] cv,
    output wire signed [31:0] vc,
    output wire q,
    output wire signed [31:0] vo
);
// Local constants
localparam signed [31:0] V5 = 32'sd335544320;

// Registers
reg signed [31:0] vc_reg = 32'sd0;
reg q_reg = 1'b1;

// Combinational logic
wire next_q_wire;
assign next_q_wire = q_reg ?
    ((vc_reg >= cv) ? 1'b0 : 1'b1) :
    ((vc_reg <= (cv >>> 1)) ? 1'b1 : 1'b0);

wire signed [31:0] target;
assign target = next_q_wire ? V5 : 32'sd0;

wire signed [32:0] diff;
assign diff = target - vc_reg;

wire [17:0] K_wire;
assign K_wire = next_q_wire ? K_CH : K_DIS;

wire [5:0] SH_wire;
assign SH_wire = next_q_wire ? SH_CH : SH_DIS;

wire signed [52:0] product;
assign product = diff * $signed({1'b0, K_wire});

wire signed [52:0] shift_r;
assign shift_r = product >>> SH_wire;

/* verilator lint_off UNUSED */
wire signed [52:0] sum;
assign sum = $signed({21'b0, vc_reg}) + shift_r;
wire signed [31:0] new_v;
assign new_v = sum[31:0];
/* verilator lint_on UNUSED */

// Register updates
always @(posedge clk) begin
    if (reset) begin
        vc_reg <= 32'sd0;
        q_reg <= 1'b1;
    end else if (ce_au) begin
        vc_reg <= new_v;
        q_reg <= next_q_wire;
    end
end

// Output assignments
assign vc = vc_reg;
assign q  = q_reg;
assign vo = q_reg ? VOH : 32'sd0;

endmodule
`default_nettype wire
