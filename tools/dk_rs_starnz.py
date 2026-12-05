#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_starnz.py -- reference model for dk_rs_starnz: the star-enable noise (TRS2-03-SOU option circuit, Tr10
2SC2320 reverse-biased junction from -5 V through R67 3.3M, C55 68 nF into a 4049UB with R68 3.3M feedback, a second
4049UB and an LS04 2D to P4-1 "Noise" = CPU P10-1 STAREN) as a clock-enabled random telegraph.

The squared-up output of band-limited white noise crosses its threshold at random times; the model is a fair coin
drawn every 2^DIVW clocks from a 23-bit maximal-length LFSR (x^23 + x^18 + 1), so the output keeps its value with
probability 1/2 at each draw: mean time between changes 2 x 2^DIVW clocks (DIVW 8: 20.8 us, 48,000 changes a
second on average).

    python3 -I tools/dk_rs_starnz.py --selftest
    python3 -I tools/dk_rs_starnz.py --vectors OUT.txt [--divw N] [--edges N]
"""
import sys

SEED = 1
N_EDGES = 1 << 20


class StarNz:
    def __init__(self, divw=8):
        self.divw = divw
        self.div = 0
        self.s = SEED

    def staren(self):
        return self.s & 1

    def edge(self, reset):
        if reset:
            self.div = 0
            self.s = SEED
            return
        m = (1 << self.divw) - 1
        if self.div == m:
            fb = ((self.s >> 22) ^ (self.s >> 17)) & 1
            self.s = ((self.s << 1) | fb) & 0x7FFFFF
        self.div = (self.div + 1) & m


def run(path=None, divw=8, n_edges=N_EDGES):
    m = StarNz(divw)
    rows = []
    last = None
    for n in range(1, n_edges + 1):
        reset = 1 if n <= 4 or (n_edges > 200000 and 100000 <= n < 100003) else 0
        m.edge(reset)
        cur = (reset, m.staren())
        if cur != last:
            rows.append((n,) + cur)
            last = cur
    if path:
        with open(path, 'w') as fh:
            fh.write('# dk_rs_starnz change-list vectors, DIVW=%d.  Row: edge n (1-based), reset held at that edge, '
                     'staren after it; a row whenever a field changes.  Reset at edges 1-4 and 100000-100002.\n'
                     % divw)
            for r in rows:
                fh.write('%d %d %d\n' % r)
    return rows


def selftest():
    ok = True
    m = StarNz(8)
    seq = []
    for n in range(4 * 256):
        before = m.staren()
        m.edge(0)
        if m.staren() != before or n % 256 == 255:
            seq.append((n + 1, m.staren(), m.s))
    # the first draws: the LFSR steps on edges 256, 512, 768, 1024 (div was 255 before each)
    exp = [(256, 0, 0x2), (512, 0, 0x4), (768, 0, 0x8), (1024, 0, 0x10)]
    if seq != exp:
        print('first steps', [(a, b, hex(c)) for a, b, c in seq], 'expected', exp)
        ok = False
    # period of x^23 + x^18 + 1 is maximal: check the register never repeats its seed within a short window and
    # that the bit stream is balanced over 2^20 draws
    s, ones, changes, prev = SEED, 0, 0, SEED & 1
    for _ in range(1 << 20):
        fb = ((s >> 22) ^ (s >> 17)) & 1
        s = ((s << 1) | fb) & 0x7FFFFF
        ones += s & 1
        changes += (s & 1) != prev
        prev = s & 1
        if s == SEED:
            print('LFSR repeated early')
            ok = False
            break
    frac, cfrac = ones / float(1 << 20), changes / float(1 << 20)
    print('2^20 draws: ones %.4f, changes %.4f per draw' % (frac, cfrac))
    if abs(frac - 0.5) > 0.01 or abs(cfrac - 0.5) > 0.01:
        ok = False
    rows = run(None)
    print('vector rows', len(rows))
    print('selftest', 'PASS' if ok else 'FAIL')
    return ok


def main(argv):
    if '--vectors' in argv:
        divw = int(argv[argv.index('--divw') + 1]) if '--divw' in argv else 8
        n = int(argv[argv.index('--edges') + 1]) if '--edges' in argv else N_EDGES
        run(argv[argv.index('--vectors') + 1], divw, n)
        return 0
    return 0 if selftest() else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
