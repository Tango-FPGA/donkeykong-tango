// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_ce_frac.v -- fractional clock enable: ce is high for exactly NUM of every DEN clocks of clk, spread as evenly
// as a first-order accumulator spreads them.  Default: the 8035 sound CPU's own 6.000 MHz crystal (MAME
// dkong.h, XTAL(6'000'000)) from the 24.576 MHz system clock, NUM / DEN = 125 / 512 (exact against the nominal
// 24.576 MHz).  On the board that crystal is free-running against the 61.44 MHz one; here it is locked to it.
// Copied from galaxian-tango rtl/gx/gx_ce_frac.v (the same authors).
module dk_ce_frac #(
    parameter integer W = 10,
    parameter [W-1:0] NUM = 10'd125,
    parameter [W-1:0] DEN = 10'd512
) (
    input  wire clk,
    input  wire reset,
    output reg  ce
);
    reg [W-1:0] acc;

    // initial values for simulation
    initial begin
        acc = 0;
        ce  = 0;
    end

    always @(posedge clk) begin
        if (reset) begin
            acc <= 0;
            ce  <= 0;
        end else begin
            reg [W:0] sum;
            sum = {1'b0, acc} + {1'b0, NUM};
            if (sum >= {1'b0, DEN}) begin
                acc <= sum[W-1:0] - DEN;      // sum - DEN < DEN, so it fits in W bits
                ce  <= 1'b1;
            end else begin
                acc <= sum[W-1:0];
                ce  <= 1'b0;
            end
        end
    end

endmodule
