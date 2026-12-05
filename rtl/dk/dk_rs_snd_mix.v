// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_snd_mix.v -- the Radar Scope resistor mixer (laser, two explosions, SOUND7, the DAC path) and the Tr9 amplifier stage to 48 kHz PCM (TRS2-03-SOU; constants: tools/dk_rs_snd_mix.py).
`default_nettype none
module dk_rs_snd_mix (
    input  wire clk,
    input  wire reset,
    input  wire ce_au,
    input  wire ce,
    input  wire signed [31:0] v_laser,
    input  wire signed [31:0] v_ex1,
    input  wire signed [31:0] v_ex2,
    input  wire signed [31:0] v_s7,
    input  wire signed [19:0] dac_y,
    output wire signed [15:0] pcm,
    output wire pcm_stb,
    output wire signed [31:0] vm,
    output wire signed [31:0] vh,
    output wire signed [31:0] vo,
    output wire signed [31:0] hs,
    output wire signed [31:0] yh,
    output wire signed [31:0] ls,
    output wire signed [31:0] n
);
    reg signed [35:0] acc;
    reg signed [31:0] vm_r, vh_r, vo_r, hs_r, yh_r, ls_r, n_r;
    reg signed [15:0] pcm_r;
    reg               stb_r;
    reg        [1:0]  ph;
    reg               busy, ce_q;
    reg        [3:0]  cyc;                       // cycle number of the update (edge 0 = the ce_au edge)
    reg signed [31:0] vl_q, ve1_q, ve2_q, vs7_q;
    reg signed [19:0] dac_q;
    reg signed [35:0] s_t, t1, dd_t, mp_t, t2;   // s, the cycle-7 result, d, mul(yh, G_PCM), the cycle-11 result
    wire signed [35:0] y;                        // dk_rs_mulk result: the product issued three cycles earlier

    wire signed [35:0] vmx = {{4{vm_r[31]}}, vm_r};
    wire signed [35:0] vhx = {{4{vh_r[31]}}, vh_r};
    wire signed [35:0] vox = {{4{vo_r[31]}}, vo_r};
    wire signed [35:0] hsx = {{4{hs_r[31]}}, hs_r};
    wire signed [35:0] yhx = {{4{yh_r[31]}}, yh_r};
    wire signed [35:0] lsx = {{4{ls_r[31]}}, ls_r};
    wire signed [35:0] nx  = {{4{n_r[31]}}, n_r};
    wire signed [35:0] dac = {{16{dac_q[19]}}, dac_q};
    wire signed [35:0] dv  = (dac <<< 12) + (dac <<< 10);          // dac_y x 5120
    wire signed [35:0] a   = vmx - vhx;
    wire signed [35:0] von = vox + y;                              // cycle 7, rule 4
    wire signed [35:0] pp  = mp_t - y;                             // cycle 11, rule 5
    wire signed [35:0] ppl = (pp > 36'sd32767) ? 36'sd32767 : (pp < -36'sd32768) ? -36'sd32768 : pp;
    wire               r2  = ce_q;
    wire               r3  = !ce_q && (ph == 2'd1);
    wire               r4  = !ce_q && (ph == 2'd2);
    wire               r5  = !ce_q && (ph == 2'd3);

    // the one multiplier: W1-W4 (cycles 0-3), then MD / MA / MO / ML (4), MP (5), MH / MG (8), MC (9)
    wire signed [35:0] x4  = r2 ? dv : r3 ? nx - vhx : r4 ? a - vox : yhx - lsx;
    wire        [17:0] k4  = r2 ? 18'd175495 : r3 ? 18'd223673 : r4 ? 18'd169413 : 18'd174774;
    wire        [5:0]  s4  = r2 ? 6'd22 : r3 ? 6'd30 : r4 ? 6'd28 : 6'd24;
    wire signed [35:0] mx  = (cyc == 4'd0) ? {{4{vl_q[31]}}, vl_q} : (cyc == 4'd1) ? {{4{ve1_q[31]}}, ve1_q} :
                             (cyc == 4'd2) ? {{4{ve2_q[31]}}, ve2_q} : (cyc == 4'd3) ? {{4{vs7_q[31]}}, vs7_q} :
                             (cyc == 4'd4) ? x4 : (cyc == 4'd5) ? yhx : r4 ? dd_t : t1;
    wire        [17:0] mk  = (cyc == 4'd0) ? 18'd240425 : (cyc == 4'd1) ? 18'd230046 : (cyc == 4'd2) ? 18'd134543 :
                             (cyc == 4'd3) ? 18'd252042 : (cyc == 4'd4) ? k4 : (cyc == 4'd5) ? 18'd156287 :
                             r4 ? ((cyc == 4'd8) ? 18'd208505 : 18'd132394) : 18'd187544;
    wire        [5:0]  ms  = (cyc == 4'd0) ? 6'd21 : (cyc == 4'd1) ? 6'd21 : (cyc == 4'd2) ? 6'd20 : (cyc == 4'd3) ? 6'd21 :
                             (cyc == 4'd4) ? s4 : (cyc == 4'd5) ? 6'd28 : r4 ? ((cyc == 4'd8) ? 6'd21 : 6'd19) : 6'd29;
    dk_rs_mulk u_mul (.clk(clk), .x(mx), .k(mk), .sh(ms), .y(y));

    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0; cyc <= 4'd0; ce_q <= 1'b0; ph <= 2'd0; acc <= 36'sd0; stb_r <= 1'b0; pcm_r <= 16'sd0;
            vm_r <= 32'sd0; vh_r <= 32'sd0; vo_r <= 32'sd0; hs_r <= 32'sd0; yh_r <= 32'sd0; ls_r <= 32'sd0;
            n_r <= 32'sd0; vl_q <= 32'sd0; ve1_q <= 32'sd0; ve2_q <= 32'sd0; vs7_q <= 32'sd0; dac_q <= 20'sd0;
            s_t <= 36'sd0; t1 <= 36'sd0; dd_t <= 36'sd0; mp_t <= 36'sd0; t2 <= 36'sd0;
        end else begin
            stb_r <= 1'b0;
            if (ce_au) begin
                busy <= 1'b1; cyc <= 4'd0; ce_q <= ce;
                vl_q <= v_laser; ve1_q <= v_ex1; ve2_q <= v_ex2; vs7_q <= v_s7; dac_q <= dac_y;
            end else if (busy) begin
                cyc <= cyc + 4'd1;
                if (cyc == 4'd3) s_t <= acc + y;                   // s = acc + W1 + W2 + W3 + W4
                if (cyc == 4'd4 || cyc == 4'd5 || cyc == 4'd6) s_t <= s_t + y;
                if (cyc == 4'd7) begin                             // MD / MA / MO / ML
                    t1 <= r2 ? (s_t >>> 2) + y : r4 ? von : r5 ? lsx + y : vhx + y;
                    dd_t <= (von - a) - hsx;
                end
                if (cyc == 4'd8) mp_t <= y;                        // MP
                if (cyc == 4'd11) t2 <= r4 ? hsx + y : ppl;         // MH -> hs', or the limited MP - MG
                if (cyc == 4'd12) begin                            // edge 13: commit
                    busy <= 1'b0;
                    acc <= r2 ? 36'sd0 : s_t;
                    ph  <= r2 ? 2'd1 : r3 ? 2'd2 : r4 ? 2'd3 : 2'd0;
                    if (r2) n_r <= t1[31:0];
                    if (r3) begin vm_r <= n_r; vh_r <= t1[31:0]; end
                    if (r4) begin vo_r <= t1[31:0]; hs_r <= t2[31:0]; yh_r <= hsx[31:0] + y[31:0]; end
                    if (r5) begin ls_r <= t1[31:0]; pcm_r <= t2[15:0]; stb_r <= 1'b1; end
                end
            end
        end
    end
    assign pcm = pcm_r;
    assign pcm_stb = stb_r;
    assign vm = vm_r;
    assign vh = vh_r;
    assign vo = vo_r;
    assign hs = hs_r;
    assign yh = yh_r;
    assign ls = ls_r;
    assign n = n_r;
    wire unused = &{1'b0, von[35:32], t1[35:32], t2[35:32], y[35:32]};
endmodule
`default_nettype wire
