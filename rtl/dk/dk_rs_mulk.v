// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_mulk.v -- the shared coefficient multiplier of the arithmetic Radar Scope leaves (reference model:
// tools/dk_rs_mulk.py): y = low 36 bits of floor(x * k / 2^sh) on the full 36 x 19 signed product.  Three-stage pipeline: the
// operands of cycle n give y in cycle n + 3, and a new product can start every clock.  One MULT27X36 (the operands
// are 36 x 19 signed, inside 27 x 36); the shifter is logic.  No reset and no initial values: the pipeline flushes in
// three clocks and the callers read y only for products they issued.
`default_nettype none
module dk_rs_mulk (
    input  wire               clk,
    input  wire signed [35:0] x,     // operand, sign-extended by the caller
    input  wire        [17:0] k,     // unsigned coefficient
    input  wire        [5:0]  sh,    // right shift, 0..63
    output reg  signed [35:0] y      // low 36 bits of floor(x * k / 2^sh)
);
    reg signed [35:0] xr;
    reg signed [18:0] kr;
    reg        [5:0]  sh1, sh2;
    reg signed [54:0] pr;            // the full 36 x 19 signed product
    wire signed [54:0] ps = pr >>> sh2;
    always @(posedge clk) begin
        xr  <= x;
        kr  <= $signed({1'b0, k});
        sh1 <= sh;
        pr  <= xr * kr;
        sh2 <= sh1;
        y   <= ps[35:0];
    end
    wire unused = &{1'b0, ps[54:36]};
endmodule
`default_nettype wire
