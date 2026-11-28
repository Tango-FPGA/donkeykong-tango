// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_dma_latch.v -- Donkey Kong DMA byte latch, LS373 2N and its gates.
`default_nettype none
module dk_dma_latch (
    input  wire       clk,
    input  wire       reset,
    input  wire [7:0] d,
    input  wire [1:0] dack_n,
    input  wire       memr_n,
    input  wire       memw_n,
    output wire [7:0] q,
    output wire       oe
);

    // Derived signals
    wire dma_n = dack_n[0] & dack_n[1];
    wire g      = ~ (dma_n | memw_n);
    assign oe   = ~ (dma_n | memr_n);

    // Latch register
    reg [7:0] q_reg = 8'h00; // power-up value
    always @(posedge clk) begin
        if (reset)
            q_reg <= 8'h00;
        else if (g)
            q_reg <= d;
    end
    assign q = q_reg;

endmodule
`default_nettype wire
