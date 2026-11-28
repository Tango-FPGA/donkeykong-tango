// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_hv.v -- Donkey Kong video timing and clock enables.
`default_nettype none
module dk_hv (
    input  wire       clk,
    input  wire       reset,
    input  wire       flip,
    output wire [9:0] h,
    output wire [7:0] v,
    output wire [7:0] vf,
    output wire       hblank,
    output wire       vblank,
    output wire       cblank_n,
    output wire       hsync,
    output wire       vsync,
    output wire       v_inc,
    output wire       vblank_rise,
    output wire       ce_12m,
    output wire       ce_6m,
    output wire       ce_cpu_p,
    output wire       ce_cpu_n
);
// internal registers
reg [10:0] c_reg = 11'd0;
reg [8:0]  v9_reg = 9'd0;
reg        hblank_reg = 1'b0;
reg        hsync_reg  = 1'b0;
reg        vblank_reg = 1'b0;
// combinational outputs
assign h          = c_reg[10:1];
assign v          = v9_reg[7:0];
assign vf         = v9_reg[7:0] ^ {8{flip}};
assign vsync      = (v9_reg >= 9'd504) && (v9_reg <= 9'd510);
assign cblank_n   = ~(hblank_reg | vblank_reg);
assign v_inc      = (c_reg == 11'd1151);
assign vblank_rise= v_inc & (v9_reg == 9'd239);
assign ce_12m     = ~c_reg[0];
assign ce_6m      = c_reg[0] & ~c_reg[1];
assign ce_cpu_p   = (c_reg[2:0] == 3'b110);
assign ce_cpu_n   = (c_reg[2:0] == 3'b010);
assign hblank = hblank_reg;
assign hsync  = hsync_reg;
assign vblank = vblank_reg;
// clocked logic
always @(posedge clk) begin
    if (reset) begin
        c_reg      <= 11'd0;
        hblank_reg <= 1'b0;
        hsync_reg  <= 1'b0;
        vblank_reg <= 1'b0;
        v9_reg     <= 9'd0;
    end else begin
        // counter c
        if (c_reg == 11'd1535) c_reg <= 11'd0;
        else c_reg <= c_reg + 11'd1;
        // hblank and hsync based on old c_reg[10:1]
        if (c_reg[10:1] == 10'd513) hblank_reg <= 1'b1;
        else if (c_reg[10:1] == 10'd0) hblank_reg <= 1'b0;
        if (c_reg[10:1] == 10'd575) hsync_reg <= 1'b1;
        else if (c_reg[10:1] == 10'd639) hsync_reg <= 1'b0;
        // v9 and vblank updates when v_inc (c_reg == 1151)
        if (c_reg == 11'd1151) begin
            if (v9_reg == 9'd255) v9_reg <= 9'd504;
            else v9_reg <= v9_reg + 9'd1;
            if (v9_reg == 9'd239) vblank_reg <= 1'b1;
            else if (v9_reg == 9'd15) vblank_reg <= 1'b0;
        end
    end
end
endmodule
`default_nettype wire
