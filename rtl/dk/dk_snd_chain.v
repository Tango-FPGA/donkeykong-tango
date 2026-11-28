// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_chain.v -- the sound section of the TKG4-13 CPU sheet (page 3) after the 8035: the stomp noise source, the
// walk, jump and stomp circuits, the DAC path and the resistor mixer / Q3 amplifier, giving 48 kHz PCM.
// Each leaf's header describes it; tools/dk_snd_model.py --chain is the bit-exact reference of this module (one line
// per ce_au edge).
//
// Clock enables: one 9-bit counter on clk (24.576 MHz).  ce_au = 1 on one clock in 128 (192 kHz: every leaf but
// dk_snd_noise), ce48 = 1 on one clock in 512 (48 kHz: dk_snd_dac and dk_snd_mix's output step).  Both are registered
// compares of the same counter, so every ce48 clock is also a ce_au clock, as dk_snd_mix requires.
//
//   vf2 (2VF) -> dk_snd_noise -> noise -> dk_snd_stomp (lat = trig[2], 6H Q2) --> v_stomp -+
//                                         dk_snd_jump  (lat = trig[1], 6H Q1) --> v_jump  -+-> dk_snd_mix -> pcm
//                                         dk_snd_walk  (lat = trig[0], 6H Q0) --> v_walk  -+
//   p1, p27 (8035 P1, P2.7) -> dk_snd_dac (ce48) --------------------------------> dac_y -+
//
// dk_snd_mix reads dac_y at its ce48 step; dk_snd_dac's y changes two clocks after that step, so each PCM sample
// carries the DAC sample of the previous ce48 step (20.8 us).  dk_snd_mix ends in the 34 Hz output high-pass and the
// Q3 stage's two shelves, so pcm has no DC; pcm is 15 dB below MAME's output scale (x 45 / 8 restores it).  pcm is a
// register; dk_snd_mix spreads its output step over four ce_au edges, so pcm and pcm_stb change three ce_au edges
// (384 clocks) after each ce48 step.
`default_nettype none
module dk_snd_chain (
    input  wire               clk,
    input  wire               reset,     // synchronous, active high: every leaf's reset values
    input  wire [7:0]         p1,        // 8035 P1, the DAC code
    input  wire               p27,       // 8035 P2.7: 1 = full level, 0 = DAC level decays
    input  wire [2:0]         trig,      // 6H Q2..Q0: stomp, jump, walk
    input  wire               vf2,       // 2VF, the noise source's clock
    output wire signed [15:0] pcm,
    output wire               pcm_stb
);
    reg [8:0] div = 9'd0;
    reg       ce_au = 1'b0;
    reg       ce48 = 1'b0;
    always @(posedge clk) begin
        div   <= div + 9'd1;
        ce_au <= (div[6:0] == 7'd0);
        ce48  <= (div == 9'd0);
    end

    wire [23:0] nz_sr;
    wire [3:0]  nz_cnt;
    wire        noise;
    dk_snd_noise u_noise (.clk(clk), .reset(reset), .vf2(vf2), .sr(nz_sr), .cnt(nz_cnt), .noise(noise));

    wire signed [31:0] v_stomp, st_vt, st_ve, st_vf;
    wire               st_on;
    dk_snd_stomp u_stomp (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[2]), .noise(noise), .vout(v_stomp),
        .vt(st_vt), .ve(st_ve), .on(st_on), .vf(st_vf));

    wire signed [31:0] v_jump, jp_osc_vc, jp_cv, jp_a_vc, jp_vt, jp_ve, jp_vf;
    wire               jp_osc_g, jp_a_q, jp_on;
    dk_snd_jump u_jump (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[1]), .vout(v_jump), .osc_vc(jp_osc_vc),
        .osc_g(jp_osc_g), .cv(jp_cv), .a_vc(jp_a_vc), .a_q(jp_a_q), .vt(jp_vt), .ve(jp_ve), .on(jp_on), .vf(jp_vf));

    wire signed [31:0] v_walk, wk_osc_vc, wk_cv, wk_a_vc, wk_vc, wk_vh;
    wire               wk_osc_g, wk_a_q;
    dk_snd_walk u_walk (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[0]), .vout(v_walk), .osc_vc(wk_osc_vc),
        .osc_g(wk_osc_g), .cv(wk_cv), .a_vc(wk_a_vc), .a_q(wk_a_q), .vc(wk_vc), .vh(wk_vh));

    wire signed [19:0] dac_y;
    dk_snd_dac u_dac (.clk(clk), .reset(reset), .ce(ce48), .code(p1), .p27(p27), .y(dac_y));

    wire signed [31:0] mx_vm, mx_vh, mx_vo, mx_hs, mx_yh, mx_ls;
    dk_snd_mix u_mix (.clk(clk), .reset(reset), .ce_au(ce_au), .ce(ce48), .v_stomp(v_stomp), .v_jump(v_jump),
        .v_walk(v_walk), .dac_y(dac_y), .pcm(pcm), .pcm_stb(pcm_stb), .vm(mx_vm), .vh(mx_vh), .vo(mx_vo), .hs(mx_hs),
        .yh(mx_yh), .ls(mx_ls));

    // the leaves' bench taps
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_ok = &{1'b0, nz_sr, nz_cnt, st_vt, st_ve, st_vf, st_on, jp_osc_vc, jp_cv, jp_a_vc, jp_vt, jp_ve,
                       jp_vf, jp_osc_g, jp_a_q, jp_on, wk_osc_vc, wk_cv, wk_a_vc, wk_vc, wk_vh, wk_osc_g, wk_a_q,
                       mx_vm, mx_vh, mx_vo, mx_hs, mx_yh, mx_ls};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
`default_nettype wire
