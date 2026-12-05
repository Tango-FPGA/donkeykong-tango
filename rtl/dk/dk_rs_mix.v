// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_mix.v -- the Radar Scope pixel select: where the colour PROMs are off (pen 00), a star dot, a radar dot in the grid colour or the blue background level, else the PROM colour, as a 10-bit pen for dk_rs_colour_dac (reference model: tools/dk_rs_mix.py).
`default_nettype none
module dk_rs_mix (
    input  wire       clk,
    input  wire       reset,        // synchronous, active high
    input  wire       ce,           // dk_top out_edge
    input  wire       pen_off,      // dk_colour pen_off
    input  wire [7:0] code,         // {dk_colour r, g, b}
    input  wire       radar_n,      // dk_rs_radar
    input  wire       star_n,       // dk_rs_radar
    input  wire       staren,       // dk_rs_starnz
    input  wire       grid_sig,     // dk_rs_grid
    input  wire [2:0] aref,         // the 7C80 latch
    input  wire [7:0] blue_level,   // dk_rs_bg
    output reg  [9:0] pen           // the pen for dk_rs_colour_dac
);

always @(posedge clk) begin
    if (reset) begin
        pen <= 10'd0;
    end else if (ce) begin
        if (!pen_off) begin
            pen <= {2'b00, code};
        end else if (!star_n && staren) begin
            pen <= 10'd520;
        end else if (!radar_n && grid_sig) begin
            pen <= {7'b1000000, aref};
        end else begin
            pen <= {2'b01, blue_level};
        end
    end
    // When ce == 0, pen retains its value (no assignment)
end

endmodule
`default_nettype wire
