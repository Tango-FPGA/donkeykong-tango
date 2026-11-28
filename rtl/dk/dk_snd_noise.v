// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_noise.v -- the stomp noise source: LS164 shift registers with LS86 feedback, clocked by 2VF, and the LS161 counter (TKG4-13 CPU sheet, page 3; constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_noise (
    input  wire clk,
    input  wire reset,
    input  wire vf2,
    output wire [23:0] sr,
    output wire [3:0] cnt,
    output wire noise
);
    // Internal registers
    reg [23:0] sr_reg;
    reg [3:0]  cnt_reg;
    reg        vf2_q;

    // Continuous assignments to module outputs
    assign sr   = sr_reg;
    assign cnt  = cnt_reg;
    assign noise = cnt_reg[2];

    // Compute combinational signals based on current register values
    wire f0   = sr_reg[10] ^ sr_reg[23];
    wire [23:0] new_sr = {sr_reg[22:0], ~f0};
    wire f0n = new_sr[10] ^ new_sr[23];

    always @(posedge clk) begin
        if (reset) begin
            sr_reg <= 24'd0;
            cnt_reg <= 4'd0;
            vf2_q <= 1'b0;
        end else begin
            vf2_q <= vf2; // sample vf2 for edge detection
            if (vf2 && !vf2_q) begin // rising edge of 2VF
                sr_reg <= new_sr;
                if (~f0 && f0n) cnt_reg <= cnt_reg + 1; // counter increments on specified condition
            end
        end
    end
endmodule
`default_nettype wire
