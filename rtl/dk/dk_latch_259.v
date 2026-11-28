// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_latch_259.v -- 74LS259 8-bit addressable latch, clocked.
`default_nettype none
module dk_latch_259 (
    input  wire       clk,
    input  wire       clr,
    input  wire       we,
    input  wire [2:0] addr,
    input  wire       d,
    output wire [7:0] q
);
    // Internal register to hold the latch value, power-up to 0.
    reg [7:0] q_reg = 8'd0;
    // Drive the output from the internal register.
    assign q = q_reg;

    always @ (posedge clk) begin
        if (clr) begin
            if (we) begin
                // 8-line demultiplexer: set targeted bit, others zero.
                q_reg <= (d ? (8'b1 << addr) : 8'b0);
            end else begin
                // clear all bits.
                q_reg <= 8'b0;
            end
        end else begin
            if (we) begin
                // addressable latch: set or clear the targeted bit, others unchanged.
                q_reg <= (q_reg & ~(8'b1 << addr)) | (d ? (8'b1 << addr) : 8'b0);
            end
            // else memory: hold, no action.
        end
    end
endmodule
`default_nettype wire
