#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_laser.py -- reference models for dk_rs_snd_lpulse (the laser pulse network and output coupling) and
dk_rs_snd_laser (the whole laser circuit, 6H Q0 SOUND0, its 556 enabled by 6H Q6 SOUND6), TRS2-03-SOU.

The circuit is Donkey Kong's walk with other parts and three topology changes: no latch input on the 556's CV
network; the 556 half has its RESET pin on SOUND6 (LS05 2I with R36 pull-up); no capacitor across R15.
    CD4049 3C oscillator (two inverters): R57 4.3K (R), R58 43K (Rp), C53 3.3 uF
    CV network: oscillator -> R56 12K -> junction (R55 10K to ground) -> R54 1.2K -> CV pin 3 with C51 3.3 uF
    NE556 3B half A: R52 47K, R53 27K, C49 10 nF; output pin 5 -> R37 1K -> Tr6 base
    pulse network: /SOUND0 -> LS05 2I (R39 1K pull-up) -> R18 4.7K -> C22 47 uF -> node P (D5 and 10K to ground)
                   -> R38 1K -> Tr6 collector -> C33 4.7 uF -> R16 5.6K -> output, R15 5.6K to ground; R14 to the mix

    python3 -I dk_rs_snd_laser.py --selftest
    python3 -I dk_rs_snd_laser.py --vectors-lpulse OUT.txt
    python3 -I dk_rs_snd_laser.py --vectors OUT.txt
    python3 -I dk_rs_snd_laser.py --examples
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402

P = cm.PARTS


# ------------------------------------------------------------------------------------------- dk_rs_snd_lpulse
def lpulse_consts(rl=None):
    """G_N / K_N indexed [lat][q], K_CL indexed [lat]; K_HP, G_DIV.  rl: the resistor from P to ground (sheet 10K;
    MAME's model has 1K)."""
    rl0 = P['RL'] if rl is None else rl
    c = {}
    for lat in (0, 1):
        rs = (P['R39'] + P['R18']) if lat else P['R18']
        c['K_CL%d' % lat] = cm.krc(rs * P['C22'])
        for q in (0, 1):
            r = cm.par(rl0, P['R38']) if q else rl0
            c['K_N%d%d' % (lat, q)] = cm.krc((rs + r) * P['C22'])
            c['G_N%d%d' % (lat, q)] = cm.coef(r / (rs + r))
    c['K_HP'] = cm.krc((P['R15'] + P['R16']) * P['C33'])
    c['G_DIV'] = cm.coef(P['R15'] / (P['R15'] + P['R16']))
    return c


LP = lpulse_consts()


def lpulse_step(st, lat, q, c=LP):
    """st = (vc, vh, vs): C22, C33, the output (R15 junction).  q = 1 while Tr6 conducts."""
    vc, vh, _ = st
    us = cm.V5 if lat else 0
    p = cm.mul(us - vc, c['G_N%d%d' % (lat, q)])
    if p < -cm.VCL:
        p = -cm.VCL
        vc2 = cm.step(vc, us + cm.VCL, c['K_CL%d' % lat])
    else:
        vc2 = cm.step(vc, us, c['K_N%d%d' % (lat, q)])
    vq = 0 if q else p
    hp = vq - vh
    return (vc2, cm.step(vh, vq, c['K_HP']), cm.mul(hp, c['G_DIV']))


# -------------------------------------------------------------------------------------------- dk_rs_snd_laser
def laser_reset():
    return dict(osc=(0, 0), cv=0, a=(0, 1), pl=(0, 0, 0))


def laser_step(s, lat, en):
    """One ce_au edge.  lat = SOUND0, en = SOUND6.  Every part reads the others' OLD registers.  While en = 0 the 556
    half takes its reset values (vc 0, q 1) and its output seen by Tr6 is low (q AND en)."""
    c = cm.build()
    o = 0 if s['osc'][1] else 1
    q6 = s['a'][1] & en
    return dict(osc=cm.invosc_step(s['osc'], c['OSC_L']), cv=cm.cvmix_step(s['cv'], 0, o, c['CV_L']),
                a=cm.a555_step(s['a'], s['cv'], c['A555_L']) if en else (0, 1),
                pl=lpulse_step(s['pl'], lat, q6))


def laser_out(s):
    return s['pl'][2]


def laser_row(s):
    return '%s %d %s %s %d %s %s %s' % (cm.h32(s['osc'][0]), s['osc'][1], cm.h32(s['cv']), cm.h32(s['a'][0]),
                                        s['a'][1], cm.h32(s['pl'][0]), cm.h32(s['pl'][1]), cm.h32(s['pl'][2]))


# ------------------------------------------------------------------------------------------------- vectors
def vectors_lpulse(path):
    rnd = random.Random(221)
    n_ = 300000
    lat = cm.latch_pattern(rnd, n_, 20000)
    for i in range(150000, 151500):          # fast toggling: the clamp branch
        lat[i] = (i // 41) & 1
    q6, q, left = [], 1, 200
    for _ in range(n_):
        if left == 0:
            q ^= 1
            left = rnd.choice([150, 200, 240, 300, 600, 1, 3])
        left -= 1
        q6.append(q)
    rs = cm.resets(rnd, n_, 3)
    st = (0, 0, 0)
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_lpulse vectors.  Row per ce_au edge: rst lat q | vc vh vs (after the edge)\n')
        for i in range(n_):
            r = 1 if i in rs else 0
            st = (0, 0, 0) if r else lpulse_step(st, lat[i], q6[i])
            f.write('%d %d %d %s %s %s\n' % (r, lat[i], q6[i], cm.h32(st[0]), cm.h32(st[1]), cm.h32(st[2])))


def vectors(path):
    """SOUND0 pulses of 99 ms every 0.4 s, SOUND6 on in long stretches (with a few short drops), resets at two
    random edges."""
    rnd = random.Random(231)
    n_ = 500000
    lat = cm.game_latch(n_, 76800, 19008, 5000)
    en = [1 if (30000 <= i < 250000 or i >= 300000) else 0 for i in range(n_)]
    for i in (100000, 100001, 120000, 400003):
        en[i] = 0
    for i in range(420000, 421000):
        en[i] = (i // 29) & 1
    rs = cm.resets(rnd, n_, 2)
    s = laser_reset()
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_laser vectors.  Row per ce_au edge: rst lat en | osc_vc osc_g cv a_vc a_q vc vh vout '
                '(after the edge)\n')
        for i in range(n_):
            r = 1 if i in rs else 0
            s = laser_reset() if r else laser_step(s, lat[i], en[i])
            f.write('%d %d %d %s\n' % (r, lat[i], en[i], laser_row(s)))


# ------------------------------------------------------------------------------------------------- checks
def selftest():
    ok = True
    c = cm.build()
    # CV network = Donkey Kong's walk CV network at lat = 0 (same R55/R45, R56/R46, R54/R44, C51/C29).
    if (c['CV_L']['K0'], c['CV_L']['T00'], c['CV_L']['T01']) != (190698, 149040317, 199942064):
        print('FAIL CV_L')
        ok = False
    # 555 half A: frequency at the two CV targets (fixed-point, from rising edges of q).
    for cvv in (c['CV_L']['T00'], c['CV_L']['T01']):
        st, prev, rises = (0, 1), 1, []
        for i in range(20000):
            st = cm.a555_step(st, cvv, c['A555_L'])
            if st[1] and not prev:
                rises.append(i)
            prev = st[1]
        per = rises[-1] - rises[-2]
        print('556 half A at CV %.3f V: %d edges per period (%.0f Hz)' % (cvv / cm.VS, per, cm.FS / per))
    # lpulse: latch rise with Tr6 off: P jumps to 5 V x RL / (R39 + R18 + RL) and decays with (R39 + R18 + RL) C22.
    st = (0, 0, 0)
    st = lpulse_step(st, 1, 0)
    p0 = cm.mul(cm.V5, LP['G_N10']) / cm.VS
    want = 5.0 * 10.0 / 15.7
    print('lpulse: P after a latch rise %.4f V (circuit %.4f V); output after one edge %.4f V' % (
        p0, want, st[2] / cm.VS))
    if abs(p0 - want) > 1e-4:
        ok = False
    # MAME's model (RL = 1K) for comparison: the pulse amplitude and its decay.
    lm = lpulse_consts(rl=1e3)
    print('MAME RL 1K: P after a latch rise %.4f V (%.1f dB below the sheet), decay %.2f s (sheet %.2f s)' % (
        cm.mul(cm.V5, lm['G_N10']) / cm.VS, 20 * __import__('math').log10(want / (5.0 * 1 / 6.7)),
        6.7e3 * 47e-6, 15.7e3 * 47e-6))
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def examples():
    print('== dk_rs_snd_lpulse: lat = 1, q = 0 from reset, (vc, vh, vs) after edges 1..3; then one edge with q = 1')
    st = (0, 0, 0)
    for _ in range(3):
        st = lpulse_step(st, 1, 0)
        print('  ', st)
    print('  ', lpulse_step(st, 1, 1))
    print('== dk_rs_snd_laser: from reset, lat = 0 and en = 1 on edges 1..96000, lat = 1 after (osc (vc, g), cv,'
          ' 555 (vc, q), pulse (vc, vh, vout))')
    s = laser_reset()
    for i in range(1, 96004):
        s = laser_step(s, 1 if i > 96000 else 0, 1)
        if i in (1, 2, 3, 96000, 96001, 96002, 96003):
            print('  edge %d: (%d, %d), %d, (%d, %d), (%d, %d, %d)' % (
                i, s['osc'][0], s['osc'][1], s['cv'], s['a'][0], s['a'][1], s['pl'][0], s['pl'][1], s['pl'][2]))
    print('== the same with en = 0 throughout: edges 96001..96003')
    s = laser_reset()
    for i in range(1, 96004):
        s = laser_step(s, 1 if i > 96000 else 0, 0)
        if i > 96000:
            print('  edge %d: (%d, %d), %d, (%d, %d), (%d, %d, %d)' % (
                i, s['osc'][0], s['osc'][1], s['cv'], s['a'][0], s['a'][1], s['pl'][0], s['pl'][1], s['pl'][2]))
    print('== lpulse constants')
    for k in sorted(LP):
        print('  %-6s = %s' % (k, LP[k]))


if __name__ == '__main__':
    a = sys.argv
    if '--selftest' in a:
        sys.exit(0 if selftest() else 1)
    if '--vectors-lpulse' in a:
        vectors_lpulse(a[a.index('--vectors-lpulse') + 1])
        sys.exit(0)
    if '--vectors' in a:
        vectors(a[a.index('--vectors') + 1])
        sys.exit(0)
    if '--examples' in a:
        examples()
        sys.exit(0)
    print(__doc__)
