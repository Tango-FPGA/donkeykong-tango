#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_expl.py -- reference model for dk_rs_snd_expl: the two Radar Scope explosion circuits (TRS2-03-SOU),
Donkey Kong's stomp topology with other parts.  dk_snd_trig (the latch-triggered one-shot and envelope) and the diode-OR
of the envelope (one 1SS53) and the noise (two 1SS53s) into an emitter follower with its RC output (dk_snd_efrc).

    E1  enemy explosion, 6H Q1 SOUND1, noise = counter QB: RPU1 10K, C31 1 uF, R32 10K, R31 100K, R30 10K, C30 10 uF;
        Tr4: R29 4.7K, R28 150, C29 1 uF, R27 10K, R26 5.1K
    E2  my-ship explosion, 6H Q2 SOUND2, noise = counter QC: RPU2 10K, C20 1 uF, R9 10K, R8 100K, R7 10K, C19 22 uF;
        Tr1: R6 4.7K, R5 750, C18 1 uF, R4 2K, R3 5.1K

    python3 -I dk_rs_snd_expl.py --selftest
    python3 -I dk_rs_snd_expl.py --vectors OUT.txt
    python3 -I dk_rs_snd_expl.py --examples
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402

INST = dict(E1=('TRIG_E1', 'EF_E1'), E2=('TRIG_E2', 'EF_E2'))


def reset():
    return dict(tr=(0, 0, 0), vf=0)


def step(s, lat, noise, inst):
    c = cm.build()
    tn, en = INST[inst]
    vn = cm.VNOISE if noise else 0
    vb = max(s['tr'][1] - cm.VD, vn - 2 * cm.VD)
    return dict(tr=cm.trig_step(s['tr'], lat, c[tn]), vf=cm.efrc_step(s['vf'], vb, c[en]))


def out(s, inst):
    return cm.efrc_out(s['vf'], cm.build()[INST[inst][1]])


def row(s, inst):
    tr = s['tr']
    return '%s %s %d %s %s' % (cm.h32(tr[0]), cm.h32(tr[1]), tr[2], cm.h32(s['vf']), cm.h32(out(s, inst)))


def noise_seq(rnd, n_):
    out_, v, left = [], 0, 0
    for _ in range(n_):
        if left == 0:
            v ^= 1
            left = rnd.randrange(48, 1600)
        left -= 1
        out_.append(v)
    return out_


def vectors(path):
    """Both instances side by side, each with its own latch and noise.  One row per ce_au edge; reset at two random
    edges (both instances)."""
    rnd = random.Random(211)
    n_ = 600000
    l1 = cm.game_latch(n_, 150000, 19008, 30000)
    l2 = cm.game_latch(n_, 260000, 19008, 60000)
    for i in range(500000, 501000):           # fast toggling: the clamp branches of the trigger
        l1[i] = l2[i] = (i // 37) & 1
    n1, n2 = noise_seq(rnd, n_), noise_seq(rnd, n_)
    rs = cm.resets(rnd, n_, 2)
    s1, s2 = reset(), reset()
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_expl vectors.  Row per ce_au edge: rst lat1 noise1 lat2 noise2 | E1: vt ve on vf vout | '
                'E2: vt ve on vf vout (after the edge; hex = 32-bit two\'s complement)\n')
        for i in range(n_):
            r = 1 if i in rs else 0
            s1 = reset() if r else step(s1, l1[i], n1[i], 'E1')
            s2 = reset() if r else step(s2, l2[i], n2[i], 'E2')
            f.write('%d %d %d %d %d %s %s\n' % (r, l1[i], n1[i], l2[i], n2[i], row(s1, 'E1'), row(s2, 'E2')))


def example(inst):
    """From reset: noise = floor(i / 48) mod 2 on edge i (from 1), lat = 0 on edges 1..96000 and 1 after."""
    s = reset()
    rec = {}
    for i in range(1, 96000 + 192001):
        s = step(s, 1 if i > 96000 else 0, (i // 48) & 1, inst)
        if i in (1, 2, 3, 96000, 96001, 96002, 96003, 96000 + 9600, 96000 + 192000):
            rec[i] = (s['tr'], s['vf'], out(s, inst))
    return rec


def selftest():
    ok = True
    # The E2 trigger and follower equal Donkey Kong's stomp ones except the envelope capacitor (C19 22 uF vs 3.3 uF).
    c = cm.build()
    for k, v in dict(K_T1=139792, SH_T1=29, K_T0=139774, SH_T0=28, K_CL1=139774, SH_CL1=28, G_T1=131072).items():
        if c['TRIG_E2'][k] != v:
            print('FAIL TRIG_E2 %s' % k)
            ok = False
    for k, v in dict(K_ON=256645, SH_ON=25, G_ON=237098, K_OFF=226533, G_E=226069).items():
        if c['EF_E2'][k] != v:
            print('FAIL EF_E2 %s' % k)
            ok = False
    # Behaviour: a latch rise turns the transistor on for about 28 ms, which pulls the envelope down through Rc2
    # (E1 R30 C30 0.1 s, E2 R7 C19 0.22 s); the envelope then recharges through Rc1 + Rc2 (E1 1.1 s, E2 2.42 s).
    for inst, taud, tau in (('E1', 10e3 * 10e-6, 110e3 * 10e-6), ('E2', 10e3 * 22e-6, 110e3 * 22e-6)):
        rec = example(inst)
        on_edges = 0
        s = reset()
        for i in range(1, 96000 + 192001):
            s = step(s, 1 if i > 96000 else 0, 0, inst)
            if i > 96000 and s['tr'][2]:
                on_edges += 1
        ve_end = rec[96000 + 192000][0][1] / cm.VS
        ve0 = rec[96000][0][1] / cm.VS           # the envelope at the latch rise (charging since reset)
        ve_on = ve0 * pow(2.718281828, -on_edges / cm.FS / taud)
        want = 5.0 - (5.0 - ve_on) * pow(2.718281828, -(192000 - on_edges) / cm.FS / tau)
        print('%s: on for %d edges (%.1f ms), envelope %.3f V -> about %.3f V; ve 1 s after the rise %.3f V (RC '
              'estimate %.3f V)' % (inst, on_edges, 1000.0 * on_edges / cm.FS, ve0, ve_on, ve_end, want))
        if abs(ve_end - want) > 0.02 or not 5000 < on_edges < 6000:
            ok = False
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def examples():
    for inst in ('E1', 'E2'):
        print('== %s: (vt, ve, on), vf, vout' % inst)
        for i, (tr, vf, vo) in sorted(example(inst).items()):
            print('  edge %d: (%d, %d, %d), %d, %d' % (i, tr[0], tr[1], tr[2], vf, vo))


if __name__ == '__main__':
    if '--selftest' in sys.argv:
        sys.exit(0 if selftest() else 1)
    if '--vectors' in sys.argv:
        vectors(sys.argv[sys.argv.index('--vectors') + 1])
        sys.exit(0)
    if '--examples' in sys.argv:
        examples()
        sys.exit(0)
    print(__doc__)
