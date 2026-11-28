#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_snd_model.py -- bit-exact reference for the Donkey Kong analog sound leaves and their constants.

The circuits are on the TKG4-13 CPU sheet, page 3 (sound section): the noise source (LS164 x3, LS86, LS161), the walk,
jump and stomp circuits (CD4049 oscillators, NE556 VCOs, trigger one-shots, envelopes, emitter followers) and the
resistor mixer.  Every constant below is computed here from the part values; nothing is typed in by hand.  Values the
sheet leaves open (device levels, the CD4049 transfer, Q3's gain and frequency response) take MAME 0.264's
(dkong_a.cpp dkong2b_discrete); see PARTS / DEVICE.

Fixed point (the RTL comments use the same words):
    ce_au      one clk in 128 of clk_sys (24.576 MHz): FS = 192,000 Hz.  The mixer also takes ce (48 kHz, every 4th).
    V32        signed 32 bits, volts * 2^26 (5 V = 335,544,320).
    (K, SH)    unsigned 18-bit K with 2^17 <= K < 2^18 and a shift SH: mul(x, (K, SH)) = floor(x * K / 2^SH).
               (1, 0) is exactly 1.
    RC step    v + mul(t - v, (K, SH)) with K / 2^SH = 1 - e^(-1 / (FS R C)); the difference t - v is 33 bits.
    "OLD"      the value a register holds before the clock edge.

Usage:
    tools/dk_snd_model.py [--examples]             print every constant (and the worked examples)
    tools/dk_snd_model.py --vectors <module> FILE  write the known-answer vectors of one module;
                                                   every line starts with '// ' 
    tools/dk_snd_model.py --list                   list the modules that have vectors
    tools/dk_snd_model.py --chain FILE [--stim STIM] [--ticks N] [--vf2-phase P] [--wav WAV]
                                                   rtl/dk/dk_snd_chain.v, one line per ce_au edge (tick) from reset:
                                                   the inputs applied before the edge and the values the edge reads
                                                   (FILE may be a fifo).  STIM: change
                                                   records 'tick p1(hex) p27 trig' (trig = 6H Q2..Q0, 0..7), ticks
                                                   ascending, the values holding until the next record; without it, a
                                                   generated game-like stimulus.  2VF is a square, 24 ticks per half
                                                   period (4 kHz), high from tick 24 - P.  WAV: the 48 kHz pcm.
"""
import math
import random
import sys

FS = 24.576e6 / 128          # ce_au rate
FS48 = 24.576e6 / 512        # ce rate (mixer output)
VS = 1 << 26                 # V32 scale


def V(x):
    return int(round(x * VS))


def coef(c, fs=None):
    """(K, SH) for 0 < c: K 18-bit with its MSB at bit 17.  c >= 1 only for exactly 1 -> (1, 0)."""
    if c == 1.0:
        return (1, 0)
    sh = 17 - math.floor(math.log2(c))
    k = int(round(c * 2 ** sh))
    while k >= 1 << 18:
        sh -= 1
        k = int(round(c * 2 ** sh))
    while k < 1 << 17:
        sh += 1
        k = int(round(c * 2 ** sh))
    return (k, sh)


def krc(rc, fs=FS):
    return coef(1.0 - math.exp(-1.0 / (fs * rc)))


def mul(x, ks):
    return (x * ks[0]) >> ks[1]


def step(v, t, ks):
    return v + mul(t - v, ks)


def par(*r):
    return 1.0 / sum(1.0 / x for x in r)


K = 1e3
u = 1e-6
n = 1e-9

# ---------------------------------------------------------------------------------------------------------- parts
# TKG4-13 CPU sheet page 3 part values (equal to MAME 0.264 dkong_a.cpp 92-166 where MAME has them).
PARTS = dict(
    # walk: 4049 osc R47 R48 C30; 556 unit 1 R42 R43 C28; CV R36 (pull-up) R45 R46 R44 C29; pulse R18 C25 R17 R35;
    # output C23 R16 C22 R15
    R47=4.3 * K, R48=43 * K, C30=10 * u, R42=47 * K, R43=27 * K, C28=33 * n,
    R36=1 * K, R45=10 * K, R46=12 * K, R44=1.2 * K, C29=3.3 * u,
    R18=4.7 * K, C25=3.3 * u, R17=10 * K, R35=1 * K, C23=4.7 * u, R16=5.6 * K, C22=0.047 * u, R15=5.6 * K,
    # jump: 4049 osc R38 R39 C26; 556 unit 2 R40 R41 C27; CV R32 (pull-up) R50 R51 R49 C24; trigger C18 R31;
    # envelope R30 R29 C17; follower Q4 R28 R27 C16 R26 R25
    R38=18 * K, R39=3.3e6, C26=3.3 * u, R40=47 * K, R41=27 * K, C27=47 * n,
    R32=10 * K, R50=10 * K, R51=10 * K, R49=1.2 * K, C24=10 * u,
    C18=1 * u, R31=10 * K, R30=100 * K, R29=10 * K, C17=4.7 * u,
    R28=4.7 * K, R27=150.0, C16=1 * u, R26=2 * K, R25=5.1 * K,
    # stomp: trigger R10 (pull-up) C21 R9; envelope R8 R7 C20; follower Q1 R6 R5 C19 R4 R3
    R10=10 * K, C21=1 * u, R9=10 * K, R8=100 * K, R7=10 * K, C20=3.3 * u,
    R6=4.7 * K, R5=750.0, C19=1 * u, R4=2 * K, R3=5.1 * K,
    # mixer: R2 (stomp) R24 (jump) R1 (DAC) R14 (walk), C159; C15 into Q3 (MAME's C12, same value)
    R_MIX=47 * K, C159=0.1 * u, C_AMP=1 * u,
)

# Device values the sheet leaves open: MAME 0.264 dkong_a.cpp / disc_wav.h.
DEVICE = dict(
    VCC=5.0,
    VOH555=5.0 - 0.5,        # dkong_555_vco_desc: DK_SUP_V - 0.5
    VNOISE=5.0,              # TRANSFORM3(NODE_13, NODE_12, 3, DK_SUP_V, "01>2*"): counter QC x 5 V
    VD=0.4,                  # DK_1N5553_V (1SS53 at 1 mA), D1..D8
    VBE_ON=0.6,              # TRANSFORM2(NODE_16, NODE_15, 0.6, "01>"): Q2 / Q5 on
    VCL=0.6,                 # RCDISC_MODULATED clamp of the trigger / walk pulse node (base-emitter / D5)
    VBE_EF=0.7,              # emitter followers Q1, Q4 (RCINTEGRATE: u - 0.7)
    CD40_CLAMP=0.1,          # DEFAULT_CD40XX_VALUES clamp
    CD40=(5.0, 0.1, 4.9, 1.5, 3.5),   # vB, vOutLow, vOutHigh, vInFall, vInRise (DEFAULT_CD40XX_VALUES(5))
    R_CV_HI=5 * K, R_CV_LO=10 * K,    # 555 internal divider on CV
    RF_MIX=3.6 * K,          # the mixer node's load: Q3's high-frequency input (r_pi || R11 || R12, ~3.6K at beta
                             # 200); C159's pole near 580 Hz. MAME's dkong_mixer_desc rF is 10K (pole 295 Hz)
    R_AMP=100 * K,           # dst_mixer cAmp load ("average final stage impedance")
    VR2=0.90,                # PORT_ADJUSTER(90, "VR2 - DAC Volume")
    G_AMP=7.7,               # Q3 stage small-signal gain (inverting): least-squares fit of MAME node 296 against
                             # node 288 through the output high-pass below, 7-40 s of a MAME run
    R_OUT=1 * K, C_OUT=4.7 * u,      # the output high-pass (MAME's "EZV20 equivalent" CRFILTER, 34 Hz); it also
                                     # stands for C13 into VR1 (0.36 s), which it dominates
    OUT_SCALE=32767.0 / 5.0 * 3.41 * 0.9,   # DISCRETE_OUTPUT gain x the "mono" route gain: wav LSB per volt
    # MAME's Q3 stage response (DISCRETE_RCINTEGRATE NODE_294, dkong_a.cpp:481, at its 48 kHz step) as two linear
    # first-order shelves after the flat gain:
    HS_FC=800.0, HS_A=0.17,  # high shelf: lp one RC step at 800 Hz, y = lp + a (x - lp) (HF floor 0.17); fitted to
                             # the measured MAME / model transfer, 100 Hz-5 kHz
    LS_FC=80.0, LS_B=0.40,   # low shelf: lp2 one RC step at 80 Hz on y, y2 = y - (1 - b) lp2 (DC gain 0.40); with
                             # the high shelf, within 0.01 dB of RCINTEGRATE's 48 kHz response, 10-300 Hz
    TRIM_DB=6.46,            # level trim with the shelves and the 3.6K node load: the barrel tune's RMS equal to MAME's
    PCM_ATTEN=8.0 / 45.0,    # pcm leaves the mixer 15.0 dB below MAME's scale (Audio Boost +15 dB restores it)
)

PP, DV = PARTS, DEVICE
V5 = V(DV['VCC'])
VD = V(DV['VD'])
VCL = V(DV['VCL'])
VBE = V(DV['VBE_ON'])
VBE_EF = V(DV['VBE_EF'])
VOH555 = V(DV['VOH555'])
VNOISE = V(DV['VNOISE'])
VCLAMP = V(DV['CD40_CLAMP'])


# ------------------------------------------------------------------------------------------- 4049 oscillators
def cd40_tf():
    """MAME's CD4049UB transfer curve (disc_wav.hxx dss_inverter_osc tftab / tf, 500-entry table)."""
    vb, lo, hi, vfall, vrise = DV['CD40']
    b = (math.log(-math.log(lo / vb)) - math.log(-math.log(hi / vb))) / math.log(vrise / vfall)
    a = math.exp(math.log(-math.log(lo / vb)) - b * math.log(vrise / vb))
    tab = [vb * math.exp(-a * (i / 499.0) ** b) if i > 0 else vb for i in range(500)]

    def tf(x):
        if x < 0.0:
            return vb
        if x <= vb:
            return tab[int(499 * x / vb)]
        return tab[499]
    return tf


def mame_invosc_halves(R, Rp, C, stages, fs=48000.0):
    """Run MAME's inverter-oscillator step (types 1 and 2) in floating point; return (t_high, t_low) of the output in
    seconds, averaged over several periods."""
    tf = cd40_tf()
    vb, cl = DV['VCC'], DV['CD40_CLAMP']
    w = math.exp(-1 / fs / (R * C))
    wc = math.exp(-1 / fs / (R * Rp / (R + Rp) * C))
    vc = g2o = 0.0
    outs = []
    for _ in range(int(fs * 12 * R * C) + 2000):
        vi = vc + g2o
        if stages == 3:
            g2 = tf(tf(vi))
            g3 = tf(g2)
        else:
            g3 = tf(vi)
            g2 = tf(g3)
        vic, clamped = vi, False
        if vi < -cl:
            vic, clamped = -cl, True
        elif vi > vb + cl:
            vic, clamped = vb + cl, True
        if clamped:
            r = Rp / (Rp + R)
            d = g3 * r - (vc + g2) + vic * (1 - r)
            d -= d * wc
        else:
            d = g3 - (vc + g2)
            d -= d * w
        vc += d
        g2o = g2
        outs.append(g3 > vb / 2)
    ed = [i for i in range(1, len(outs)) if outs[i] != outs[i - 1]]
    ed = ed[2:]
    hi = [ed[i + 1] - ed[i] for i in range(len(ed) - 1) if outs[ed[i]]]
    lo = [ed[i + 1] - ed[i] for i in range(len(ed) - 1) if not outs[ed[i]]]
    return sum(hi) / len(hi) / fs, sum(lo) / len(lo) / fs


def invosc_float_halves(R, Rp, C, vt_up, vt_dn):
    """Half periods (s) of the ideal-switch model (the fixed-point model's equations in floating point at FS)."""
    vb, cl = DV['VCC'], DV['CD40_CLAMP']
    ratio = Rp / (R + Rp)
    ks = 1 - math.exp(-1 / FS / (R * C))
    kp = 1 - math.exp(-1 / FS / (par(R, Rp) * C))
    vc, g = 0.0, 0
    outs = []
    for _ in range(int(FS * 12 * R * C)):
        x = vc + (vb if g else 0.0)
        g2 = (x > vt_dn) if g else (x > vt_up)
        y = vc + (vb if g2 else 0.0)
        o = 0.0 if g2 else vb
        if x < -cl:
            t, k = o * ratio - cl * (1 - ratio), kp
        elif x > vb + cl:
            t, k = o * ratio + (vb + cl) * (1 - ratio), kp
        else:
            t, k = o, ks
        vc += (t - y) * k
        g = g2
        outs.append(o > 0)
    ed = [i for i in range(1, len(outs)) if outs[i] != outs[i - 1]][2:]
    hi = [ed[i + 1] - ed[i] for i in range(len(ed) - 1) if outs[ed[i]]]
    lo = [ed[i + 1] - ed[i] for i in range(len(ed) - 1) if not outs[ed[i]]]
    return sum(hi) / len(hi) / FS, sum(lo) / len(lo) / FS


def fit_thresholds(R, Rp, C, stages):
    """Switching thresholds of the ideal-switch model that give MAME's high and low half periods.  MAME's CD4049
    transfer curve has a finite gain, so its chain switches at a partial swing, earlier than an ideal inverter at
    VDD / 2 on both edges.  VT_UP (X rising while the output is high) sets the high half, VT_DN (X falling) the low
    half.  Solved by alternating bisection; each result is rounded to 1 mV."""
    th, tl = mame_invosc_halves(R, Rp, C, stages)
    up, dn = 2.5, 2.5
    for _ in range(4):
        lo_, hi_ = 0.5, 4.5           # VT_UP sets the low half (output high = g 0, X rising towards 5 V)
        for _ in range(30):
            m = (lo_ + hi_) / 2
            if invosc_float_halves(R, Rp, C, m, dn)[0] < th:
                lo_ = m
            else:
                hi_ = m
        up = round((lo_ + hi_) / 2, 3)
        lo_, hi_ = 0.5, 4.5
        for _ in range(30):
            m = (lo_ + hi_) / 2
            if invosc_float_halves(R, Rp, C, up, m)[1] < tl:
                hi_ = m
            else:
                lo_ = m
        dn = round((lo_ + hi_) / 2, 3)
    return up, dn, th, tl


def invosc_consts(R, Rp, C, stages):
    ratio = Rp / (R + Rp)
    up, dn, th, tl = fit_thresholds(R, Rp, C, stages)
    ser, ppar = krc(R * C), krc(par(R, Rp) * C)
    return dict(K_SER=ser[0], SH_SER=ser[1], K_PAR=ppar[0], SH_PAR=ppar[1], VT_UP=V(up), VT_DN=V(dn),
                T_RAT=V(DV['VCC'] * ratio), T_CLL=V(-DV['CD40_CLAMP'] * (1 - ratio)),
                T_CLH=V((DV['VCC'] + DV['CD40_CLAMP']) * (1 - ratio)),
                _mame_hz=1.0 / (th + tl), _vt=(up, dn))


def invosc_step(st, c):
    """st = (vc, g).  Output vo = V5 while g = 0."""
    vc, g = st
    x = vc + (V5 if g else 0)
    g2 = (1 if x > c['VT_DN'] else 0) if g else (1 if x > c['VT_UP'] else 0)
    y = vc + (V5 if g2 else 0)
    if x < -VCLAMP:
        t, ks = (0 if g2 else c['T_RAT']) + c['T_CLL'], (c['K_PAR'], c['SH_PAR'])
    elif x > V5 + VCLAMP:
        t, ks = (0 if g2 else c['T_RAT']) + c['T_CLH'], (c['K_PAR'], c['SH_PAR'])
    else:
        t, ks = (0 if g2 else V5), (c['K_SER'], c['SH_SER'])
    return (vc + mul(t - y, ks), g2)


# --------------------------------------------------------------------------------------------- 555 CV node
def cvmix_consts(Rpu, R2, R3, R4, C):
    """CV node of a 556 half (exact Thevenin of the sheet network).  Latch bit s: 1 -> LS05 off, 5 V through Rpu + R2;
    0 -> LS05 sinks, 0 V through R2.  Oscillator output o (0 / 5 V) through R3.  Node B -> R4 -> CV node with C to
    ground and the 555's internal 5K to VCC / 10K to ground."""
    out = {}
    rcv = par(DV['R_CV_HI'], DV['R_CV_LO'])
    vcv = DV['VCC'] * DV['R_CV_LO'] / (DV['R_CV_HI'] + DV['R_CV_LO'])
    for s in (0, 1):
        rs = (Rpu + R2) if s else R2
        vs = DV['VCC'] if s else 0.0
        rb = par(rs, R3)
        rt = par(rb + R4, rcv)
        kk = krc(rt * C)
        out['K%d' % s], out['SH%d' % s] = kk
        for o in (0, 1):
            vb = (vs / rs + DV['VCC'] * o / R3) * rb
            out['T%d%d' % (s, o)] = V((vb / (rb + R4) + vcv / rcv) * rt)
    return out


def cvmix_step(v, lat, o, c):
    return step(v, c['T%d%d' % (lat, o)], (c['K%d' % lat], c['SH%d' % lat]))


# ------------------------------------------------------------------------------------------------ 555 VCO
def a555_consts(Ra, Rb, C):
    ch, dis = krc((Ra + Rb) * C), krc(Rb * C)
    return dict(K_CH=ch[0], SH_CH=ch[1], K_DIS=dis[0], SH_DIS=dis[1], VOH=VOH555)


def a555_step(st, cv, c):
    vc, q = st
    if q:
        q2 = 0 if vc >= cv else 1
    else:
        q2 = 1 if vc <= (cv >> 1) else 0
    ks = (c['K_CH'], c['SH_CH']) if q2 else (c['K_DIS'], c['SH_DIS'])
    return (step(vc, V5 if q2 else 0, ks), q2)


# --------------------------------------------------------------------------------------- trigger + envelope
def trig_consts(Rpu, Ct, Rb, Rc1, Rc2, Ce):
    t1, t0, cl1 = krc((Rpu + Rb) * Ct), krc(Rb * Ct), krc(Rpu * Ct)
    g = coef(Rb / (Rpu + Rb))
    ec, ed = krc((Rc1 + Rc2) * Ce), krc(Rc2 * Ce)
    return dict(K_T1=t1[0], SH_T1=t1[1], K_T0=t0[0], SH_T0=t0[1], K_CL1=cl1[0], SH_CL1=cl1[1],
                G_T1=g[0], SH_G=g[1], K_EC=ec[0], SH_EC=ec[1], K_ED=ed[0], SH_ED=ed[1])


def trig_step(st, lat, c):
    vt, ve, on = st
    us = V5 if lat else 0
    p = mul(us - vt, (c['G_T1'], c['SH_G'])) if lat else us - vt
    if p < -VCL:
        p, tgt = -VCL, us + VCL
        ks = (c['K_CL1'], c['SH_CL1']) if lat else (1, 0)
    else:
        tgt = us
        ks = (c['K_T1'], c['SH_T1']) if lat else (c['K_T0'], c['SH_T0'])
    on2 = 1 if p > VBE else 0
    ve2 = step(ve, 0 if on2 else V5, (c['K_ED'], c['SH_ED']) if on2 else (c['K_EC'], c['SH_EC']))
    return (step(vt, tgt, ks), ve2, on2)


# ------------------------------------------------------------------------------ emitter follower + RC output
def efrc_consts(Re, Rs, Ra, Rg, C):
    rag = Ra + Rg
    on, off = krc(par(Rs, rag) * C), krc(par(Rs + Re, rag) * C)
    gon, ge, gout = coef(rag / (Rs + rag)), coef(Re / (Re + Rs)), coef(Rg / rag)
    return dict(K_ON=on[0], SH_ON=on[1], G_ON=gon[0], SH_GON=gon[1], K_OFF=off[0], SH_OFF=off[1],
                G_E=ge[0], SH_GE=ge[1], G_OUT=gout[0], SH_GOUT=gout[1])


def efrc_step(vf, vb, c):
    d = vb - VBE_EF
    if d > mul(vf, (c['G_E'], c['SH_GE'])):
        return step(vf, mul(d, (c['G_ON'], c['SH_GON'])), (c['K_ON'], c['SH_ON']))
    return step(vf, 0, (c['K_OFF'], c['SH_OFF']))


def efrc_out(vf, c):
    return mul(vf, (c['G_OUT'], c['SH_GOUT']))


# ------------------------------------------------------------------------------------ walk pulse and filter
def wpulse_consts():
    out = {}
    for lat in (0, 1):
        rs = (PP['R36'] + PP['R18']) if lat else PP['R18']
        out['K_CL%d' % lat], out['SH_CL%d' % lat] = krc(rs * PP['C25'])
        for q in (0, 1):
            rl = par(PP['R17'], PP['R35']) if q else PP['R17']
            out['K_N%d%d' % (lat, q)], out['SH_N%d%d' % (lat, q)] = krc((rs + rl) * PP['C25'])
            out['G_N%d%d' % (lat, q)], out['SH_G%d%d' % (lat, q)] = coef(rl / (rs + rl))
    out['K_HP'], out['SH_HP'] = krc((PP['R15'] + PP['R16']) * PP['C23'])
    out['G_DIV'], out['SH_DIV'] = coef(PP['R15'] / (PP['R15'] + PP['R16']))
    out['K_LP'], out['SH_LP'] = krc(par(PP['R15'], PP['R16']) * PP['C22'])
    return out


def wpulse_step(st, lat, q6, c):
    vc, vh, vs = st
    us = V5 if lat else 0
    p = mul(us - vc, (c['G_N%d%d' % (lat, q6)], c['SH_G%d%d' % (lat, q6)]))
    if p < -VCL:
        p = -VCL
        vc2 = step(vc, us + VCL, (c['K_CL%d' % lat], c['SH_CL%d' % lat]))
    else:
        vc2 = step(vc, us, (c['K_N%d%d' % (lat, q6)], c['SH_N%d%d' % (lat, q6)]))
    vq = 0 if q6 else p
    hp = vq - vh
    vh2 = step(vh, vq, (c['K_HP'], c['SH_HP']))
    vs2 = step(vs, mul(hp, (c['G_DIV'], c['SH_DIV'])), (c['K_LP'], c['SH_LP']))
    return (vc2, vh2, vs2)


# --------------------------------------------------------------------------------------------------- mixer
def mix_consts():
    rm, rf = PP['R_MIX'], DV['RF_MIX']
    rt = par(rm, rm, rm, rm, rf)
    gn = coef(rt / rm)
    kf = krc(rt * PP['C159'], FS48)
    ka = krc(DV['R_AMP'] * PP['C_AMP'], FS48)
    ko = krc(DV['R_OUT'] * DV['C_OUT'], FS48)
    khs = krc(1.0 / (2 * math.pi * DV['HS_FC']), FS48)
    k = khs[0] / 2.0 ** khs[1]
    chs = coef(k + DV['HS_A'] * (1.0 - k))          # the shelf output's step: lp + (k + a (1 - k)) (x - lp)
    kls = krc(1.0 / (2 * math.pi * DV['LS_FC']), FS48)
    go = coef(DV['G_AMP'] * DV['OUT_SCALE'] / VS * 10 ** (DV['TRIM_DB'] / 20.0) * DV['PCM_ATTEN'])
    gls = coef(go[0] / 2.0 ** go[1] * (1.0 - DV['LS_B']))
    vr2 = coef(DV['VR2'])
    return dict(G_NODE=gn[0], SH_NODE=gn[1], K_F=kf[0], SH_F=kf[1], K_A=ka[0], SH_A=ka[1],
                K_O=ko[0], SH_O=ko[1], K_HS=khs[0], SH_HS=khs[1], C_HS=chs[0], SH_CHS=chs[1],
                K_LS=kls[0], SH_LS=kls[1], G_PCM=go[0], SH_PCM=go[1], G_LS=gls[0], SH_GLS=gls[1],
                K_VR2=vr2[0], SH_VR2=vr2[1], DAC_V=V(5.0) // 65536)


def mix_step(st, ce, vs, vj, vw, dac_y, c):
    """One ce_au edge.  st = (acc, vm, vh, vo, pcm, stb, n, ph, hs, yh, ls).  ce = 1 on every 4th ce_au edge, only
    where ph = 0.  The output step runs over four ce_au edges, at most two multiplies in series on each: the ce edge
    forms the node target n (VR2, G_NODE); the next edge steps vm and vh (K_F, K_A); the next steps vo (K_O), then
    the high shelf hs / yh (K_HS and C_HS side by side); the last steps the low shelf ls (K_LS) and forms pcm
    (G_PCM on yh beside it, G_LS on the new ls) and sets pcm_stb."""
    acc, vm, vh, vo, pcm, _, n, ph, hs, yh, ls = st
    s = acc + vs + vj + vw
    if ce:
        vin = (s >> 2) + mul(dac_y * c['DAC_V'], (c['K_VR2'], c['SH_VR2']))
        return (0, vm, vh, vo, pcm, 0, mul(vin, (c['G_NODE'], c['SH_NODE'])), 1, hs, yh, ls)
    if ph == 1:
        vm2 = step(vm, n, (c['K_F'], c['SH_F']))
        vh2 = step(vh, vm2, (c['K_A'], c['SH_A']))
        return (s, vm2, vh2, vo, pcm, 0, n, 2, hs, yh, ls)
    if ph == 2:
        a = vm - vh
        vo2 = step(vo, a, (c['K_O'], c['SH_O']))
        d = (vo2 - a) - hs                                # Q3's input x = vo' - a (Q3 inverts) less the shelf's lp
        hs2 = hs + mul(d, (c['K_HS'], c['SH_HS']))
        yh2 = hs + mul(d, (c['C_HS'], c['SH_CHS']))
        return (s, vm, vh, vo2, pcm, 0, n, 3, hs2, yh2, ls)
    if ph == 3:
        ls2 = step(ls, yh, (c['K_LS'], c['SH_LS']))
        p = mul(yh, (c['G_PCM'], c['SH_PCM'])) - mul(ls2, (c['G_LS'], c['SH_GLS']))
        p = max(-32768, min(32767, p))
        return (s, vm, vh, vo, p, 1, n, 0, hs, yh, ls2)
    return (s, vm, vh, vo, pcm, 0, n, 0, hs, yh, ls)


MIX_RESET = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)


# ---------------------------------------------------------------------------------------------- noise LFSR
def noise_edge(sr, cnt):
    """One rising edge of 2VF: the 24-bit LS164 chain and the LS161 clocked by the XOR."""
    f0 = ((sr >> 10) ^ (sr >> 23)) & 1
    sr2 = ((sr << 1) | (f0 ^ 1)) & 0xFFFFFF
    f0n = ((sr2 >> 10) ^ (sr2 >> 23)) & 1
    cnt2 = (cnt + 1) & 15 if (f0 == 0 and f0n == 1) else cnt
    return sr2, cnt2


# ------------------------------------------------------------------------------------------ the instances
C = {}


def build():
    if C:
        return C
    C['OSC_JUMP'] = invosc_consts(PP['R38'], PP['R39'], PP['C26'], 3)    # MAME IS_TYPE1: three inverters
    C['OSC_WALK'] = invosc_consts(PP['R47'], PP['R48'], PP['C30'], 2)    # MAME IS_TYPE2: two inverters
    C['CV_JUMP'] = cvmix_consts(PP['R32'], PP['R50'], PP['R51'], PP['R49'], PP['C24'])
    C['CV_WALK'] = cvmix_consts(PP['R36'], PP['R45'], PP['R46'], PP['R44'], PP['C29'])
    C['A555_JUMP'] = a555_consts(PP['R40'], PP['R41'], PP['C27'])
    C['A555_WALK'] = a555_consts(PP['R42'], PP['R43'], PP['C28'])
    C['TRIG_JUMP'] = trig_consts(PP['R32'], PP['C18'], PP['R31'], PP['R30'], PP['R29'], PP['C17'])
    C['TRIG_STOMP'] = trig_consts(PP['R10'], PP['C21'], PP['R9'], PP['R8'], PP['R7'], PP['C20'])
    C['EF_JUMP'] = efrc_consts(PP['R28'], PP['R27'], PP['R26'], PP['R25'], PP['C16'])
    C['EF_STOMP'] = efrc_consts(PP['R6'], PP['R5'], PP['R4'], PP['R3'], PP['C19'])
    C['WPULSE'] = wpulse_consts()
    C['MIX'] = mix_consts()
    return C


# ------------------------------------------------------------------------------------------------ composites
def stomp_reset():
    return dict(tr=(0, 0, 0), vf=0)


def stomp_step(s, lat, noise):
    c = build()
    vn = VNOISE if noise else 0
    vb = max(s['tr'][1] - VD, vn - 2 * VD)
    return dict(tr=trig_step(s['tr'], lat, c['TRIG_STOMP']), vf=efrc_step(s['vf'], vb, c['EF_STOMP']))


def stomp_out(s):
    return efrc_out(s['vf'], build()['EF_STOMP'])


def jump_reset():
    return dict(osc=(0, 0), cv=0, a=(0, 1), tr=(0, 0, 0), vf=0)


def jump_step(s, lat):
    c = build()
    o = 0 if s['osc'][1] else 1
    v555 = VOH555 if s['a'][1] else 0
    vb = max(s['tr'][1] - VD, v555 - 2 * VD)
    return dict(osc=invosc_step(s['osc'], c['OSC_JUMP']), cv=cvmix_step(s['cv'], lat, o, c['CV_JUMP']),
                a=a555_step(s['a'], s['cv'], c['A555_JUMP']), tr=trig_step(s['tr'], lat, c['TRIG_JUMP']),
                vf=efrc_step(s['vf'], vb, c['EF_JUMP']))


def jump_out(s):
    return efrc_out(s['vf'], build()['EF_JUMP'])


def walk_reset():
    return dict(osc=(0, 0), cv=0, a=(0, 1), pl=(0, 0, 0))


def walk_step(s, lat):
    c = build()
    o = 0 if s['osc'][1] else 1
    return dict(osc=invosc_step(s['osc'], c['OSC_WALK']), cv=cvmix_step(s['cv'], lat, o, c['CV_WALK']),
                a=a555_step(s['a'], s['cv'], c['A555_WALK']), pl=wpulse_step(s['pl'], lat, s['a'][1], c['WPULSE']))


def walk_out(s):
    return s['pl'][2]


# ------------------------------------------------------------------------------------------------- vectors
def h32(x):
    return '%08x' % (x & 0xFFFFFFFF)


def latch_pattern(rnd, nsamp, mean_hold):
    """A latch bit with random high and low times (geometric, mean `mean_hold` samples)."""
    out, lat, left = [], 0, rnd.randrange(1, mean_hold)
    for _ in range(nsamp):
        if left == 0:
            lat ^= 1
            left = max(1, int(rnd.expovariate(1.0 / mean_hold)))
        left -= 1
        out.append(lat)
    return out


def resets(rnd, nsamp, count):
    """Sample indices where the bench drives reset (never in the first or last 1000)."""
    return set(rnd.randrange(1000, nsamp - 1000) for _ in range(count))


def vec_noise(f):
    """Per clock: vf2, then sr, cnt, noise expected after the edge.  vf2 is a square with random half periods
    (mostly 1..6 clocks, sometimes longer), and reset is driven at a few points (column rst)."""
    rnd = random.Random(31)
    sr, cnt, vq = 0, 0, 0
    vf2, left = 0, 3
    rs = resets(rnd, 400000, 4)
    f.write('# rst vf2 | sr cnt noise (after the edge)\n')
    for i in range(400000):
        if left == 0:
            vf2 ^= 1
            left = rnd.choice([1, 1, 2, 3, 4, 6, 6, 6, 40]) if i < 380000 else 1536 * 2
        left -= 1
        r = 1 if i in rs else 0
        if r:
            sr, cnt, vq = 0, 0, 0
        else:
            if vf2 and not vq:
                sr, cnt = noise_edge(sr, cnt)
            vq = vf2
        f.write('%d %d %06x %x %d\n' % (r, vf2, sr, cnt, (cnt >> 2) & 1))


def vec_invosc(f):
    """Two instances (jump parameters = u_j, walk parameters = u_w), free running, reset at a few points."""
    c = build()
    rnd = random.Random(41)
    rs = resets(rnd, 120000, 3)
    sj, sw = (0, 0), (0, 0)
    f.write('# rst | j_vc j_g w_vc w_g\n')
    for i in range(120000):
        r = 1 if i in rs else 0
        if r:
            sj, sw = (0, 0), (0, 0)
        else:
            sj, sw = invosc_step(sj, c['OSC_JUMP']), invosc_step(sw, c['OSC_WALK'])
        f.write('%d %s %d %s %d\n' % (r, h32(sj[0]), sj[1], h32(sw[0]), sw[1]))


def vec_cvmix(f):
    c = build()
    rnd = random.Random(51)
    n_ = 100000
    lat, osc = latch_pattern(rnd, n_, 3000), latch_pattern(rnd, n_, 1700)
    rs = resets(rnd, n_, 3)
    vj = vw = 0
    f.write('# rst lat o | j_v w_v\n')
    for i in range(n_):
        r = 1 if i in rs else 0
        if r:
            vj = vw = 0
        else:
            vj, vw = cvmix_step(vj, lat[i], osc[i], c['CV_JUMP']), cvmix_step(vw, lat[i], osc[i], c['CV_WALK'])
        f.write('%d %d %d %s %s\n' % (r, lat[i], osc[i], h32(vj), h32(vw)))


def vec_555cv(f):
    """cv: a slow random walk between 1.5 and 4.6 V with occasional jumps (including 0 and 5 V)."""
    c = build()
    rnd = random.Random(61)
    n_ = 120000
    rs = resets(rnd, n_, 3)
    cv = V(3.3)
    sj, sw = (0, 1), (0, 1)
    f.write('# rst cv | j_vc j_q w_vc w_q\n')
    for i in range(n_):
        if rnd.random() < 0.0005:
            cv = rnd.choice([V(0.0), V(5.0), V(rnd.uniform(1.5, 4.6))])
        else:
            cv = max(V(1.5), min(V(4.6), cv + rnd.randrange(-20000, 20001)))
        if i % 1500 == 700:             # exact-threshold probes: vc = cv while high, vc = cv >>> 1 while low
            st = sj if (i // 1500) % 2 else sw
            cv = st[0] if st[1] else 2 * st[0] + (i // 3000) % 2
        r = 1 if i in rs else 0
        if r:
            sj, sw = (0, 1), (0, 1)
        else:
            sj, sw = a555_step(sj, cv, c['A555_JUMP']), a555_step(sw, cv, c['A555_WALK'])
        f.write('%d %s %s %d %s %d\n' % (r, h32(cv), h32(sj[0]), sj[1], h32(sw[0]), sw[1]))


def vec_trig(f):
    c = build()
    rnd = random.Random(71)
    n_ = 200000
    lat = latch_pattern(rnd, n_, 9000)
    for i in range(20000, 21000):    # fast toggling: the clamp branches
        lat[i] = (i // 37) & 1
    rs = resets(rnd, n_, 3)
    sj, ss = (0, 0, 0), (0, 0, 0)
    f.write('# rst lat | j_vt j_ve j_on s_vt s_ve s_on\n')
    for i in range(n_):
        r = 1 if i in rs else 0
        if r:
            sj, ss = (0, 0, 0), (0, 0, 0)
        else:
            sj, ss = trig_step(sj, lat[i], c['TRIG_JUMP']), trig_step(ss, lat[i], c['TRIG_STOMP'])
        f.write('%d %d %s %s %d %s %s %d\n' % (r, lat[i], h32(sj[0]), h32(sj[1]), sj[2], h32(ss[0]), h32(ss[1]), ss[2]))


def vec_efrc(f):
    c = build()
    rnd = random.Random(81)
    n_ = 100000
    rs = resets(rnd, n_, 3)
    vb, left = 0, 0
    vj = vs = 0
    f.write('# rst vb | j_vf j_vout s_vf s_vout\n')
    for i in range(n_):
        if left == 0:
            vb = rnd.choice([0, V(4.6), V(5.0), V(4.2), V(-0.4), V(rnd.uniform(-1.0, 5.0))])
            left = rnd.choice([1, 2, 5, 40, 200, 2000, 6000])
        left -= 1
        r = 1 if i in rs else 0
        if r:
            vj = vs = 0
        else:
            vj, vs = efrc_step(vj, vb, c['EF_JUMP']), efrc_step(vs, vb, c['EF_STOMP'])
        f.write('%d %s %s %s %s %s\n' % (r, h32(vb), h32(vj), h32(efrc_out(vj, c['EF_JUMP'])), h32(vs),
                                         h32(efrc_out(vs, c['EF_STOMP']))))


def vec_wpulse(f):
    c = build()
    rnd = random.Random(91)
    n_ = 150000
    lat = latch_pattern(rnd, n_, 6000)
    q6 = []
    q, left = 1, 200
    for i in range(n_):
        if left == 0:
            q ^= 1
            left = rnd.choice([150, 200, 240, 300, 1, 3])
        left -= 1
        q6.append(q)
    rs = resets(rnd, n_, 3)
    st = (0, 0, 0)
    f.write('# rst lat q6 | vc vh vs\n')
    for i in range(n_):
        r = 1 if i in rs else 0
        st = (0, 0, 0) if r else wpulse_step(st, lat[i], q6[i], c['WPULSE'])
        f.write('%d %d %d %s %s %s\n' % (r, lat[i], q6[i], h32(st[0]), h32(st[1]), h32(st[2])))


def game_latch(n_, period, high, start=0):
    return [1 if (i >= start and (i - start) % period < high) else 0 for i in range(n_)]


def vec_stomp(f):
    rnd = random.Random(101)
    n_ = 240000
    lat = game_latch(n_, 96000, 19008, 30000)   # 99 ms pulses every 0.5 s, as the game drives 7D02
    rs = resets(rnd, n_, 2)
    s = stomp_reset()
    noise, left = 0, 0
    f.write('# rst lat noise | vt ve on vf vout\n')
    for i in range(n_):
        if left == 0:
            noise ^= 1
            left = rnd.randrange(48, 1600)
        left -= 1
        r = 1 if i in rs else 0
        s = stomp_reset() if r else stomp_step(s, lat[i], noise)
        tr = s['tr']
        f.write('%d %d %d %s %s %d %s %s\n' % (r, lat[i], noise, h32(tr[0]), h32(tr[1]), tr[2], h32(s['vf']),
                                               h32(stomp_out(s))))


def vec_jump(f):
    rnd = random.Random(111)
    n_ = 300000
    lat = game_latch(n_, 150000, 19008, 20000)
    rs = resets(rnd, n_, 2)
    s = jump_reset()
    f.write('# rst lat | osc_vc osc_g cv a_vc a_q vt ve on vf vout\n')
    for i in range(n_):
        r = 1 if i in rs else 0
        s = jump_reset() if r else jump_step(s, lat[i])
        f.write('%d %d %s %d %s %s %d %s %s %d %s %s\n' % (
            r, lat[i], h32(s['osc'][0]), s['osc'][1], h32(s['cv']), h32(s['a'][0]), s['a'][1], h32(s['tr'][0]),
            h32(s['tr'][1]), s['tr'][2], h32(s['vf']), h32(jump_out(s))))


def vec_walk(f):
    rnd = random.Random(121)
    n_ = 250000
    lat = game_latch(n_, 48000, 9504, 10000)   # 49.5 ms pulses every 0.25 s
    for i in range(200000, 230000):           # and a long hold
        lat[i] = 1
    rs = resets(rnd, n_, 2)
    s = walk_reset()
    f.write('# rst lat | osc_vc osc_g cv a_vc a_q vc vh vs\n')
    for i in range(n_):
        r = 1 if i in rs else 0
        s = walk_reset() if r else walk_step(s, lat[i])
        f.write('%d %d %s %d %s %s %d %s %s %s\n' % (
            r, lat[i], h32(s['osc'][0]), s['osc'][1], h32(s['cv']), h32(s['a'][0]), s['a'][1], h32(s['pl'][0]),
            h32(s['pl'][1]), h32(s['pl'][2])))


def vec_mix(f):
    """Inputs from the composite models (stomp, jump, walk with game-like triggers) and dk_snd_dac's output for a
    random tune with decays; also stretches of full-scale steps (effects 4.9 / -0.5 V, then +-20 V, which is the one
    stretch where pcm saturates, then the DAC).  Every register stays inside its width (checked)."""
    sys.path.insert(0, __file__.rsplit('/', 1)[0])
    import dk_snd_dac_model as dac
    c = build()['MIX']
    rnd = random.Random(131)
    n_ = 320000
    ls = game_latch(n_, 90000, 19008, 50000)
    lj = game_latch(n_, 130000, 19008, 10000)
    lw = game_latch(n_, 48000, 9504, 0)
    rs = resets(rnd, n_, 2)
    ss, sj, sw = stomp_reset(), jump_reset(), walk_reset()
    dm = dac.Model()
    code, p27, y = 0, 1, 0
    noise, left = 0, 0
    st = MIX_RESET
    f.write('# rst ce v_stomp v_jump v_walk dac_y | vm vh vo hs yh ls pcm pcm_stb\n')
    for i in range(n_):
        if left == 0:
            noise ^= 1
            left = rnd.randrange(48, 1600)
        left -= 1
        ce = 1 if i % 4 == 3 else 0
        vs_, vj_, vw_ = stomp_out(ss), jump_out(sj), walk_out(sw)
        if 250000 <= i < 260000:
            vs_ = vj_ = vw_ = V(4.9) if (i // 300) & 1 else V(-0.5)
        if 260000 <= i < 270000:
            vs_ = vj_ = vw_ = V(20.0) if (i // 300) & 1 else V(-20.0)
        r = 1 if i in rs else 0
        st = MIX_RESET if r else mix_step(st, ce, vs_, vj_, vw_, y, c)
        assert -(1 << 35) <= st[0] < 1 << 35 and all(-(1 << 31) <= st[k] < 1 << 31 for k in (1, 2, 3, 6, 8, 9, 10))
        f.write('%d %d %s %s %s %05x %s %s %s %s %s %s %04x %d\n' % (
            r, ce, h32(vs_), h32(vj_), h32(vw_), y & 0xFFFFF, h32(st[1]), h32(st[2]), h32(st[3]), h32(st[8]),
            h32(st[9]), h32(st[10]), st[4] & 0xFFFF, st[5]))
        ss, sj, sw = stomp_step(ss, ls[i], noise), jump_step(sj, lj[i]), walk_step(sw, lw[i])
        if ce:
            if i % 16 == 3:
                code = rnd.choice([0, 255, rnd.randrange(256), code, 128])
            if i % 40000 == 3:
                p27 = 1 - p27
            if 280000 <= i < 300000:
                code, p27 = (255 if (i // 400) & 1 else 0), 1
            y = dm.step(code, p27)


# ------------------------------------------------------------------------------------------------- the chain
VF2_HALF = 3072 // 128     # 2VF: 4 lines of 1536 clocks per period -> 24 ce_au ticks per half period


def chain_reset():
    sys.path.insert(0, __file__.rsplit('/', 1)[0])
    import dk_snd_dac_model as dac
    return dict(vq=0, sr=0, cnt=0, ss=stomp_reset(), sj=jump_reset(), sw=walk_reset(), mix=MIX_RESET,
                dm=dac.Model(), y=0)


def chain_tick(s, k, p1, p27, trig, vf2):
    """One ce_au edge of rtl/dk/dk_snd_chain.v, tick k counted from 0 after the reset (ce48 on k % 4 == 3).
    p1, p27, trig, vf2: the inputs applied since the previous edge (dk_snd_noise has clocked any 2VF rise among them
    before this edge; dk_snd_dac and dk_snd_mix sample p1 / p27 at this edge).  Returns what the edge reads (the OLD
    values): (noise, v_stomp, v_jump, v_walk, dac_y, pcm), and the new pcm when this edge sets pcm_stb (three ce_au
    edges after each ce48 edge), else None."""
    c = build()
    if vf2 and not s['vq']:
        s['sr'], s['cnt'] = noise_edge(s['sr'], s['cnt'])
    s['vq'] = vf2
    noise = (s['cnt'] >> 2) & 1
    vs, vj, vw = stomp_out(s['ss']), jump_out(s['sj']), walk_out(s['sw'])
    obs = (noise, vs, vj, vw, s['y'], s['mix'][4])
    ce = 1 if k % 4 == 3 else 0
    s['mix'] = mix_step(s['mix'], ce, vs, vj, vw, s['y'], c['MIX'])     # dac_y: the previous ce48 step's
    s['ss'] = stomp_step(s['ss'], (trig >> 2) & 1, noise)
    s['sj'] = jump_step(s['sj'], (trig >> 1) & 1)
    s['sw'] = walk_step(s['sw'], trig & 1)
    if ce:
        s['y'] = s['dm'].step(p1, p27)
    return obs, (s['mix'][4] if s['mix'][5] else None)


def chain_stim_gen(n_):
    """A game-like stimulus: walk, jump and stomp pulses (with overlaps and a long walk), a random tune on the DAC with
    P2.7 decays, and a stretch of full-scale DAC steps.  Yields (tick, p1, p27, trig) change records."""
    rnd = random.Random(141)
    lw = game_latch(n_, 48000, 9504, 3000)
    lj = game_latch(n_, 130000, 19008, 20000)
    ls = game_latch(n_, 90000, 19008, 60000)
    for i in range(300000, min(n_, 360000)):
        lw[i] = 1
    code, p27, last = 0, 1, None
    for i in range(n_):
        if i % 16 == 0:
            code = rnd.choice([0, 255, rnd.randrange(256), code, 128])
        if i % 40000 == 0 and i:
            p27 = 1 - p27
        if 400000 <= i < 440000:
            code, p27 = (255 if (i // 400) & 1 else 0), 1
        rec = (code, p27, ls[i] << 2 | lj[i] << 1 | lw[i])
        if rec != last:
            yield (i,) + rec
            last = rec


def chain_run(fn, stim, n_, vph, wav):
    recs = chain_stim_gen(n_) if stim is None else (
        (int(a), int(b, 16), int(c_), int(d)) for a, b, c_, d in (ln.split() for ln in open(stim) if ln.strip()))
    nxt = next(recs, None)
    p1, p27, trig = 0, 1, 0
    s = chain_reset()
    pcm = []
    peak = [0, 0, 0, 0]
    with open(fn, 'w') as f:
        f.write('// p1 p27 trig vf2 | noise v_stomp v_jump v_walk dac_y pcm  (one ce_au edge per line)\n')
        for k in range(n_):
            while nxt is not None and nxt[0] <= k:
                _, p1, p27, trig = nxt
                nxt = next(recs, None)
            vf2 = ((k + vph) // VF2_HALF) & 1
            obs, out = chain_tick(s, k, p1, p27, trig, vf2)
            f.write('%02x %d %d %d %d %s %s %s %05x %04x\n' % (p1, p27, trig, vf2, obs[0], h32(obs[1]), h32(obs[2]),
                                                               h32(obs[3]), obs[4] & 0xFFFFF, obs[5] & 0xFFFF))
            for j in range(3):
                peak[j] = max(peak[j], abs(obs[1 + j]))
            if out is not None:
                pcm.append(out)
                peak[3] = max(peak[3], abs(out))
    sat = sum(1 for v in pcm if v in (-32768, 32767))
    print('chain: %d ticks, %d pcm samples, peak |v_stomp| %.3f V |v_jump| %.3f V |v_walk| %.3f V |pcm| %d, '
          'saturated %d' % (n_, len(pcm), peak[0] / VS, peak[1] / VS, peak[2] / VS, peak[3], sat))
    if wav:
        import struct
        import wave
        w = wave.open(wav, 'wb')
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(48000)
        w.writeframes(struct.pack('<%dh' % len(pcm), *pcm))
        w.close()


# ---------------------------------------------------------------------------------------- the output limiter
# dk_snd_lim: a lookahead peak limiter on the 48 kHz pcm, before the Audio Boost stage.  Makeup gain LIM_M / 2^12 (+9.67 dB;
# xm saturates at +-65535, so |xm| x 256 fits env's 24 bits), then a gain g (Q15, <= 1.0) that keeps |y| at or under LIM_T: g follows T / env, env being |xm| (Q8) with a peak
# hold of LIM_H samples and an exponential release (1 / 2^LIM_D per sample, 171 ms); g moves towards T / env by
# 1 / 2^LIM_A of the gap per sample when it must fall (0.17 ms) and 1 / 2^LIM_R when it may rise.  The signal is
# delayed LIM_L samples (1.33 ms), so g has fallen before a peak reaches the output.  No clamp: a sample's env can
# only decay by (1 - 2^-13)^64 (0.78 %) while it is in the delay, so |y| <= T / 0.992 + 10 = 5847 = LIM_C (vec_lim
# asserts it).  At +15 dB the wrapper scales y by 45 / 8, saturated (T x 45 / 8 = 32569); 4x and 2x stay under
# tg16_aboost's knees (7400, 14044).
LIM_M, LIM_T, LIM_L, LIM_H, LIM_D, LIM_A, LIM_R, LIM_C = 12468, 5790, 64, 2048, 13, 3, 6, 5847
LIM_ONE = 1 << 15


def lim_reset():
    return dict(env=0, hold=0, g=LIM_ONE, sr=[0] * LIM_L, y=0)      # sr = 0 is what fill < 64 stands for in the RTL


def lim_step(s, x):
    """One x_stb: x signed 16-bit pcm.  Updates s (env, hold, g, sr, y) and returns y."""
    xm = max(-65535, min(65535, (x * LIM_M) >> 12))          # floor, then saturate; |xm| <= 65535
    a = abs(xm) << 8
    env, hold = s['env'], s['hold']
    if a >= env:
        env, hold = a, LIM_H
    elif hold > 0:
        hold -= 1
    else:
        env -= env >> LIM_D
    gt = LIM_ONE if env <= LIM_T << 8 else (LIM_T << 23) // env
    g = s['g']
    if gt < g:
        g -= (g - gt + (1 << LIM_A) - 1) >> LIM_A
    else:
        g += (gt - g) >> LIM_R
    xd = s['sr'][-1]
    s['sr'] = [xm] + s['sr'][:-1]
    y = (xd * g) >> 15
    s.update(env=env, hold=hold, g=g, y=y)
    return y


def vec_lim(f):
    """Synthetic pcm (no game audio): silence, sine bursts 30 Hz - 12 kHz from -40 dBFS to full scale with sharp and
    slow attacks, LF squares (stomp-like), single full-scale clicks (+32767 / -32768), a decaying jingle, noise, and
    resets mid-stream.  One line per x_stb."""
    rnd = random.Random(977)
    n_ = 160000
    # Directed: x = -1902 gives xm = -5790, env' = 1,482,240 = T x 256 exactly (gt = 32768 at the boundary), after
    # silence; 1902 (xm = 5789) is under it, 1903 (xm 5792) and -1903 (xm -5793) just over.  Then the xm saturation
    # edge: 21529 (xm 65533), -21529 (xm -65534), 21530 / -21530 (over: saturate to +-65535), full scale +32767 / -32768.
    xs = []
    for v in (-1902, 1902, 1903, -1903, 21529, -21529, 21530, -21530, 32767, -32768):
        xs += [v] * 300 + [0] * 3000
    while len(xs) < n_:
        kind = rnd.randrange(7)
        ln = rnd.randrange(200, 12000)
        if kind == 0:
            xs += [0] * ln
        elif kind in (1, 2):
            fq = rnd.choice([30, 60, 120, 400, 1000, 3000, 8000, 12000]) * (0.8 + 0.4 * rnd.random())
            amp = 32767 * 10 ** (-rnd.uniform(0, 40) / 20)
            att = 1 if kind == 1 else rnd.randrange(100, 4000)
            for i in range(ln):
                e = min(1.0, (i + 1) / att) * (1 - i / ln) ** rnd.choice([0, 0.5, 2])
                xs.append(int(round(amp * e * math.sin(2 * math.pi * fq * i / 48000))))
        elif kind == 3:
            amp = rnd.randrange(1000, 32768)
            per = rnd.randrange(600, 2400)
            xs += [amp if (i // (per // 2)) & 1 else -amp for i in range(ln)]
        elif kind == 4:
            xs += [0] * 50 + [rnd.choice([32767, -32768])] + [0] * (ln - 51)
        elif kind == 5:
            amp = rnd.randrange(3000, 32768)
            xs += [int(amp * math.exp(-i / 4000) * (1 if (i // 40) & 1 else -1)) for i in range(ln)]
        else:
            amp = rnd.randrange(100, 30000)
            xs += [rnd.randrange(-amp, amp + 1) for _ in range(ln)]
    xs = [max(-32768, min(32767, v)) for v in xs[:n_]]
    rs = set(rnd.sample(range(1000, n_), 3))
    s = lim_reset()
    f.write('# rst x | y env hold g\n')
    for i, x in enumerate(xs):
        if i in rs:
            s = lim_reset()
            f.write('1 %04x | %04x %06x %03x %04x\n' % (x & 0xFFFF, 0, 0, 0, LIM_ONE))
            continue
        y = lim_step(s, x)
        assert 0 <= s['env'] < 1 << 24 and 0 <= s['g'] <= LIM_ONE and 0 <= s['hold'] <= LIM_H and abs(y) <= LIM_C
        f.write('0 %04x | %04x %06x %03x %04x\n' % (x & 0xFFFF, y & 0xFFFF, s['env'], s['hold'], s['g']))


# ------------------------------------------------------------------------------------------- cabinet tone
# dk_snd_cab: a model of the speaker path's tone before the limiter: a 140 Hz third-order high-pass (a
# Q 1.0 biquad and a first-order section) and a first-order high cut (zero 1,200 Hz, pole 450 Hz), +4.0 dB.  Two
# direct-form-I biquads, Q28 coefficients (the first-order sections share the second biquad, the gain is in its b),
# 12 fraction bits on the data; each section's output rounds (+ 2^27, floor) and clamps to 30 bits, y rounds (+ 2^11,
# floor) and clamps to 16 bits.  The 30-bit clamps cannot be reached from 16-bit input: the worst case (x = +-full
# scale with the signs of the impulse response) gives |v1| = 3.62e8 and |v2| = 3.69e8, under VMAX = 5.37e8; a
# full-scale step reaches |v1| 2.66e8, a full-scale square near 140 Hz 3.46e8 (vec_cab asserts |v1|, |v2| < 3.7e8).
CAB_C = ((265975923, -531951847, 265975923, -531907182, 263561056),
         (165373778, -306616327, 141242549, -516632020, 248475577))       # (B0, B1, B2, A1, A2) per section
CAB_F, CAB_S, CAB_VMAX = 12, 28, (1 << 29) - 1


def cab_reset():
    return [[0, 0, 0, 0], [0, 0, 0, 0]]          # per section [x1, x2, y1, y2]


def cab_sect(st, k, v):
    """Section k (0, 1) on input v: returns (acc, out) and shifts its state."""
    b0, b1, b2, a1, a2 = CAB_C[k]
    x1, x2, y1, y2 = st[k]
    acc = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
    o = max(-CAB_VMAX - 1, min(CAB_VMAX, (acc + (1 << (CAB_S - 1))) >> CAB_S))
    st[k] = [v, x1, o, y1]
    return acc, o


def cab_step(s, x, trace=None):
    """One x_stb: x signed 16-bit pcm.  Updates s (from cab_reset()) and returns y.  trace (a list) gets
    (v0, acc1, v1, acc2, v2, y)."""
    v0 = x << CAB_F
    acc1, v1 = cab_sect(s, 0, v0)
    acc2, v2 = cab_sect(s, 1, v1)
    y = max(-32768, min(32767, (v2 + (1 << (CAB_F - 1))) >> CAB_F))
    if trace is not None:
        trace.append((v0, acc1, v1, acc2, v2, y))
    return y


def cab_ties(s):
    """The inputs x (16-bit) that put this state's next acc1 or acc2 exactly on a rounding tie (acc = 2^27 mod
    2^28): a list of (section, x).  acc1 = B10 x 2^12 x + r1 with B10 odd: a tie needs r1 = 0 mod 2^12 and then one x
    mod 2^16.  acc2 = B20 v1 + r2 with B20 = 2 x odd: r2 even, and v1 = c mod 2^27, tried at the few v1 near the
    16-bit range."""
    (b10, b11, b12, a11, a12), (b20, b21, b22, a21, a22) = CAB_C
    x11, x12, y11, y12 = s[0]
    x21, x22, y21, y22 = s[1]
    half, one = 1 << 27, 1 << 28
    out = []
    r1 = b11 * x11 + b12 * x12 - a11 * y11 - a12 * y12
    if r1 % 4096 == 0:
        # b10 4096 x + r1 = 2^27 (mod 2^28)  <=>  b10 x = (2^27 - r1) / 4096 (mod 2^16)
        t = ((half - r1) // 4096) % 65536
        x = (t * pow(b10, -1, 65536)) % 65536
        out.append((1, x - 65536 if x >= 32768 else x))
    r2 = b21 * x21 + b22 * x22 - a21 * y21 - a22 * y22
    if r2 % 2 == 0:
        h = b20 // 2
        c = (((half - r2) // 2) * pow(h, -1, 1 << 27)) % (1 << 27)
        for k in range(-3, 3):
            v1t = c + k * (1 << 27)
            xe = (v1t * one - r1) / (b10 * 4096.0)
            for x in range(int(math.floor(xe)) - 1, int(math.floor(xe)) + 3):
                if -32768 <= x <= 32767 and (b10 * 4096 * x + r1 + half) >> 28 == v1t:
                    out.append((2, x))
    return out


def vec_cab(f):
    """Synthetic pcm (no game audio): silence, sines 20 Hz - 16 kHz at many levels (to full scale, where y clamps),
    full-scale steps and alternation, LF squares, single clicks, noise, decaying bursts, resets mid-stream, and inputs
    placed on the exact rounding ties of both sections (found from the state, cab_ties).  One line per x_stb."""
    rnd = random.Random(1203)
    n_ = 96000
    sec = []                            # (kind, list of x)
    sec.append(('impulse', [1000] + [0] * 600))
    sec.append(('tie1neg', [-32768] + [0] * 300))       # from reset: acc1 = -B10 x 2^27, a negative tie
    sec.append(('step', [32767] * 3000 + [-32768] * 3000 + [0] * 2000))
    sec.append(('alt', [32767, -32768] * 2000 + [0] * 1000))
    # steps timed to the high-pass ringing (largest |v1|): flip sign every 170 samples (about 140 Hz half period)
    sec.append(('ring', ([32767] * 170 + [-32768] * 170) * 20 + [0] * 1000))
    while sum(len(v) for _, v in sec) < n_:
        kind = rnd.randrange(8)
        ln = rnd.randrange(200, 8000)
        if kind == 0:
            sec.append(('zero', [0] * ln))
        elif kind in (1, 2):
            fq = rnd.choice([20, 35, 60, 100, 140, 200, 300, 500, 1000, 2000, 4000, 8000, 12000, 16000])
            fq *= 0.85 + 0.3 * rnd.random()
            amp = 32767 * 10 ** (-rnd.choice([0, 0, 1, 3, 6, 10, 20, 30, 40, 60, 80]) / 20)
            att = 1 if kind == 1 else rnd.randrange(50, 3000)
            ph = rnd.random() * 6.3
            sec.append(('sine', [int(round(amp * min(1.0, (i + 1) / att) * math.sin(ph + 2 * math.pi * fq * i / 48000)))
                                 for i in range(ln)]))
        elif kind == 3:
            amp = rnd.randrange(1, 32768)
            per = rnd.randrange(40, 2400)
            sec.append(('square', [amp if (i // (per // 2)) & 1 else -amp for i in range(ln)]))
        elif kind == 4:
            sec.append(('click', [0] * 20 + [rnd.choice([32767, -32768, rnd.randrange(-32768, 32768)])] + [0] * (ln - 21)))
        elif kind == 5:
            amp = rnd.randrange(300, 32768)
            sec.append(('decay', [int(amp * math.exp(-i / rnd.choice([300, 3000])) * (1 if (i // 37) & 1 else -1))
                                  for i in range(ln)]))
        elif kind == 6:
            amp = rnd.randrange(1, 32768)
            sec.append(('noise', [rnd.randrange(-amp, amp + 1) for _ in range(ln)]))
        else:
            v = rnd.randrange(-32768, 32768)
            sec.append(('dc', [v] * ln))
    xs = [max(-32768, min(32767, v)) for _, v in sec for v in v][:n_]
    rs = set(rnd.sample(range(20000, n_), 5)) | {600}     # 600: the impulse's last sample; the negative tie next
    s = cab_reset()
    cov = dict(tie1p=0, tie1n=0, tie2p=0, tie2n=0, tiey_p=0, tiey_n=0, yclamp_p=0, yclamp_n=0)
    v1max = v2max = 0
    ex = []                             # the worked example's first samples (from reset)
    f.write('# rst x | y\n')
    for i, x in enumerate(xs):
        if i in rs:
            s = cab_reset()
            f.write('1 %04x | %04x\n' % (x & 0xFFFF, 0))
            continue
        if i > 1000:                    # an input on a rounding tie when the state allows one
            t = cab_ties(s)
            want = [tx for sct, tx in t if cov['tie%d%s' % (sct, 'p' if tx >= 0 else 'n')] < 12]
            if want:
                x = want[0]
        tr = []
        y = cab_step(s, x, tr)
        v0, acc1, v1, acc2, v2, _ = tr[0]
        for nm, a in (('tie1', acc1), ('tie2', acc2)):
            if a % (1 << 28) == 1 << 27:
                cov[nm + ('p' if a > 0 else 'n')] += 1
        if (v2 % 4096) == 2048:
            cov['tiey_p' if v2 > 0 else 'tiey_n'] += 1
        if (v2 + 2048) >> 12 > 32767:
            cov['yclamp_p'] += 1
        if (v2 + 2048) >> 12 < -32768:
            cov['yclamp_n'] += 1
        v1max = max(v1max, abs(v1))
        v2max = max(v2max, abs(v2))
        if i < 8:
            ex.append(y)
        if i == 601:
            assert acc1 % (1 << 28) == 1 << 27 and acc1 < 0, acc1
        f.write('0 %04x | %04x\n' % (x & 0xFFFF, y & 0xFFFF))
    assert ex[0] == 610, ex
    assert v1max < 3.7e8 and v2max < 3.7e8, (v1max, v2max)
    assert all(v >= 3 for v in cov.values()), cov
    return cov, v1max, v2max


# ------------------------------------------------------------------------------------------- sampled sound effects
# dk_snd_samp: the "Sound Effects: Sampled" voices.  One download (rom index 5) carries three 8-bit mono 11,025 Hz WAV
# files back to back (walk, jump, stomp); their sample data goes to a 16,384 x 8 RAM outside the module, and a 0 -> 1
# edge of 6H Q0..Q2 (re)starts file 0..2 on its own voice.  The tick is a fractional divider (SAMP_FS_ADD per clock,
# modulo SAMP_FS_MOD); 8 clocks after each tick y = sum of the active voices' samples (RAM byte XOR 80h, signed) times
# their gains G0..G2 (module parameters).  With the defaults |y| <= 128 x (40 + 45 + 21) = 13,568, so sat16 never
# clamps; the bench's second instance (SAMP_G_ALT) reaches it with three full-scale voices (128 x 1330 = 170,240).
SAMP_FS_ADD, SAMP_FS_MOD, SAMP_NMAX = 11025, 24576000, 16384
SAMP_RSZ_MAX = 32760            # rsz bound checked at fb 7 (lower bound 36)
SAMP_G = (40, 45, 21)
SAMP_G_ALT = (1023, 7, 300)
# the checked header bytes: offset -> required value (fb 4-5, 40-41 carry rsz / dlen; 28-33 are not checked)
SAMP_HDR = dict(enumerate(b'RIFF'))
SAMP_HDR.update({6: 0, 7: 0})
SAMP_HDR.update({8 + i: c for i, c in enumerate(b'WAVEfmt ')})
SAMP_HDR.update({16 + i: c for i, c in enumerate(bytes([0x10, 0, 0, 0, 1, 0, 1, 0, 0x11, 0x2B, 0, 0]))})
SAMP_HDR.update({34: 8, 35: 0})
SAMP_HDR.update({36 + i: c for i, c in enumerate(b'data')})
SAMP_HDR.update({42: 0, 43: 0})


class Samp:
    """dk_snd_samp's registers plus the RAM it writes.  step() is one clock edge.  The cases the spec settles
    explicitly: a file whose rsz is < 36 or > 32,760 sets err at fb 7 (so no file ends before its fb 43 checks and
    rsz + 7 fits fb); a trig edge on a tick clock sets pend even when that tick consumed the OLD pend (the voice
    restarts at the next tick); a reset or por on tick + 1 .. tick + 8 drops that tick's output (no y_stb, y = 0)."""
    def __init__(self, gains=SAMP_G):
        self.gains = tuple(gains)
        self.ram = [None] * SAMP_NMAX       # None = never written (a read of it while act is 1 is a model error)
        self.clk = 0                        # clock edges so far
        self.writes = []                    # (clk, addr, data) of every RAM write
        self.por()

    def por(self):
        self.dl_q = self.fi = self.fb = self.wp = self.dlen = self.rsz = self.err = self.valid = 0
        self.st, self.ln = [0, 0, 0], [0, 0, 0]
        self.voices_reset()

    def voices_reset(self):
        self.act, self.pend, self.pos, self.rem = [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]
        self.tq = self.acc = self.y = self.y_stb = 0
        self.cnt = 0                        # clocks to the next y_stb (8 after a tick); not a spec register

    def act_bits(self):
        return self.act[0] | self.act[1] << 1 | self.act[2] << 2

    def ticks_in(self):
        """The number m >= 1 such that the m-th clock edge from now is the next tick (no reset or por before it)."""
        return -(-(SAMP_FS_MOD - self.acc) // SAMP_FS_ADD)

    def sample(self, v):
        b = self.ram[self.pos[v]]
        assert b is not None, 'voice %d reads RAM %d, never written' % (v, self.pos[v])
        x = b ^ 0x80
        return x - 256 if x & 0x80 else x

    def step(self, por, reset, dl, dl_wr, d, trig, en):
        """One clock edge with these inputs.  Returns the RAM write (addr, data) of this clock or None."""
        self.clk += 1
        if por:
            self.por()
            return None
        wr = None
        # ---- stream parse (every condition from the OLD registers)
        valid_old, err_old, fi_old = self.valid, self.err, self.fi
        rise = dl and not self.dl_q
        if rise:
            self.valid = self.err = self.fi = self.fb = self.wp = 0
        if dl_wr and self.fi < 3 and not self.err:
            fb, rsz, dlen, wp = self.fb, self.rsz, self.dlen, self.wp
            if fb in SAMP_HDR and d != SAMP_HDR[fb]:
                self.err = 1
            if fb == 4:
                self.rsz = (rsz & 0xFF00) | d
            elif fb == 5:
                self.rsz = (rsz & 0xFF) | d << 8
            elif fb == 7:
                if rsz < 36 or rsz > SAMP_RSZ_MAX:
                    self.err = 1
            elif fb == 40:
                self.dlen = (dlen & 0xFF00) | d
            elif fb == 41:
                self.dlen = (dlen & 0xFF) | d << 8
            elif fb == 43:
                if dlen == 0 or dlen + 36 > rsz or wp + dlen > SAMP_NMAX:
                    self.err = 1
                else:
                    self.st[self.fi], self.ln[self.fi] = wp & 0x3FFF, dlen
            if 44 <= fb <= 43 + dlen:
                wr = (wp & 0x3FFF, d)
                self.ram[wp & 0x3FFF] = d
                self.writes.append((self.clk, wp & 0x3FFF, d))
                self.wp = wp + 1
            if fb == rsz + 7:
                self.fb, self.fi = 0, self.fi + 1
            else:
                self.fb = fb + 1
        if not dl and self.dl_q:
            self.valid = int(fi_old == 3 and not err_old)
        self.dl_q = dl
        # ---- voices
        if reset:
            self.voices_reset()
            return wr
        s = self.acc + SAMP_FS_ADD
        tick = s >= SAMP_FS_MOD
        self.acc = s - SAMP_FS_MOD if tick else s
        self.y_stb = int(self.cnt == 1)
        if self.y_stb:
            y = sum(self.sample(v) * self.gains[v] for v in range(3) if self.act[v])
            self.y = max(-32768, min(32767, y))
        self.cnt = 8 if tick else max(self.cnt - 1, 0)
        edge = trig & ~self.tq
        for v in range(3):
            pend_old = self.pend[v]
            if tick:
                if pend_old:
                    self.act[v], self.pos[v], self.rem[v], self.pend[v] = 1, self.st[v], self.ln[v], 0
                elif self.act[v]:
                    if self.rem[v] == 1:
                        self.act[v] = 0
                    else:
                        self.pos[v], self.rem[v] = (self.pos[v] + 1) & 0x3FFF, (self.rem[v] - 1) & 0x7FFF
            if edge >> v & 1 and valid_old and en:
                self.pend[v] = 1                # after the tick's pend <= 0: the edge wins
            if not en or not valid_old:
                self.act[v] = self.pend[v] = 0
        self.tq = trig
        return wr

    def run(self, n, por, reset, dl, dl_wr, d, trig, en, on_stb=None):
        """n clock edges with the same inputs (d is the byte of every dl_wr clock); on_stb(model) after every edge
        whose y_stb is 1."""
        for _ in range(n):
            self.step(por, reset, dl, dl_wr, d, trig, en)
            if self.y_stb and on_stb:
                on_stb(self)


def samp_reset(gains=SAMP_G):
    """A dk_snd_samp model at power-on (por), with parameters (G0, G1, G2) = gains."""
    return Samp(gains)


def samp_step(s, por, reset, dl, dl_wr, dl_data, trig, en):
    """One clock edge of model s (from samp_reset()).  Returns the RAM write (addr, data) of this clock or None; the
    registers are s.valid, s.err, s.act_bits(), s.y, s.y_stb, s.st, s.ln ..."""
    return s.step(por, reset, dl, dl_wr, dl_data, trig, en)


def samp_wav(data, extra=b'', fmt=None, rsz=None, dlen=None):
    """A synthetic 8-bit mono 11,025 Hz WAV file: header, data, the RIFF pad byte when len(data) is odd, then extra
    (further chunks).  fmt = bytes 28-33 (byte rate, block align: not checked); rsz / dlen override the size fields."""
    n = len(data)
    pad = b'\x00' if n & 1 else b''
    rsz = 36 + n + len(pad) + len(extra) if rsz is None else rsz
    dlen = n if dlen is None else dlen
    fmt = fmt if fmt is not None else (11025).to_bytes(4, 'little') + b'\x01\x00'
    return (b'RIFF' + rsz.to_bytes(4, 'little') + b'WAVEfmt ' + bytes([0x10, 0, 0, 0, 1, 0, 1, 0, 0x11, 0x2B, 0, 0])
            + fmt + b'\x08\x00' + b'data' + dlen.to_bytes(4, 'little') + bytes(data) + pad + extra)


def samp_tone(rnd, n, amp=None):
    amp = rnd.uniform(20, 127) if amp is None else amp
    per = rnd.uniform(3, 40)
    ph = rnd.uniform(0, 6.3)
    return [max(0, min(255, 128 + int(round(amp * math.sin(ph + 2 * math.pi * i / per))))) for i in range(n)]


def samp_noise(rnd, n):
    return [rnd.randrange(256) for _ in range(n)]


def samp_clicks(rnd, n):
    out = [128 + rnd.randrange(-3, 4) for _ in range(n)]
    for i in rnd.sample(range(n), max(1, n // 6)):
        out[i] = rnd.choice([0x00, 0xFF, 0x01, 0xFE])
    return out


class SampGen:
    """Writes vec_samp's lines while running the model on the same stimulus."""
    def __init__(self, f, rnd):
        self.f, self.rnd, self.m = f, rnd, Samp()
        self.m2 = Samp(gains=SAMP_G_ALT)      # the bench's second instance: same stimulus, other gains
        self.inp = dict(por=0, reset=0, dl=0, trig=0, en=1)
        self.nw = 0                     # writes already emitted as W lines
        self.wrun = None                # pending W run [addr, data, n]
        self.wlast = -10                # clock of the last RAM write
        self.cov = {}                   # coverage counters (asserted at the end)
        self.nlines = dict(S=0, B=0, Y=0, C=0, W=0)

    def emit(self, tag, fmt, *a):
        self.f.write(tag + ' ' + fmt % a + '\n')
        self.nlines[tag] += 1

    def _stb(self, m, m2):
        self.emit('Y', '%d %04x %04x %x %x %x', m.clk, m.y & 0xFFFF, m2.y & 0xFFFF, m.act_bits(), m.valid, m.err)
        if any(m.act):
            self.cov['y_active'] = self.cov.get('y_active', 0) + 1
        self.cov['ymax'] = max(self.cov.get('ymax', 0), abs(m.y))
        if m2.y in (32767, -32768):
            self.cov['sat'] = self.cov.get('sat', 0) + 1

    def _writes(self):
        for c, a, d in self.m.writes[self.nw:]:
            r = self.wrun
            if r and r[1] == d and (r[0] + r[2]) & 0x3FFF == a:
                r[2] += 1
            else:
                self.flush_w()
                self.wrun = [a, d, 1]
            self.wlast = c
        self.nw = len(self.m.writes)

    def flush_w(self):
        if self.wrun:
            self.emit('W', '%04x %02x %d', *self.wrun)
            self.wrun = None

    def _run(self, n, dl_wr, d):
        i = self.inp
        a = (i['por'], i['reset'], i['dl'], dl_wr, d, i['trig'], i['en'])
        m, m2 = self.m, self.m2
        for _ in range(n):
            m.step(*a)
            m2.step(*a)
            if m.y_stb:
                self._stb(m, m2)
        assert (m.clk, m.y_stb, m.valid, m.err, m.act, m.pos, len(m.writes)) == \
            (m2.clk, m2.y_stb, m2.valid, m2.err, m2.act, m2.pos, len(m2.writes))
        self._writes()

    def hold(self, n, **kw):
        """n clocks with these inputs (dl_wr = 0)."""
        if n <= 0:
            return
        self.inp.update(kw)
        i = self.inp
        self.emit('S', '%d %x %x %x 0 00 %x %x', n, i['por'], i['reset'], i['dl'], i['trig'], i['en'])
        self._run(n, 0, 0)

    def burst(self, n, d, **kw):
        """n back-to-back dl_wr clocks, all with byte d (kw may change the other inputs on the first of them)."""
        self.inp.update(kw)
        i = self.inp
        self.emit('S', '%d %x %x %x 1 %02x %x %x', n, i['por'], i['reset'], i['dl'], d, i['trig'], i['en'])
        self._run(n, 1, d)

    def byte(self, d, gap):
        """One dl_wr clock with byte d (other inputs held), then gap clocks with dl_wr = 0."""
        self.emit('B', '%02x %d', d, gap)
        self._run(1, 1, d)
        if gap:
            self._run(gap, 0, 0)

    def check(self, tag=None):
        """Checkpoint after the last clock: valid, err, act and the number of RAM writes so far."""
        assert self.m.clk - self.wlast >= 2, 'checkpoint too close to a RAM write'
        m = self.m
        self.emit('C', '%d %x %x %x %d', m.clk, m.valid, m.err, m.act_bits(), len(m.writes))
        if tag:
            self.cov[tag] = self.cov.get(tag, 0) + 1

    def to_tick(self, off):
        """Hold the inputs until the clock before (next tick + off), so that the next hold() starts on that clock
        (off < 0 with the tick too close: the tick after it)."""
        if self.m.ticks_in() + off - 1 < 0:
            self.hold(self.m.ticks_in())
        self.hold(self.m.ticks_in() + off - 1)

    def wait_ticks(self, k):
        for _ in range(k):
            self.to_tick(1)

    def quiet(self):
        """Wait until no y_stb is pending (a reset or por then drops nothing)."""
        if self.m.cnt:
            self.hold(self.m.cnt)

    def download(self, files, gaps=(0, 3), on_rise=True, tail=b'', fall=3, low=None, **kw):
        """dl 0 -> 1, the bytes of files (and tail) with gaps random in gaps (int: fixed), dl 1 -> 0 fall clocks after
        the last byte, then low clocks with dl = 0.  on_rise: the first byte on the dl rise clock.  A file given as
        ('run', [(byte, n), ...]) is sent as back-to-back runs."""
        rnd = self.rnd
        if self.inp['dl']:
            self.hold(1, dl=0)
        first = True
        for fl in list(files) + ([tail] if tail else []):
            if isinstance(fl, tuple):
                for b, n in fl[1]:
                    if first and not on_rise:
                        self.hold(rnd.randrange(1, 6), dl=1, **kw)
                    self.burst(n, b, dl=1, **(kw if first else {}))
                    first = False
                continue
            for b in fl:
                gap = gaps if isinstance(gaps, int) else rnd.randint(*gaps)
                if first:
                    if not on_rise:
                        self.hold(rnd.randrange(1, 6), dl=1, **kw)
                    self.burst(1, b, dl=1, **kw)
                    self.hold(gap)
                    first = False
                else:
                    self.byte(b, gap)
        self.hold(fall)
        self.hold(low if low is not None else rnd.randrange(3, 12), dl=0)


def vec_samp(f):
    """Synthetic WAV files only (tones, noise, clicks, full-scale steps; no sample from any real set).  Stimulus as
    per-clock segments, expected values at every y_stb, at checkpoints and for every RAM write (format below)."""
    f.write('# dk_snd_samp known-answer vectors (tools/dk_snd_model.py vec_samp); every field hex unless noted.\n'
            '# Clocks are numbered from 1 (the first rising edge); the inputs of a line apply to the clock edges it\n'
            '# covers and outputs are compared just after an edge.  Lines, by their first letter:\n'
            '# S n por reset dl dl_wr dl_data trig en  hold these inputs for n clocks (n decimal); dl_data matters\n'
            '#                                          only with dl_wr = 1 (n bytes of that value, back to back);\n'
            '#                                          the bench drives pseudo-random dl_data on dl_wr = 0 clocks\n'
            '# B dl_data gap                            one clock with dl_wr = 1 and this byte, then gap (decimal)\n'
            '#                                          clocks with dl_wr = 0; the other inputs as on the last S line\n'
            '# Y clk y y2 act valid err                 y_stb = 1 just after edge clk (decimal) with these values;\n'
            '#                                          y2 = y of the second instance, G0..G2 = %d, %d, %d; y_stb\n'
            '#                                          = 0 after every other edge, y changes only at a y_stb (or\n'
            '#                                          to 0 on a reset or por edge)\n'
            '# C clk valid err act nwr                  just after edge clk: valid, err, act, and nwr (decimal) RAM\n'
            '#                                          writes so far (checkpoints are >= 2 clocks after a write)\n'
            '# W addr data n                            the next n RAM writes (n decimal): addr, addr + 1, ..., all\n'
            '#                                          with data (the order of writes, not their clock, is checked)\n'
            '# E clocks nS nB nY nC nW                  last line: totals (decimal)\n' % SAMP_G_ALT)
    rnd = random.Random(1146)
    g = SampGen(f, rnd)
    m = g.m
    fmt_rand = lambda: bytes(rnd.randrange(256) for _ in range(6))
    lst = lambda n: b'LIST' + n.to_bytes(4, 'little') + bytes(rnd.randrange(256) for _ in range(n))

    def live_y():
        """Tick by tick until a y_stb gives y != 0 (so a later reset's y = 0 is visible)."""
        for _ in range(40):
            g.wait_ticks(1)
            g.hold(8)
            if m.y:
                return
        raise AssertionError('no y != 0 at clock %d' % m.clk)

    def stream_chk(stream, marks, fall=3):
        """dl 0 -> 1, the bytes one by one; marks = {byte index: (tag, err)}: a checkpoint after that byte (and its
        gap) where err must be as given; then dl 1 -> 0."""
        if g.inp['dl']:
            g.hold(1, dl=0)
        g.hold(rnd.randrange(1, 4), dl=1)
        for k, b in enumerate(stream):
            g.byte(b, rnd.randint(0, 2))
            if k in marks:
                g.check(marks[k][0])
                assert m.err == marks[k][1], (k, marks[k], m.err)
        g.hold(fall)
        g.hold(rnd.randrange(3, 8), dl=0)
    # ---- power on; triggers before any download do nothing (valid = 0)
    g.hold(4, por=1)
    g.hold(300, por=0)
    g.hold(40, trig=7)
    g.hold(200, trig=0)
    g.check('por')
    # ---- download A: even length (rsz = 36 + dlen exactly), odd length + RIFF pad byte, extra chunk after data
    walk_a = samp_tone(rnd, 60)
    jump_a = samp_noise(rnd, 37)
    stomp_a = samp_clicks(rnd, 50)
    g.download([samp_wav(walk_a), samp_wav(jump_a, fmt=fmt_rand()), samp_wav(stomp_a, extra=lst(10))],
               tail=bytes([0x52, 0x49, 0x46, 0x46, 0x00, 0x13]), on_rise=True)
    g.check('valid_A')
    # ---- one voice to its end; trig held high for a while (a level, not an edge, must not restart it)
    g.hold(777, trig=1)
    g.hold(9000, trig=1)
    g.hold(100, trig=0)
    g.wait_ticks(62)
    g.check('walk_end')
    # ---- overlapping voices; retrigger of voice 0 mid-play
    g.hold(1500, trig=2)
    g.hold(10, trig=0)
    g.wait_ticks(3)
    g.hold(523, trig=4)
    g.wait_ticks(2)
    g.hold(1, trig=5)
    g.hold(1, trig=4)
    g.wait_ticks(20)
    g.check('overlap')
    g.hold(1, trig=1)                       # voice 0 again while it plays: restarts at the next tick
    g.hold(30, trig=0)
    g.wait_ticks(65)
    g.check('retrigger_end')
    # ---- trig edge on tick - 1, on the tick clock itself, on tick + 1; en dropping on tick + 3, + 7, + 8
    for off, en_off in ((-1, 3), (0, 7), (1, 8)):
        g.to_tick(off)
        g.hold(3, trig=2)
        g.hold(5, trig=0)
        g.wait_ticks(2)
        g.to_tick(en_off)
        g.hold(1, en=0)
        g.hold(2)
        g.check('en_drop')
        g.hold(50, en=1)
        g.wait_ticks(1)
    # ---- a trig edge on the tick clock while pend is already 1 (an edge on tick - 6), with the voice idle, then
    # while it plays: the tick starts the voice and the edge sets pend again, so the next tick restarts it (sample 0
    # twice; file 1's first two samples differ)
    assert m.ram[m.st[1]] != m.ram[m.st[1] + 1]
    for k in range(2):
        if k:
            g.hold(1, trig=2)
            g.hold(1, trig=0)
            g.wait_ticks(5)
        g.to_tick(-6)
        g.hold(2, trig=2)
        g.hold(4, trig=0)
        assert m.pend[1] == 1
        g.hold(1, trig=2)                   # the tick clock
        assert m.pend[1] == 1 and m.act[1] == 1 and m.pos[1] == m.st[1], (m.pend, m.act, m.pos)
        g.hold(5, trig=0)
        g.wait_ticks(1)
        assert m.pend[1] == 0 and m.pos[1] == m.st[1]
        g.wait_ticks(2)
        g.check('pend_tick_edge')
    # ---- trigger while en = 0; en back with trig still high (no edge); then a real edge
    g.hold(100, en=0)
    g.hold(500, trig=4)
    g.wait_ticks(2)
    g.hold(100, en=1)
    g.wait_ticks(2)
    g.check('en0_trig')
    g.hold(1, trig=0)
    g.hold(1, trig=4)
    g.wait_ticks(5)
    g.hold(400, trig=0)
    # ---- dl rising on tick + 7 while voices play (valid = 0 from the next clock stops them); download B: 1, 2 and 3
    # samples (odd lengths with pad bytes, an extra chunk after the 1-sample file)
    g.hold(1, trig=3)
    g.hold(20, trig=0)
    g.wait_ticks(4)
    g.to_tick(7)
    walk_b, jump_b, stomp_b = [0xFF], [0x00, 0x80], [0x7F, 0x81, 0x01]
    g.download([samp_wav(walk_b, extra=lst(3)), samp_wav(jump_b), samp_wav(stomp_b, fmt=fmt_rand())], on_rise=True,
               gaps=(0, 2))
    g.check('valid_B')
    g.hold(1, trig=7)
    g.hold(1, trig=0)
    g.wait_ticks(5)
    g.check('short_files')
    assert m.clk > 340000, m.clk               # acc returns to 0 at clock 327,680 from the power-on por
    # ---- dl rising on tick + 8 while voice 2 plays; download C (full-scale steps for the largest |y|)
    g.hold(1, trig=4)
    g.hold(1, trig=0)
    g.wait_ticks(1)
    g.to_tick(8)
    fs = lambda n: [0x00] * 6 + [0xFF] * 6 + [0x00, 0xFF] * 3
    walk_c = fs(0) + samp_tone(rnd, 82)
    jump_c = fs(0) + samp_noise(rnd, 46)
    stomp_c = fs(0) + samp_clicks(rnd, 63)
    g.download([samp_wav(walk_c), samp_wav(jump_c, extra=lst(1)), samp_wav(stomp_c)], on_rise=False, gaps=(0, 4),
               fall=1)
    g.check('valid_C')
    # ---- all three voices on one clock: full-scale sums (-13,568 and +13,462; the second instance saturates)
    g.hold(1, trig=7)
    g.hold(3, trig=0)
    g.wait_ticks(22)
    g.check('full_scale')
    # ---- reset on the tick clock (no tick), on tick + 1 .. tick + 8 (that output is dropped: no y_stb, y = 0) and on
    # tick + 9 (after the y_stb); each with y != 0 before it
    for off in range(10):
        g.hold(1, trig=1 << (off % 3))
        g.hold(1, trig=0)
        live_y()
        g.to_tick(off)
        drop = 1 <= off <= 8
        assert (m.cnt > 0) == drop, (off, m.cnt)
        g.hold(1, reset=1)
        g.hold(2, reset=0)
        assert m.y == 0
        g.check('reset_tick%d' % off)
    # ---- reset mid-play (voices clear, table kept); trig[1] held high through it restarts voice 1 after it
    g.hold(5, trig=2)
    g.wait_ticks(6)
    g.quiet()
    g.hold(1, reset=1)
    g.hold(2, reset=0)
    g.check('reset_mid_play')
    g.wait_ticks(3)
    g.hold(1, trig=0)
    g.check('first_tick')
    g.hold(1, trig=1)
    g.hold(1, trig=0)
    g.wait_ticks(4)
    g.quiet()
    g.hold(5000, reset=1, trig=5)           # long reset: triggers do nothing
    g.hold(7, trig=0)
    g.hold(1, reset=0)
    g.wait_ticks(2)
    g.check('long_reset')
    # ---- a whole download with reset held at 1 (the parse ignores reset), then reset pulses during another
    g.quiet()
    g.hold(1, reset=1)
    walk_d, jump_d, stomp_d = samp_tone(rnd, 10), samp_noise(rnd, 11), samp_clicks(rnd, 12)
    g.download([samp_wav(walk_d), samp_wav(jump_d), samp_wav(stomp_d)], on_rise=True)
    g.check('dl_in_reset')
    g.hold(1, reset=0)
    g.hold(1, trig=4)
    g.hold(1, trig=0)
    g.wait_ticks(14)
    g.check('valid_D')
    g.quiet()
    walk_e, jump_e, stomp_e = samp_tone(rnd, 20), samp_clicks(rnd, 21), samp_noise(rnd, 22)
    stream = samp_wav(walk_e) + samp_wav(jump_e) + samp_wav(stomp_e)
    g.hold(1, dl=1)
    for k, b in enumerate(stream):
        if k in (5, 50, 51, 140):
            g.quiet()
            g.hold(1, reset=1)
            g.hold(1, reset=0)
        g.byte(b, rnd.randint(0, 2))
    g.hold(2)
    g.hold(5, dl=0)
    g.check('dl_reset_pulses')
    g.hold(1, trig=2)
    g.hold(1, trig=0)
    g.wait_ticks(3)
    # ---- error downloads: each checked byte wrong, in file 0, 1 or 2 (the files before it valid)
    checked = sorted(SAMP_HDR)
    for k, pos in enumerate(checked):
        fi = k % 3
        files = [samp_wav(samp_noise(rnd, rnd.randint(1, 4))) for _ in range(3)]
        bad = bytearray(files[fi])
        good = bad[pos]
        while bad[pos] == good:
            bad[pos] = rnd.randrange(256) if k & 1 else good ^ (1 << rnd.randrange(8))
        files[fi] = bytes(bad)
        if k % 4 == 0:                      # the whole stream after the bad byte (nothing more is written)
            g.download(files, on_rise=bool(k & 2), gaps=(0, 2))
        else:                               # a few bytes after it, then dl falls
            n = sum(len(x) for x in files[:fi]) + pos + 1 + rnd.randint(0, 6)
            g.download([b''.join(files)[:n]], on_rise=bool(k & 2), gaps=(0, 2))
        g.check('bad_byte')
        assert m.err == 1 and m.valid == 0, (pos, m.err, m.valid)
        if k % 6 == 5:                      # a trigger with valid = 0: nothing plays
            g.hold(1, trig=7)
            g.hold(1, trig=0)
            g.wait_ticks(1)
        if k % 5 == 4:                      # a valid download right after an error (first byte on the dl rise)
            g.download([samp_wav(samp_tone(rnd, rnd.randint(2, 5))) for _ in range(3)], on_rise=True, low=1)
            g.check('recover')
            assert m.valid == 1 and m.err == 0
    # dlen = 0; dlen + 36 > rsz (by one) in file 1; wp + dlen = 32,799 (over NMAX; 31 in 15 bits) in file 1
    for files in ([samp_wav([])] * 3,
                  [samp_wav(samp_noise(rnd, 3)), samp_wav(samp_noise(rnd, 9), rsz=36 + 8), samp_wav([1] * 2)],
                  [samp_wav(samp_noise(rnd, 99)), samp_wav(samp_noise(rnd, 4), rsz=SAMP_RSZ_MAX, dlen=32700)]):
        g.download(files, on_rise=False)
        g.check('bad_size')
        assert m.err == 1 and m.valid == 0
    # rsz bounds at fb 7 (checkpoints just after fb 6, 7 and later header bytes): rsz = 0 and 32,761 in file 0, 35
    # in file 1, 36 in file 2 (passes fb 7, fails at fb 43), 65,535 in file 2 with dl falling 3 bytes after fb 7 (a
    # 16-bit rsz + 7 is 6: no match at fb 6 either)
    ok = lambda: samp_wav(samp_noise(rnd, rnd.randint(1, 5)))
    f0, f1 = ok(), ok()
    o2 = len(f0) + len(f1)
    for stream, marks in (
            (samp_wav(samp_noise(rnd, 3), rsz=0) + ok() + ok(), {6: ('rsz_ok', 0), 7: ('rsz_lo', 1)}),
            (samp_wav(samp_noise(rnd, 3), rsz=SAMP_RSZ_MAX + 1) + ok(), {6: ('rsz_ok', 0), 7: ('rsz_hi', 1)}),
            (f0 + samp_wav(samp_noise(rnd, 3), rsz=35), {len(f0) + 6: ('rsz_ok', 0), len(f0) + 7: ('rsz_lo', 1)}),
            (f0 + f1 + samp_wav(samp_noise(rnd, 3), rsz=36),
             {o2 + 7: ('rsz_ok', 0), o2 + 42: ('rsz_ok', 0), o2 + 43: ('rsz_43', 1)}),
            ((f0 + f1 + samp_wav(samp_noise(rnd, 3), rsz=0xFFFF))[:o2 + 11],
             {o2 + 5: ('rsz_ok', 0), o2 + 6: ('rsz_ok', 0), o2 + 7: ('rsz_hi', 1)})):
        stream_chk(stream, marks)
        g.check('rsz_bad')
        assert m.err == 1 and m.valid == 0
    # rsz = 32,760 exactly (accepted): file 0 is 32,768 bytes, its last byte at fb 32,767; 100 samples, then 32,624
    # bytes of another chunk
    walk_r = samp_tone(rnd, 100, amp=100)
    big = samp_wav(walk_r, extra=lst(32616))
    assert len(big) == SAMP_RSZ_MAX + 8
    g.download([big[:144], ('run', [(0x5A, len(big) - 144)]), ok(), ok()], on_rise=False, gaps=(0, 1))
    g.check('rsz_max')
    assert m.valid == 1 and m.ln[0] == 100
    g.hold(1, trig=1)
    g.hold(1, trig=0)
    g.wait_ticks(6)
    g.check('rsz_max')
    # truncated: dl falls inside file 2's data, then exactly after file 1 (fi = 2); err stays 0, valid 0
    tr = [samp_wav(samp_noise(rnd, n)) for n in (5, 6, 7)]
    g.download([b''.join(tr)[:len(tr[0]) + len(tr[1]) + 47]], on_rise=True)
    g.check('truncated')
    assert m.err == 0 and m.valid == 0
    g.download(tr[:2], on_rise=False, fall=0)
    g.check('truncated')
    assert m.err == 0 and m.valid == 0
    g.hold(1, trig=1)
    g.hold(1, trig=0)
    g.wait_ticks(1)
    # ---- a 16,384-byte table: file 2 ends at RAM address 16383 (wp + dlen = NMAX exactly); played to its end
    runs0 = []
    left = 16000
    while left:
        n = min(left, rnd.randint(40, 300))
        runs0.append((rnd.randrange(256), n))
        left -= n
    hdr0 = samp_wav([0] * 16000)[:44]
    walk_f, jump_f, stomp_f = None, samp_tone(rnd, 344), fs(0) + samp_clicks(rnd, 22)
    g.download([hdr0, ('run', runs0), samp_wav(jump_f), samp_wav(stomp_f)], on_rise=True, gaps=0)
    g.check('full_table')
    assert m.valid == 1 and m.st[2] + m.ln[2] == SAMP_NMAX
    g.hold(1, trig=4)
    g.hold(1, trig=0)
    g.wait_ticks(42)
    g.hold(1, trig=3)
    g.hold(1, trig=0)
    g.wait_ticks(4)
    g.hold(3, en=0)
    g.hold(3, en=1)
    g.check('full_table_play')
    # one byte more: wp + dlen = 16,385 at file 1's fb 43
    g.download([hdr0, ('run', runs0), samp_wav(samp_tone(rnd, 385))], on_rise=False, gaps=0)
    g.check('overflow')
    assert m.err == 1 and m.valid == 0
    # ---- recovery, a long play, then por mid-play (clears the table: valid = 0, triggers do nothing)
    walk_g, jump_g, stomp_g = samp_tone(rnd, 30), samp_noise(rnd, 31), samp_clicks(rnd, 32)
    g.download([samp_wav(walk_g), samp_wav(jump_g, extra=lst(4)), samp_wav(stomp_g)], on_rise=True, low=1)
    g.check('recover')
    g.hold(1, trig=7)
    g.hold(1, trig=0)
    g.wait_ticks(10)
    live_y()
    g.to_tick(8)
    assert m.cnt == 1
    g.hold(2, por=1)                        # tick + 8 and + 9: that output is dropped
    g.hold(3, por=0)
    assert m.y == 0
    g.check('por_mid_play')
    g.hold(1, trig=7)
    g.hold(1, trig=0)
    g.wait_ticks(2)
    g.check('por_mid_play')
    walk_h, jump_h, stomp_h = samp_tone(rnd, 6), samp_noise(rnd, 7), samp_clicks(rnd, 8)
    g.download([samp_wav(walk_h), samp_wav(jump_h), samp_wav(stomp_h)], on_rise=False)
    g.hold(1, trig=2)
    g.hold(1, trig=0)
    g.wait_ticks(9)
    for off in (1, 5):                      # por on tick + 1 and tick + 5 (dropped outputs), a new download after it
        g.hold(1, trig=7)
        g.hold(1, trig=0)
        live_y()
        g.to_tick(off)
        assert m.cnt > 0
        g.hold(1, por=1)
        g.hold(2, por=0)
        assert m.y == 0 and m.valid == 0
        g.check('por_tick%d' % off)
        g.download([samp_wav(samp_tone(rnd, 9 + off, amp=110)) for _ in range(3)], on_rise=bool(off & 4))
        g.check('recover')
        assert m.valid == 1
    g.hold(500)
    g.check('end')
    g.flush_w()
    n = g.nlines
    assert g.cov['ymax'] == 128 * sum(SAMP_G) and g.cov.get('sat', 0) >= 2, g.cov
    need = ['pend_tick_edge', 'rsz_lo', 'rsz_hi', 'rsz_43', 'rsz_max', 'rsz_bad', 'por_tick1', 'por_tick5'] + \
        ['reset_tick%d' % k for k in range(10)]
    assert all(g.cov.get(k, 0) for k in need), [k for k in need if not g.cov.get(k, 0)]
    f.write('E %d %d %d %d %d %d\n' % (m.clk, n['S'], n['B'], n['Y'], n['C'], n['W']))
    return g


class CommentWriter:
    """Prefixes every vector line with '// ', so a vector file is also an empty Verilog source: a harness that compiles
    every file it is given can carry it next to the bench."""
    def __init__(self, f):
        self.f = f

    def write(self, text):
        for ln in text.splitlines(True):
            self.f.write('// ' + ln)


VECTORS = dict(dk_snd_noise=vec_noise, dk_snd_invosc=vec_invosc, dk_snd_cvmix=vec_cvmix, dk_snd_555cv=vec_555cv,
               dk_snd_trig=vec_trig, dk_snd_efrc=vec_efrc, dk_snd_wpulse=vec_wpulse, dk_snd_stomp=vec_stomp,
               dk_snd_jump=vec_jump, dk_snd_walk=vec_walk, dk_snd_mix=vec_mix, dk_snd_lim=vec_lim,
               dk_snd_samp=vec_samp, dk_snd_cab=vec_cab)


# ------------------------------------------------------------------------------------------- worked examples
def examples():
    """Worked examples of the leaf modules' first steps."""
    c = build()
    print('== dk_snd_noise: rising 2VF edges from reset (sr, cnt)')
    sr, cnt, seq = 0, 0, []
    for _ in range(14):
        sr, cnt = noise_edge(sr, cnt)
        seq.append('%06X,%d' % (sr, cnt))
    print('  ' + '; '.join(seq))
    print('== dk_snd_cvmix: lat = 1, o = 0 from reset, v after edges 1..3')
    for nm in ('CV_JUMP', 'CV_WALK'):
        v, seq = 0, []
        for _ in range(3):
            v = cvmix_step(v, 1, 0, c[nm])
            seq.append(v)
        print('  %s %s' % (nm, seq))
    print('== dk_snd_invosc: from reset (vc, g) after edges 1..3; 0-based edges where vo changes; period')
    for nm in ('OSC_JUMP', 'OSC_WALK'):
        st, seq, ch, prev = (0, 0), [], [], 0
        for i in range(120000):
            st = invosc_step(st, c[nm])
            if i < 3:
                seq.append(st)
            if st[1] != prev:
                ch.append(i)
            prev = st[1]
        per = [ch[k + 2] - ch[k] for k in range(len(ch) - 2)]
        print('  %s %s; changes %s; periods %s (%.3f Hz)' % (nm, seq, ch[:6], sorted(set(per)), FS / per[-1]))
    print('== dk_snd_555cv: from reset (vc, q) after edges 1..3 at cv = 10/3 V; period between rising edges of q')
    for nm in ('A555_WALK', 'A555_JUMP'):
        for cvv in (V(10.0 / 3), V(2.0), V(4.0)):
            st, seq, rises, prev = (0, 1), [], [], 1
            for i in range(60000):
                st = a555_step(st, cvv, c[nm])
                if i < 3:
                    seq.append(st)
                if st[1] and not prev:
                    rises.append(i)
                prev = st[1]
            pr = sorted(set(rises[k + 1] - rises[k] for k in range(2, len(rises) - 1)))
            print('  %s cv %d: %s; periods %s (%.1f Hz)' % (nm, cvv, seq if cvv == V(10.0 / 3) else '', pr, FS / pr[0]))
    print('== dk_snd_trig: lat = 1 from reset (vt, ve, on) after edges 1..3; on count in 38,400 edges; then lat = 0')
    for nm in ('TRIG_JUMP', 'TRIG_STOMP'):
        st, seq, non = (0, 0, 0), [], 0
        for i in range(38400):
            st = trig_step(st, 1, c[nm])
            non += st[2]
            if i < 3:
                seq.append(st)
        st2, seq2 = st, []
        for _ in range(3):
            st2 = trig_step(st2, 0, c[nm])
            seq2.append(st2)
        print('  %s %s; on for %d edges; after 38,400: %s; then lat = 0: %s' % (nm, seq, non, st, seq2))
    print('== dk_snd_trig: reset, 2 s (384,000 edges) of lat = 0, then lat = 1 (vt, ve, on) for 3 edges')
    for nm in ('TRIG_JUMP',):
        st = (0, 0, 0)
        for _ in range(384000):
            st = trig_step(st, 0, c[nm])
        seq = [st]
        for _ in range(3):
            st = trig_step(st, 1, c[nm])
            seq.append(st)
        print('  %s %s' % (nm, seq))
    print('== dk_snd_efrc: vb = 4.6 V from reset (vf, vout) after edges 1..3; after 9,603; then vb = 0')
    for nm in ('EF_JUMP', 'EF_STOMP'):
        vf, seq = 0, []
        for i in range(9603):
            vf = efrc_step(vf, V(4.6), c[nm])
            if i < 3:
                seq.append((vf, efrc_out(vf, c[nm])))
        last = (vf, efrc_out(vf, c[nm]))
        seq2 = []
        for _ in range(2):
            vf = efrc_step(vf, 0, c[nm])
            seq2.append((vf, efrc_out(vf, c[nm])))
        print('  %s vb %d: %s; after 9,603: %s; then vb = 0: %s' % (nm, V(4.6), seq, last, seq2))
    print('== dk_snd_wpulse: lat = 1, q6 = 0 from reset (vc, vh, vs) after edges 1..3; then one edge with q6 = 1')
    st, seq = (0, 0, 0), []
    for _ in range(3):
        st = wpulse_step(st, 1, 0, c['WPULSE'])
        seq.append(st)
    print('  %s; %s' % (seq, wpulse_step(st, 1, 1, c['WPULSE'])))
    marks = (1, 2, 3, 96000, 96001, 96002, 96003)
    print('== dk_snd_stomp: from reset, noise = floor(i / 48) mod 2 on edge i, lat = 1 after edge 96000')
    s = stomp_reset()
    for i in range(1, 96004):
        s = stomp_step(s, 1 if i > 96000 else 0, (i // 48) & 1)
        if i in marks:
            print('  edge %d: (vt, ve, on) %s vf %d vout %d' % (i, s['tr'], s['vf'], stomp_out(s)))
    print('== dk_snd_jump: from reset, lat = 1 after edge 96000')
    s = jump_reset()
    for i in range(1, 96004):
        s = jump_step(s, 1 if i > 96000 else 0)
        if i in marks:
            print('  edge %d: osc %s cv %d 555 %s trig %s vf %d vout %d' % (i, s['osc'], s['cv'], s['a'], s['tr'], s['vf'],
                                                                         jump_out(s)))
    print('== dk_snd_walk: from reset, lat = 1 after edge 96000')
    s = walk_reset()
    for i in range(1, 96004):
        s = walk_step(s, 1 if i > 96000 else 0)
        if i in marks:
            print('  edge %d: osc %s cv %d 555 %s pulse %s' % (i, s['osc'], s['cv'], s['a'], s['pl']))
    print('== dk_snd_mix: v_stomp = 0.4 V, others 0, dac_y = 0, ce on every 4th edge, from reset')
    st = MIX_RESET
    for i in range(1, 16):
        st = mix_step(st, 1 if i % 4 == 0 else 0, V(0.4), 0, 0, 0, c['MIX'])
        print('  edge %d: acc %d vm %d vh %d vo %d pcm %d stb %d n %d ph %d hs %d yh %d ls %d' % ((i,) + st))
    print('== dk_snd_mix: dac_y = 32768 only, from reset: (vm, vh, vo, hs, yh, ls, pcm) at the first 3 pcm_stb edges')
    st, seq = MIX_RESET, []
    for i in range(1, 16):
        st = mix_step(st, 1 if i % 4 == 0 else 0, 0, 0, 0, 32768, c['MIX'])
        if st[5]:
            seq.append(st[1:4] + st[8:11] + (st[4],))
    print('  %s' % seq)


    print('== dk_snd_cab: from reset, x = 1000 for one sample, then 0: (v0, acc1, v1, acc2, v2, y) per sample')
    s, tr = cab_reset(), []
    for i in range(8):
        cab_step(s, 1000 if i == 0 else 0, tr)
    for i, t in enumerate(tr):
        print('  sample %d: v0 %d acc1 %d v1 %d acc2 %d v2 %d y %d' % ((i + 1,) + t))
    assert tr[0] == (4096000, 1089437380608000, 4058471, 671164682173438, 2500283, 610)


# --------------------------------------------------------------------------------------------------- report
def show_consts():
    c = build()
    print('FS = %.0f Hz (ce_au), %.0f Hz (ce); V32 = volts * 2^26' % (FS, FS48))
    for nm in ('V5', 'VD', 'VCL', 'VBE', 'VBE_EF', 'VOH555', 'VNOISE', 'VCLAMP'):
        print('  %-8s = %d' % (nm, globals()[nm]))
    for title, d in c.items():
        print(title)
        for k, v in d.items():
            if k.startswith('_'):
                print('  (%s = %s)' % (k[1:], v))
            else:
                print('  %-8s = %d' % (k, v))


def main():
    if '--list' in sys.argv:
        print(' '.join(sorted(VECTORS)))
        return
    if '--vectors' in sys.argv:
        i = sys.argv.index('--vectors')
        mod, fn = sys.argv[i + 1], sys.argv[i + 2]
        if mod not in VECTORS:
            sys.exit('no vectors for %s (have: %s)' % (mod, ' '.join(sorted(VECTORS))))
        with open(fn, 'w') as f:
            VECTORS[mod](CommentWriter(f))
        return
    if '--chain' in sys.argv:
        arg = lambda k, d: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d
        chain_run(arg('--chain', None), arg('--stim', None), int(arg('--ticks', '480000')),
                  int(arg('--vf2-phase', '5')), arg('--wav', None))
        return
    show_consts()
    if '--examples' in sys.argv:
        examples()


if __name__ == '__main__':
    main()
