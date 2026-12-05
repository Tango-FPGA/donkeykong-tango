#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_mix.py -- reference model for dk_rs_snd_mix: the Radar Scope resistor mixer (TRS2-03-SOU: R14 laser,
R25 enemy explosion, R2 my-ship explosion, R42 SOUND7, R1 DAC through VR3, all 10K, into one node), the TV-audio stage
(Tr9 2SC1815 with R11 43K, R12 100K, R13 1K, R34 150, C32 33 uF: the same stage and values as Donkey Kong's Q3, which
MAME 0.264 models for both boards) and the 48 kHz PCM out.

Structure and fixed point follow dk_snd_mix (rtl/dk/dk_snd_mix.v, tools/dk_snd_model.py); the differences:
  * five sources, each through 10K plus its own Thevenin resistance (output divider; for the DAC the VR3 wiper), into
    the node, loaded by the stage's input (3.6K, Donkey Kong's value for the same stage).  The node voltage is the
    exact superposition: weight_i = (1 / (R_i + Rth_i)) / Y, Y = sum of 1 / (R_j + Rth_j) + 1 / 3.6K.  The four
    effects are weighted on every ce_au edge as they are summed; the DAC at the 48 kHz step.
  * no node capacitor (Donkey Kong's C159 has no counterpart), so the node is not low-passed.
  * the output high-pass is MAME's radarscp one, 1K and 33 uF (4.8 Hz).
  * level: pcm x 45 / 8 is MAME radarscp's output level for the music (the DAC path), as Donkey Kong's pcm x 45 / 8 is
    MAME dkong's.  MAME's mixer has ideal sources, VR3 as a plain 0.35 gain and a 10K load (rF); TRIM equals MAME's DAC
    node weight over this model's, the Q3-stage gain and shelves are Donkey Kong's (same stage), and the output scale
    is MAME radarscp's (3 x route 0.7 instead of 3.41 x 0.9).  The effects then sit against the music as the sheet's
    circuits give them.

    python3 -I dk_rs_snd_mix.py --selftest
    python3 -I dk_rs_snd_mix.py --vectors OUT.txt
    python3 -I dk_rs_snd_mix.py --examples
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402

P, D = cm.PARTS, cm.DEVICE
SRC = ('laser', 'ex1', 'ex2', 's7', 'dac')
RMIX = dict(laser=P['R14'], ex1=P['R25'], ex2=P['R2'], s7=P['R42'], dac=P['R1'])


def node_weights():
    th = cm.thevenin()
    g = {k: 1.0 / (RMIX[k] + th[k]) for k in SRC}
    y = sum(g.values()) + 1.0 / D['RF_MIX']
    w = {k: g[k] / y for k in SRC}
    w_dac = D['VR3_POS'] * w['dac']
    w_mame = (1.0 / P['R1']) / (5.0 / P['R1'] + 1.0 / D['MAME_RF'])
    return w, w_dac, D['VR3_POS'] * w_mame, y


F_REF = 400.0          # the music reference frequency of the level anchor


def lp1(f, r, c):
    return 1.0 / math.sqrt(1.0 + (2 * math.pi * f * r * c) ** 2)


def hp1(f, r, c):
    return 1.0 / math.sqrt(1.0 + (1.0 / (2 * math.pi * f * r * c)) ** 2)


def mame_ratio(f):
    """MAME 0.264: radarscp / dkong output level for the same DAC signal at f.  dkong: VR2 0.90, node weight
    (1/47K) / (4/47K + 1/10K), C159 0.1 uF at the node (its source resistance 47K/4 || 10K), the EZV20 high-pass
    (1K, 4.7 uF), output 3.41 x route 0.9; radarscp: VR2 0.35, node weight 1/6, output CRFILTER (1K, 33 uF), 3 x
    route 0.7.  The coupling capacitor and the Q3-stage model are the same in both and cancel."""
    rdk = 1.0 / (4.0 / 47e3 + 1.0 / 10e3)
    dkg = 0.90 * (1.0 / 47e3) * rdk * lp1(f, rdk, 0.1e-6) * hp1(f, 1e3, 4.7e-6) * 3.41 * 0.9
    rsg = 0.35 / 6.0 * hp1(f, 1e3, 33e-6) * 3.0 * 0.7
    return rsg / dkg


def kv(ks):
    return ks[0] / 2.0 ** ks[1]


def consts():
    """Level anchor: the DAC-to-pcm gain of this mixer over Donkey Kong's dk_snd_mix, at F_REF, equals MAME's
    radarscp / dkong ratio there.  Donkey Kong's chain at F_REF: K_VR2 x G_NODE x its C159 pole (C159 against
    47K/4 || 3.6K) x its output high-pass x G_PCM; this one: W_DAC x its output high-pass x G_PCM.  The coupling
    capacitor and the two shelves are the same in both and cancel."""
    dkm = cm.dk.mix_consts()
    dv = cm.dk.DV
    w, w_dac, w_dac_mame, _ = node_weights()
    W_DAC = cm.coef(w_dac)
    rdk = cm.par(47e3 / 4.0, dv['RF_MIX'])
    g_dk = (kv((dkm['K_VR2'], dkm['SH_VR2'])) * kv((dkm['G_NODE'], dkm['SH_NODE'])) * lp1(F_REF, rdk, 0.1e-6)
            * hp1(F_REF, dv['R_OUT'], dv['C_OUT']) * kv((dkm['G_PCM'], dkm['SH_PCM'])))
    g_rs1 = kv(W_DAC) * hp1(F_REF, D['R_OUT'], D['C_OUT'])
    gpcm = mame_ratio(F_REF) * g_dk / g_rs1
    go = cm.coef(gpcm)
    gls = cm.coef(go[0] / 2.0 ** go[1] * (1.0 - dv['LS_B']))
    # the same constant expressed against MAME radarscp's own scale (Q3 gain x output scale x 8 / 45)
    abs_trim = gpcm / (dv['G_AMP'] * D['OUT_SCALE'] / cm.VS * dv['PCM_ATTEN'])
    c = dict(W_L=cm.coef(w['laser']), W_E1=cm.coef(w['ex1']), W_E2=cm.coef(w['ex2']), W_S7=cm.coef(w['s7']),
             W_DAC=W_DAC, DAC_V=dkm['DAC_V'],
             K_A=cm.krc(D['R_AMP'] * D['C_AMP'], cm.FS48), K_O=cm.krc(D['R_OUT'] * D['C_OUT'], cm.FS48),
             K_HS=(dkm['K_HS'], dkm['SH_HS']), C_HS=(dkm['C_HS'], dkm['SH_CHS']), K_LS=(dkm['K_LS'], dkm['SH_LS']),
             G_PCM=go, G_LS=gls, _trim_vs_mame_rs=abs_trim, _mame_ratio_db=20 * math.log10(mame_ratio(F_REF)),
             _node_trim=w_dac_mame / w_dac)
    return c


MC = consts()
RESET = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)


def mix_step(st, ce, vl, ve1, ve2, vs7, dac_y, c=MC):
    """One ce_au edge.  st = (acc, vm, vh, vo, pcm, stb, n, ph, hs, yh, ls).  ce = 1 on every 4th ce_au edge, only
    where ph = 0."""
    acc, vm, vh, vo, pcm, _, n_, ph, hs, yh, ls = st
    s = acc + cm.mul(vl, c['W_L']) + cm.mul(ve1, c['W_E1']) + cm.mul(ve2, c['W_E2']) + cm.mul(vs7, c['W_S7'])
    if ce:
        nn = (s >> 2) + cm.mul(dac_y * c['DAC_V'], c['W_DAC'])
        return (0, vm, vh, vo, pcm, 0, nn, 1, hs, yh, ls)
    if ph == 1:
        return (s, n_, cm.step(vh, n_, c['K_A']), vo, pcm, 0, n_, 2, hs, yh, ls)
    if ph == 2:
        a = vm - vh
        vo2 = cm.step(vo, a, c['K_O'])
        d = (vo2 - a) - hs
        return (s, vm, vh, vo2, pcm, 0, n_, 3, hs + cm.mul(d, c['K_HS']), hs + cm.mul(d, c['C_HS']), ls)
    if ph == 3:
        ls2 = cm.step(ls, yh, c['K_LS'])
        p = cm.mul(yh, c['G_PCM']) - cm.mul(ls2, c['G_LS'])
        p = max(-32768, min(32767, p))
        return (s, vm, vh, vo, p, 1, n_, 0, hs, yh, ls2)
    return (s, vm, vh, vo, pcm, 0, n_, 0, hs, yh, ls)


def h(x):
    return cm.h32(x)


def row(st):
    return '%s %s %s %s %s %s %s %04x %d' % (h(st[1]), h(st[2]), h(st[3]), h(st[8]), h(st[9]), h(st[10]),
                                             h(st[6]), st[4] & 0xFFFF, st[5])


def vectors(path):
    """Inputs: the four effects from their models with game-like triggers, and a random DAC tune; then stretches of
    full-scale steps (+4.9 / -0.5 V on every effect, then +-20 V, the one stretch where pcm saturates), and DAC steps.
    ce on every 4th edge (i mod 4 = 3); resets at two random edges."""
    import dk_rs_snd_expl as ex
    import dk_rs_snd_laser as la
    import dk_rs_snd_s7 as s7
    import dk_rs_snd_noise as nz
    import dk_snd_dac_model as dac            # donkeykong-tango tools/, on sys.path through dk_rs_snd_common
    rnd = random.Random(261)
    n_ = 480000
    l0 = cm.game_latch(n_, 76800, 19008, 5000)
    l1 = cm.game_latch(n_, 150000, 19008, 30000)
    l2 = cm.game_latch(n_, 260000, 19008, 60000)
    rs = cm.resets(rnd, n_, 2)
    sl, s1, s2, s7s = la.laser_reset(), ex.reset(), ex.reset(), s7.s7_reset()
    noi = nz.Noise()
    dm = dac.Model()
    code, p27, y = 0, 1, 0
    st = RESET
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_mix vectors.  Row per ce_au edge: rst ce v_laser v_ex1 v_ex2 v_s7 dac_y(5 hex) | vm vh vo '
                'hs yh ls n pcm(4 hex) pcm_stb (after the edge)\n')
        for i in range(n_):
            ce = 1 if i % 4 == 3 else 0
            vl, v1, v2, v7 = la.laser_out(sl), ex.out(s1, 'E1'), ex.out(s2, 'E2'), s7.s7_out(s7s)
            if 400000 <= i < 410000:
                vl = v1 = v2 = v7 = cm.V(4.9) if (i // 300) & 1 else cm.V(-0.5)
            if 410000 <= i < 420000:
                vl = v1 = v2 = v7 = cm.V(20.0) if (i // 300) & 1 else cm.V(-20.0)
            r = 1 if i in rs else 0
            st = RESET if r else mix_step(st, ce, vl, v1, v2, v7, y)
            assert -(1 << 35) <= st[0] < 1 << 35 and all(-(1 << 31) <= st[k] < 1 << 31 for k in (1, 2, 3, 6, 8, 9, 10))
            f.write('%d %d %s %s %s %s %05x %s\n' % (r, ce, h(vl), h(v1), h(v2), h(v7), y & 0xFFFFF, row(st)))
            for _ in range(128):
                noi.edge(0, ((i * 128) // 3072) & 1, 1)
            sl = la.laser_step(sl, l0[i], 1)
            s1 = ex.step(s1, l1[i], noi.qb(), 'E1')
            s2 = ex.step(s2, l2[i], noi.qc(), 'E2')
            s7s = s7.s7_step(s7s, 1 if 100000 <= i < 300000 else 0)
            if ce:
                if i % 16 == 3:
                    code = rnd.choice([0, 255, rnd.randrange(256), code, 128])
                if i % 40000 == 3:
                    p27 = 1 - p27
                if 440000 <= i < 460000:
                    code, p27 = (255 if (i // 400) & 1 else 0), 1
                y = dm.step(code, p27)


def tone_gain(stepfn, reset, f0, which, amp_v=1.0, n_=96000):
    """Peak |pcm| over the last half of n_ ce_au edges for a sine of amp_v volts at f0 on one input (dac: dac_y
    units with 65,536 = 5 V)."""
    st = reset
    pk = 0
    for i in range(n_):
        ce = 1 if i % 4 == 3 else 0
        x = math.sin(2 * math.pi * f0 * i / cm.FS)
        st = stepfn(st, ce, x)
        if i > n_ // 2 and st[5]:
            pk = max(pk, abs(st[4]))
    return pk


def selftest():
    ok = True
    c = MC
    w, w_dac, w_dac_mame, y = node_weights()
    print('node weights (node volts per source volt), ours vs MAME (ideal sources, rF 10K: 1/6 each):')
    for k in SRC:
        print('  %-5s %.5f (%+.2f dB vs MAME)' % (k, w[k], 20 * math.log10(w[k] * 6)))
    print('  DAC incl. VR3 0.35: %.5f, MAME %.5f (%+.2f dB)' % (w_dac, w_dac_mame, 20 * math.log10(w_dac / w_dac_mame)))
    print('G_PCM against MAME radarscp\'s own scale (Q3 gain x 3 x 0.7 x 8/45): x %.4f (%+.2f dB)' % (
        c['_trim_vs_mame_rs'], 20 * math.log10(c['_trim_vs_mame_rs'])))
    # Mid-band music level against Donkey Kong's chain: a DAC sine at f0 (half scale) through both mixers.
    dk = cm.dk
    dkc = dk.mix_consts()
    for f0 in (200.0, 400.0, 1000.0):
        a = 0.5 * 65536 / 5.0       # 0.5 V
        prs = tone_gain(lambda st, ce, x: mix_step(st, ce, 0, 0, 0, 0, int(a * x)), RESET, f0, 'dac')
        pdk = tone_gain(lambda st, ce, x: dk.mix_step(st, ce, 0, 0, 0, int(a * x), dkc), dk.MIX_RESET, f0, 'dac')
        mame = mame_ratio(f0)
        if f0 == F_REF and abs(20 * math.log10(prs / pdk / mame)) > 0.15:
            ok = False
        print('DAC sine %4.0f Hz, 0.5 V: pcm peak RS %5d, DK %5d: RS/DK %+.2f dB (MAME radarscp/dkong %+.2f dB)'
              % (f0, prs, pdk, 20 * math.log10(prs / pdk), 20 * math.log10(mame)))
    # DC on an effect input decays away (no DC at the output).
    st = RESET
    for i in range(192000):
        st = mix_step(st, 1 if i % 4 == 3 else 0, cm.V(2.0), 0, 0, 0, 0)
    print('constant 2 V on the laser input: pcm after 1 s = %d' % st[4])
    if abs(st[4]) > 40:
        ok = False
    for k in ('W_L', 'W_E1', 'W_E2', 'W_S7', 'W_DAC', 'K_A', 'K_O', 'G_PCM', 'G_LS'):
        if not (1 << 17) <= c[k][0] < (1 << 18):
            ok = False
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def examples():
    for k in sorted(MC):
        print('  %-6s = %s' % (k, MC[k]))
    print('== v_ex2 = 0.4 V, the other inputs 0, ce every 4th edge from reset: (acc, vm, vh, vo, hs, yh, ls, n, pcm, '
          'stb) after edges 1..11')
    st = RESET
    for i in range(1, 12):
        st = mix_step(st, 1 if i % 4 == 0 else 0, 0, 0, cm.V(0.4), 0, 0)
        print('  edge %d: acc %d vm %d vh %d vo %d hs %d yh %d ls %d n %d pcm %d stb %d ph %d' % (
            i, st[0], st[1], st[2], st[3], st[8], st[9], st[10], st[6], st[4], st[5], st[7]))
    print('== dac_y = 32768 alone: (vm, vh, vo, hs, yh, ls, pcm) at the first three pcm_stb edges')
    st = RESET
    k = 0
    for i in range(1, 40):
        st = mix_step(st, 1 if i % 4 == 0 else 0, 0, 0, 0, 0, 32768)
        if st[5] and k < 3:
            k += 1
            print('  ', (st[1], st[2], st[3], st[8], st[9], st[10], st[4]))


if __name__ == '__main__':
    a = sys.argv
    if '--selftest' in a:
        sys.exit(0 if selftest() else 1)
    if '--vectors' in a:
        vectors(a[a.index('--vectors') + 1])
        sys.exit(0)
    if '--examples' in a:
        examples()
        sys.exit(0)
    print(__doc__)
