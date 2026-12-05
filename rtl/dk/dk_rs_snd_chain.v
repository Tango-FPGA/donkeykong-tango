// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_chain.v -- the Radar Scope sound section of TRS2-03-SOU after the 8035: the noise source with its SOUND6
// clear, the laser, the two explosions, the SOUND7 buzzer, the DAC path and the five-input resistor mixer / Tr9
// stage, giving 48 kHz PCM.  Each leaf's header describes it; tools/dk_rs_snd_chain.py --chain is the bit-exact
// reference of this module (one line per ce_au edge).
//
// Clock enables as dk_snd_chain: one 9-bit counter on clk.  ce_au = 1 on one clock in 128 (192 kHz: every leaf but
// dk_rs_snd_noise), ce48 = 1 on one clock in 512 (48 kHz: dk_snd_dac and dk_rs_snd_mix's output step).  Both are
// registered compares of the same counter, so every ce48 clock is also a ce_au clock, as dk_rs_snd_mix requires.
//
//   vf2 -> dk_rs_snd_noise (sou6 = trig[3]) -qb-> dk_rs_snd_expl #E1 (lat = trig[1]) --> v_ex1 ---+
//                                           -qc-> dk_rs_snd_expl #E2 (lat = trig[2]) --> v_ex2 ---+
//          dk_rs_snd_laser (lat = trig[0], en = trig[3]) ------------------------------> v_laser -+-> dk_rs_snd_mix
//          dk_rs_snd_s7 (en = trig[4]) --------------------------------------------------> v_s7 ----+   -> pcm
//   p1, p27 -> dk_snd_dac (ce48) ----------------------------------------------------------> dac_y ---+
//
// trig = {SOUND7, SOUND6, SOUND2, SOUND1, SOUND0} = 6H {Q7, Q6, Q2, Q1, Q0}.  dk_rs_snd_mix reads dac_y at its ce48
// step, so each PCM sample carries the DAC sample of the previous ce48 step; pcm and pcm_stb change three ce_au edges
// (384 clocks) after each ce48 step.
`default_nettype none
module dk_rs_snd_chain (
    input  wire               clk,
    input  wire               reset,     // synchronous, active high: every leaf's reset values
    input  wire [7:0]         p1,        // 8035 P1, the DAC code
    input  wire               p27,       // 8035 P2.7: 1 = full level, 0 = DAC level decays
    input  wire [4:0]         trig,      // {SOUND7, SOUND6, SOUND2, SOUND1, SOUND0}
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
    wire        qb, qc;
    dk_rs_snd_noise u_noise (.clk(clk), .reset(reset), .vf2(vf2), .sou6(trig[3]), .sr(nz_sr), .cnt(nz_cnt), .qb(qb),
        .qc(qc));

    wire signed [31:0] v_laser, la_osc_vc, la_cv, la_a_vc, la_vc, la_vh;
    wire               la_osc_g, la_a_q;
    dk_rs_snd_laser u_laser (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[0]), .en(trig[3]), .vout(v_laser),
        .osc_vc(la_osc_vc), .osc_g(la_osc_g), .cv(la_cv), .a_vc(la_a_vc), .a_q(la_a_q), .vc(la_vc), .vh(la_vh));

    wire signed [31:0] v_ex1, e1_vt, e1_ve, e1_vf;
    wire               e1_on;
    dk_rs_snd_expl #(.K_EC(18'd162688), .SH_EC(6'd35), .K_ED(18'd223690), .SH_ED(6'd32), .K_ON(18'd144533),
                     .SH_ON(6'd22), .G_ON(18'd259566), .K_OFF(18'd190294), .G_E(18'd254036), .G_OUT(18'd177077),
                     .SH_GOUT(6'd19)) u_ex1 (
        .clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[1]), .noise(qb), .vout(v_ex1), .vt(e1_vt), .ve(e1_ve),
        .on(e1_on), .vf(e1_vf));

    wire signed [31:0] v_ex2, e2_vt, e2_ve, e2_vf;
    wire               e2_on;
    dk_rs_snd_expl u_ex2 (.clk(clk), .reset(reset), .ce_au(ce_au), .lat(trig[2]), .noise(qc), .vout(v_ex2),
        .vt(e2_vt), .ve(e2_ve), .on(e2_on), .vf(e2_vf));

    wire signed [31:0] v_s7, s7_fm_vc, s7_cv, s7_a_vc, s7_lfo_vc, s7_v45, s7_v44, s7_vh;
    wire               s7_fm_g, s7_a_q, s7_lfo_g;
    dk_rs_snd_s7 u_s7 (.clk(clk), .reset(reset), .ce_au(ce_au), .en(trig[4]), .vout(v_s7), .fm_vc(s7_fm_vc),
        .fm_g(s7_fm_g), .cv(s7_cv), .a_vc(s7_a_vc), .a_q(s7_a_q), .lfo_vc(s7_lfo_vc), .lfo_g(s7_lfo_g), .v45(s7_v45),
        .v44(s7_v44), .vh(s7_vh));

    wire signed [19:0] dac_y;
    dk_snd_dac u_dac (.clk(clk), .reset(reset), .ce(ce48), .code(p1), .p27(p27), .y(dac_y));

    wire signed [31:0] mx_vm, mx_vh, mx_vo, mx_hs, mx_yh, mx_ls, mx_n;
    dk_rs_snd_mix u_mix (.clk(clk), .reset(reset), .ce_au(ce_au), .ce(ce48), .v_laser(v_laser), .v_ex1(v_ex1),
        .v_ex2(v_ex2), .v_s7(v_s7), .dac_y(dac_y), .pcm(pcm), .pcm_stb(pcm_stb), .vm(mx_vm), .vh(mx_vh), .vo(mx_vo),
        .hs(mx_hs), .yh(mx_yh), .ls(mx_ls), .n(mx_n));

    // the leaves' bench taps
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_ok = &{1'b0, nz_sr, nz_cnt, la_osc_vc, la_cv, la_a_vc, la_vc, la_vh, la_osc_g, la_a_q, e1_vt, e1_ve,
                       e1_vf, e1_on, e2_vt, e2_ve, e2_vf, e2_on, s7_fm_vc, s7_cv, s7_a_vc, s7_lfo_vc, s7_v45, s7_v44,
                       s7_vh, s7_fm_g, s7_a_q, s7_lfo_g, mx_vm, mx_vh, mx_vo, mx_hs, mx_yh, mx_ls, mx_n};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
`default_nettype wire
