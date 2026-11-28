// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_inputs.v -- Donkey Kong input bytes IN0, IN1, IN2, DSW0, combinational.
`default_nettype none
module dk_inputs (
    input  wire       p1_right,
    input  wire       p1_left,
    input  wire       p1_up,
    input  wire       p1_down,
    input  wire       p1_jump,
    input  wire       p2_right,
    input  wire       p2_left,
    input  wire       p2_up,
    input  wire       p2_down,
    input  wire       p2_jump,
    input  wire       start1,
    input  wire       start2,
    input  wire       coin,
    input  wire       service,
    input  wire       in2_b6,
    input  wire [7:0] dsw,
    output wire [7:0] in0,
    output wire [7:0] in1,
    output wire [7:0] in2,
    output wire [7:0] dsw0
);
    // in0: bits 7:5 = 0, bit4 = p1_jump, bit3 = p1_down, bit2 = p1_up, bit1 = p1_left, bit0 = p1_right
    assign in0 = {3'b000, p1_jump, p1_down, p1_up, p1_left, p1_right};

    // in1: bits 7:5 = 0, bit4 = p2_jump, bit3 = p2_down, bit2 = p2_up, bit1 = p2_left, bit0 = p2_right
    assign in1 = {3'b000, p2_jump, p2_down, p2_up, p2_left, p2_right};

    // in2: bit7 = coin | service, bit6 = in2_b6, bits5:4 = 0, bit3 = start2, bit2 = start1, bits1:0 = 0
    assign in2 = {(coin | service), in2_b6, 2'b00, start2, start1, 2'b00};

    // dsw0: pass through dsw
    assign dsw0 = dsw;
endmodule
`default_nettype wire
