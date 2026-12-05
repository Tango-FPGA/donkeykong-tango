// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_noise.v -- the Radar Scope explosion noise source: LS164 shift registers with LS86 feedback, clocked by 2VF, and the LS161 counter cleared by SOUND6 (TRS2-03-SOU; reference model: tools/dk_rs_snd_noise.py).
`default_nettype none
module dk_rs_snd_noise (
    input  wire clk,
    input  wire reset,
    input  wire vf2,
    input  wire sou6,
    output wire [23:0] sr,
    output wire [3:0] cnt,
    output wire qb,
    output wire qc
);
    // internal state registers
    reg [23:0] sr_reg;
    reg [3:0] cnt_reg;
    reg vf2_q;

    // output connections
    assign sr  = sr_reg;
    assign cnt = cnt_reg;
    assign qb  = cnt_reg[1];
    assign qc  = cnt_reg[2];

    // combinational signals for state transitions
    wire shift   = vf2 && !vf2_q;
    wire f0      = sr_reg[10] ^ sr_reg[23];
    wire [23:0] new_sr = {sr_reg[22:0], ~f0};
    wire f0n     = new_sr[10] ^ new_sr[23];
    wire [3:0] candidate = (shift && (f0 == 1'b0) && (f0n == 1'b1)) ? (cnt_reg + 4'd1) : cnt_reg;

    always @(posedge clk) begin
        if (reset) begin
            sr_reg <= 24'd0;
            cnt_reg <= 4'd0;
            vf2_q <= 1'b0;
        end else begin
            sr_reg <= shift ? new_sr : sr_reg;
            cnt_reg <= sou6 ? candidate : 4'd0;
            vf2_q <= vf2;
        end
    end
endmodule
`default_nettype wire
