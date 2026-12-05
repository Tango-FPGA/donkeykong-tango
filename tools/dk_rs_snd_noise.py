#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_noise.py -- reference model for dk_rs_snd_noise: the Radar Scope explosion noise source (TRS2-03-SOU:
3 x LS164 IC15-17 at 3E/3F/3G clocked by 2VF, LS86 2F XOR of bit 10 and bit 23, LS05 2I with R64 into the serial
input; the XOR clocks the LS161 2E, whose /CLR is SOUND6 through LS05 2I with R36; QB -> enemy explosion, QC -> my-ship
explosion).  The shift register is Donkey Kong's dk_snd_noise; the counter adds the SOUND6 clear.

Per clock (no ce_au):  reset -> sr = 0, cnt = 0, vf2_q = 0.  Else vf2_q <= vf2; on a rising 2VF edge (vf2 = 1, OLD
vf2_q = 0) sr shifts as in dk_snd_noise and cnt counts on the XOR's rise; then, if sou6 = 0, cnt <= 0 (the clear wins).
qb = cnt[1], qc = cnt[2].

    python3 -I dk_rs_snd_noise.py --selftest
    python3 -I dk_rs_snd_noise.py --vectors OUT.txt
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402


class Noise:
    def __init__(self):
        self.sr, self.cnt, self.vq = 0, 0, 0

    def edge(self, reset, vf2, sou6):
        if reset:
            self.sr, self.cnt, self.vq = 0, 0, 0
            return
        if vf2 and not self.vq:
            self.sr, self.cnt = cm.noise_edge(self.sr, self.cnt)
        self.vq = vf2
        if not sou6:
            self.cnt = 0

    def qb(self):
        return (self.cnt >> 1) & 1

    def qc(self):
        return (self.cnt >> 2) & 1


def vectors(path):
    """One row per clock edge: inputs held at that edge, outputs after it.  vf2 has random half periods (mostly 1..6
    clocks, sometimes 40, then 3,072-clock halves at the end); sou6 has long random holds and some fast toggling;
    reset at four random edges."""
    rnd = random.Random(201)
    n_ = 400000
    m = Noise()
    vf2, left, sou6, sleft = 0, 3, 1, 5000
    rs = cm.resets(rnd, n_, 4)
    with open(path, 'w') as f:
        f.write('# dk_rs_snd_noise vectors.  Row per clock edge: reset vf2 sou6 | sr cnt qb qc (after the edge)\n')
        for i in range(n_):
            if left == 0:
                vf2 ^= 1
                left = rnd.choice([1, 1, 2, 3, 4, 6, 6, 6, 40]) if i < 380000 else 3072
            left -= 1
            if sleft == 0:
                sou6 ^= 1
                sleft = rnd.choice([1, 2, 7, 300, 4000, 30000]) if sou6 == 0 else rnd.choice([3, 900, 20000, 60000])
            sleft -= 1
            r = 1 if i in rs else 0
            m.edge(r, vf2, sou6)
            f.write('%d %d %d %06x %x %d %d\n' % (r, vf2, sou6, m.sr, m.cnt, m.qb(), m.qc()))


def selftest():
    ok = True
    m = Noise()
    seq = []
    for _ in range(16):                       # rising 2VF edges, two clocks each, sou6 = 1
        m.edge(0, 0, 1)
        m.edge(0, 1, 1)
        seq.append((m.sr, m.cnt))
    want = [(0x000001, 0), (0x000003, 0), (0x000007, 0)]
    if seq[:3] != want or seq[10] != (0x0007FF, 1):
        print('FAIL first edges', ['%06X,%d' % s for s in seq[:12]])
        ok = False
    m2 = Noise()                              # the same with sou6 = 0: sr identical, cnt stays 0
    for k in range(16):
        m2.edge(0, 0, 0)
        m2.edge(0, 1, 0)
        if m2.sr != seq[k][0] or m2.cnt != 0:
            ok = False
    # statistics: qb and qc duty over 2^20 2VF edges (sou6 = 1)
    m3 = Noise()
    nb = nc = 0
    tot = 1 << 18
    for _ in range(tot):
        m3.edge(0, 0, 1)
        m3.edge(0, 1, 1)
        nb += m3.qb()
        nc += m3.qc()
    print('first 2VF edges (sr, cnt):', '; '.join('%06X,%d' % s for s in seq[:14]))
    print('qb duty %.3f, qc duty %.3f over %d 2VF edges' % (nb / tot, nc / tot, tot))
    if not (0.45 < nb / tot < 0.55 and 0.45 < nc / tot < 0.55):
        ok = False
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    if '--selftest' in sys.argv:
        sys.exit(0 if selftest() else 1)
    if '--vectors' in sys.argv:
        vectors(sys.argv[sys.argv.index('--vectors') + 1])
        sys.exit(0)
    print(__doc__)
