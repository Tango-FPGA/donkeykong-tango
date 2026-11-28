// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_dac.v -- the 8035 DAC path of the TKG4 CPU sheet: DAC-08 level, Q7/R20/C32 decay, Sallen-Key low-pass.
//
// P1 (the DAC code, 0..255 = 0..5 V) times an envelope: 1 while P2.7 = 1; while P2.7 = 0 Q7 discharges C32 10 uF
// through R20 10k and the envelope falls as e^(-t / 0.1 s).  Then the unity-gain Sallen-Key low-pass, R 5.6k/5.6k,
// C 22 nF/10 nF (f0 = 1916 Hz, Q = 0.74).  Computed once per `ce` (48 kHz), bit-exact to
// tools/dk_snd_dac_model.py, which derives the constants below (bilinear transform with f0 prewarp, Q2.16):
//     env <- p27 ? 2^20 - 1 : env * KDEC >> 20
//     x    = code * env >> 12                                   (0..65279)
//     y    = (B0 x + B1 x' + B2 x'' - A1 y' - A2 y'') >>> 16     (floor; unity DC gain)
// `y` is signed: the step response overshoots to about 69,000 and rings below 0 after a fall.
`default_nettype none
module dk_snd_dac (
    input  wire               clk,
    input  wire               reset,     // synchronous, active high
    input  wire               ce,        // one pulse per output sample (48 kHz)
    input  wire        [7:0]  code,      // 8035 P1
    input  wire               p27,       // 8035 P2.7, 1 = full level, 0 = decay
    output wire signed [19:0] y          // updated on the second clock after ce
);
    localparam [19:0]        ENV1 = 20'hFFFFF;
    localparam [19:0]        KDEC = 20'd1048358;
    localparam signed [17:0] B0 = 18'sd878;
    localparam signed [17:0] B1 = 18'sd1756;
    localparam signed [17:0] B2 = 18'sd878;
    localparam signed [18:0] A1 = -19'sd108770;
    localparam signed [17:0] A2 = 18'sd46746;

    reg  [19:0]        env = ENV1;
    reg  [7:0]         code_q = 8'd0;
    reg  [16:0]        x = 17'd0;
    reg  [16:0]        x1 = 17'd0, x2 = 17'd0;
    reg  signed [19:0] y0 = 20'sd0, y1 = 20'sd0, y2 = 20'sd0;
    reg  [1:0]         st = 2'd0;               // st[0]: envelope done, st[1]: x done

    wire [39:0] env_dec = env * KDEC;
    wire [27:0] cx      = code_q * env;
    wire signed [42:0] acc = B0 * $signed({1'b0, x}) + B1 * $signed({1'b0, x1}) + B2 * $signed({1'b0, x2})
                           - A1 * y1 - A2 * y2;

    always @(posedge clk) begin
        if (reset) begin
            env <= ENV1;
            code_q <= 8'd0;
            x <= 17'd0; x1 <= 17'd0; x2 <= 17'd0;
            y0 <= 20'sd0; y1 <= 20'sd0; y2 <= 20'sd0;
            st <= 2'd0;
        end else begin
            st <= {st[0], ce};
            if (ce) begin
                env    <= p27 ? ENV1 : env_dec[39:20];
                code_q <= code;
            end
            if (st[0])
                x <= {1'b0, cx[27:12]};                 // code * env >> 12
            if (st[1]) begin
                y0 <= acc[35:16];
                x2 <= x1; x1 <= x;
                y2 <= y1; y1 <= acc[35:16];
            end
        end
    end
    assign y = y0;
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_ok = &{1'b0, env_dec[19:0], cx[11:0], acc[42:36], acc[15:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
`default_nettype wire
