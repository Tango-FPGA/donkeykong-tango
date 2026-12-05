#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_s7.py -- reference models for dk_rs_snd_s7out (the SOUND7 output network) and dk_rs_snd_s7 (the whole
SOUND7 circuit, 6H Q7, TRS2-03-SOU; labelled as a buzzer-type sound on the sheet).

    CD4049 3C oscillator (two inverters): R62 2K (R), R61 20K (Rp), C54 1 uF (about 254 Hz)
    CV network: oscillator -> R63 130 -> junction (R60 10K to ground) -> R59 1.2K -> CV pin 11 with C50 3.3 uF
    NE556 3B half B: R50 47K, R51 27K, C48 33 nF; RESET pin 10 on SOUND7 (LS05 2I, R35 1K pull-up); output pin 9
        -> R41 1K -> Tr8 base
    CD4049 3A oscillator (three inverters): R48 18K (R), R49 3.3M (Rp), C47 22 uF (about 1.36 Hz); the first
        inverter's output -> R47 10K -> Tr9 base (emitter follower, collector +5 V)
    output network: Tr9 emitter -> R46 1K -> C45 22 uF (node C) -> R45 1K -> node M; D10 from M to Tr8's collector,
        C44 68 nF from that collector to ground; M -> C46 1 uF -> R43 5.1K -> output, R44 3.9K to ground; R42 to the
        mix

The slow oscillator charges C45 while its output is high; Tr8 chops node M at the 556 rate (M pulled to one diode drop
while the 556 output is high, M follows C45 through D10 and C44's 68 us charge while it is low); C46 / R43 / R44 remove
the DC.  With SOUND7 = 0 the 556 is held reset (output low): Tr8 stays off and M only follows C45's slow changes,
which C46 blocks.

    python3 -I dk_rs_snd_s7.py --selftest
    python3 -I dk_rs_snd_s7.py --vectors-s7out OUT.txt
    python3 -I dk_rs_snd_s7.py --vectors OUT.txt
    python3 -I dk_rs_snd_s7.py --examples
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402

P = cm.PARTS


# -------------------------------------------------------------------------------------------- dk_rs_snd_s7out
def s7out_consts():
    r46, r45 = P['R46'], P['R45']
    ve = 5.0 - 0.7                     # Tr9 emitter while the oscillator output is high (VBE_EF)
    vd = 0.4                           # D10 (the 1SS53 drop VD)
    return dict(VE_HI=cm.V(ve),
                K_45C=cm.krc(r46 * P['C45']),
                K_45P=cm.krc(cm.par(r46, r45) * P['C45']), T_45P=cm.V((ve * r45 + vd * r46) / (r45 + r46)),
                K_45D=cm.krc(r45 * P['C45']),
                K_44=cm.krc(r45 * P['C44']),
                K_46=cm.krc((P['R43'] + P['R44']) * P['C46']),
                G_44=cm.coef(P['R44'] / (P['R43'] + P['R44'])))


SO = s7out_consts()


def s7out_step(st, hi, q8, c=SO):
    """st = (v45, v44, vh, vo).  hi = 1 while the slow oscillator's output is high (5 V); q8 = 1 while Tr8 conducts.
    All right-hand sides use the OLD registers."""
    v45, v44, vh, _ = st
    ton = hi and c['VE_HI'] > v45
    if q8 and v45 > cm.VD:
        v45n = cm.step(v45, c['T_45P'], c['K_45P']) if ton else cm.step(v45, cm.VD, c['K_45D'])
    else:
        v45n = cm.step(v45, c['VE_HI'], c['K_45C']) if ton else v45
    if q8:
        v44n = 0
    elif v45 - cm.VD > v44:
        v44n = cm.step(v44, v45 - cm.VD, c['K_44'])
    else:
        v44n = v44
    m = min(v45, cm.VD) if q8 else min(v45, v44 + cm.VD)
    return (v45n, v44n, cm.step(vh, m, c['K_46']), cm.mul(m - vh, c['G_44']))


# ----------------------------------------------------------------------------------------------- dk_rs_snd_s7
def s7_reset():
    return dict(fm=(0, 0), cv=0, a=(0, 1), lfo=(0, 0), so=(0, 0, 0, 0))


def s7_step(s, en):
    """One ce_au edge, en = SOUND7.  While en = 0 the 556 half takes its reset values (vc 0, q 1) and Tr8 sees q AND
    en = 0."""
    c = cm.build()
    o = 0 if s['fm'][1] else 1
    hi = 0 if s['lfo'][1] else 1
    q8 = s['a'][1] & en
    return dict(fm=cm.invosc_step(s['fm'], c['OSC_FM']), cv=cm.cvmix_step(s['cv'], 0, o, c['CV_7']),
                a=cm.a555_step(s['a'], s['cv'], c['A555_7']) if en else (0, 1),
                lfo=cm.invosc_step(s['lfo'], c['OSC_LFO']), so=s7out_step(s['so'], hi, q8))


def s7_out(s):
    return s['so'][3]


def s7_row(s):
    so = s['so']
    return '%s %d %s %s %d %s %d %s %s %s %s' % (
        cm.h32(s['fm'][0]), s['fm'][1], cm.h32(s['cv']), cm.h32(s['a'][0]), s['a'][1], cm.h32(s['lfo'][0]),
        s['lfo'][1], cm.h32(so[0]), cm.h32(so[1]), cm.h32(so[2]), cm.h32(so[3]))


# ------------------------------------------------------------------------------------------------- vectors
def vectors_s7out(path):
    rnd = random.Random(241)
    n_ = 400000
    hi = cm.latch_pattern(rnd, n_, 70000)
    q8, q, left = [], 0, 200
    for i in range(n_):
        if left == 0:
            q ^= 1
            left = rnd.choice([40, 120, 300, 700, 1, 2, 5]) if not 300000 <= i < 330000 else 30000
        left -= 1
        q8.append(q)
    rs = cm.resets(rnd, n_, 3)
    st = (0, 0, 0, 0)
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_s7out vectors.  Row per ce_au edge: rst hi q8 | v45 v44 vh vo (after the edge)\n')
        for i in range(n_):
            r = 1 if i in rs else 0
            st = (0, 0, 0, 0) if r else s7out_step(st, hi[i], q8[i])
            f.write('%d %d %d %s %s %s %s\n' % (r, hi[i], q8[i], cm.h32(st[0]), cm.h32(st[1]), cm.h32(st[2]),
                                                cm.h32(st[3])))


def vectors(path):
    """SOUND7 on for 1.5 s, off for 0.5 s, on again in short and long bursts; resets at two random edges."""
    rnd = random.Random(251)
    n_ = 900000
    en = [1 if (20000 <= i < 308000 or 404000 <= i < 420000 or 500000 <= i < 850000) else 0 for i in range(n_)]
    for i in range(600000, 601000):
        en[i] = (i // 23) & 1
    rs = cm.resets(rnd, n_, 2)
    s = s7_reset()
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_s7 vectors.  Row per ce_au edge: rst en | fm_vc fm_g cv a_vc a_q lfo_vc lfo_g v45 v44 '
                'vh vout (after the edge)\n')
        for i in range(n_):
            r = 1 if i in rs else 0
            s = s7_reset() if r else s7_step(s, en[i])
            f.write('%d %d %s\n' % (r, en[i], s7_row(s)))


# ------------------------------------------------------------------------------------------------- checks
def selftest():
    ok = True
    c = cm.build()
    # 556 half B = Donkey Kong's walk 556; frequency range over the CV swing.
    for cvv in (c['CV_7']['T00'], c['CV_7']['T01']):
        st, prev, rises = (0, 1), 1, []
        for i in range(40000):
            st = cm.a555_step(st, cvv, c['A555_7'])
            if st[1] and not prev:
                rises.append(i)
            prev = st[1]
        per = rises[-1] - rises[-2]
        print('556 half B at CV %.3f V: %d edges per period (%.0f Hz)' % (cvv / cm.VS, per, cm.FS / per))
    # Run 3 s with SOUND7 on: the output is a chopped tone whose envelope follows the 1.36 Hz oscillator.
    s = s7_reset()
    peak, vmax, vmin = 0, -1 << 40, 1 << 40
    env = []
    win = 0
    for i in range(3 * 192000):
        s = s7_step(s, 1)
        v = s7_out(s)
        win = max(win, abs(v))
        if i % 9600 == 9599:
            env.append(win / cm.VS)
            win = 0
        if i > 192000:
            peak = max(peak, abs(v))
            vmax, vmin = max(vmax, s['so'][0]), min(vmin, s['so'][0])
    print('SOUND7 on: |vout| peak %.3f V; C45 between %.3f and %.3f V' % (peak / cm.VS, vmin / cm.VS, vmax / cm.VS))
    print('  50 ms peak envelope (V):', ' '.join('%.2f' % e for e in env[:40]))
    if not 0.5 < peak / cm.VS < 3.0:
        ok = False
    # MAME's network for comparison (RCINTEGRATE with R1 = R2 = R46, R3 = 0: C45 charges towards the emitter through
    # R46 and discharges through R46 + R45 when the input is low; the output is C45 x (556 output low) x SOUND7, no
    # C44, then the same C46 / R43 / R44 coupling).
    kc, kd = cm.krc(P['R46'] * P['C45']), cm.krc((P['R46'] + P['R45']) * P['C45'])
    s = s7_reset()
    v45m, vhm, pkm = 0, 0, 0
    for i in range(3 * 192000):
        hi = 0 if s['lfo'][1] else 1
        q8 = s['a'][1]
        m = 0 if q8 else v45m
        vom = cm.mul(m - vhm, SO['G_44'])
        vhm = cm.step(vhm, m, SO['K_46'])
        v45m = cm.step(v45m, SO['VE_HI'], kc) if hi else cm.step(v45m, 0, kd)
        s = s7_step(s, 1)
        if i > 192000:
            pkm = max(pkm, abs(vom))
    import math
    print('MAME-style network on the same oscillators: |vout| peak %.3f V; the sheet\'s network is %+.1f dB against it'
          % (pkm / cm.VS, 20 * math.log10(peak / pkm)))
    # SOUND7 off: after the start transient the output stays below 5 mV.
    s = s7_reset()
    late = 0
    for i in range(4 * 192000):
        s = s7_step(s, 0)
        if i > 3 * 192000:
            late = max(late, abs(s7_out(s)))
    print('SOUND7 off: |vout| peak in the 4th second %.4f V' % (late / cm.VS))
    if late > cm.V(0.005):
        ok = False
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def examples():
    print('== dk_rs_snd_s7out: hi = 1, q8 = 0 from reset (v45, v44, vh, vo) after edges 1..3; then q8 = 1 for 2')
    st = (0, 0, 0, 0)
    for _ in range(3):
        st = s7out_step(st, 1, 0)
        print('  ', st)
    for _ in range(2):
        st = s7out_step(st, 1, 1)
        print('  ', st)
    print('== after 9,600 edges with hi = 1, q8 = 0, then 3 with q8 = 1 and 3 with q8 = 0')
    st = (0, 0, 0, 0)
    for _ in range(9600):
        st = s7out_step(st, 1, 0)
    print('  ', st)
    for q in (1, 1, 1, 0, 0, 0):
        st = s7out_step(st, 1, q)
        print('   q8 %d' % q, st)
    print('== dk_rs_snd_s7: en = 1 from reset; (fm_vc, fm_g), cv, (a_vc, a_q), (lfo_vc, lfo_g), (v45, v44, vh, vout)')
    s = s7_reset()
    for i in range(1, 19204):
        s = s7_step(s, 1)
        if i in (1, 2, 3, 19200, 19201, 19202, 19203):
            print('  edge %d: (%d, %d), %d, (%d, %d), (%d, %d), %s' % (
                i, s['fm'][0], s['fm'][1], s['cv'], s['a'][0], s['a'][1], s['lfo'][0], s['lfo'][1], s['so']))
    print('== s7out constants')
    for k in sorted(SO):
        print('  %-6s = %s' % (k, SO[k]))


if __name__ == '__main__':
    a = sys.argv
    if '--selftest' in a:
        sys.exit(0 if selftest() else 1)
    if '--vectors-s7out' in a:
        vectors_s7out(a[a.index('--vectors-s7out') + 1])
        sys.exit(0)
    if '--vectors' in a:
        vectors(a[a.index('--vectors') + 1])
        sys.exit(0)
    if '--examples' in a:
        examples()
        sys.exit(0)
    print(__doc__)
