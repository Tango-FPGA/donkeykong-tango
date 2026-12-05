// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_starnz.v -- the Radar Scope star-enable noise (STAREN), the Tr10 noise source and its squaring stages as a random telegraph: a fair coin drawn every 2^DIVW clocks from a 23-bit LFSR (reference model: tools/dk_rs_starnz.py).
`default_nettype none
module dk_rs_starnz #(parameter integer DIVW = 8  // 4..12: one draw every 2^DIVW clocks
) (
    input  wire clk,
    input  wire reset,                      // synchronous, active high
    output wire staren                      // STAREN (s[0])
);

    // Register holding the current counter value.
    // DIVW bits, resets to zero.
    reg [DIVW-1:0] div;

    // 23-bit linear-feedback shift register.
    // Resets to 23'h000001.
    reg [22:0] s;

    // Main synchronous logic.
    always @(posedge clk) begin
        if (reset) begin
            div <= 0;
            s   <= 23'h000001;
        end else begin
            // Increment counter.
            div <= div + 1;
            // Update the LFSR only when the old counter value is all ones.
            if (div == {DIVW{1'b1}}) begin
                s <= {s[21:0], s[22] ^ s[17]};
            end else begin
                s <= s;
            end
        end
    end

    // Output the least-significant bit of the LFSR.
    assign staren = s[0];

endmodule
`default_nettype wire
