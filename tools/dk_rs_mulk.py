#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_mulk.py -- reference model and known-answer vectors of dk_rs_mulk (rtl/dk/dk_rs_mulk.v):
y = floor(x * k / 2^sh) on the full signed product, taken mod 2^36 as a signed 36-bit value.

    python3 -I dk_rs_mulk.py --vectors V.txt     the corners (every x of X_CORNERS with every k of K_CORNERS and every
                                                 sh of SH_CORNERS) then N_RANDOM random (x, k, sh)
    python3 -I dk_rs_mulk.py --selftest          spot checks
"""
import random
import sys

X_CORNERS = [-(1 << 35), (1 << 35) - 1, -1, 0, 1, -2, (1 << 34), -(1 << 34) - 1]
K_CORNERS = [0, 1, (1 << 18) - 1, 1 << 17, 131072, 53137]
SH_CORNERS = [0, 1, 17, 18, 24, 36, 54, 63]
N_RANDOM = 100000


def mulk(x, k, sh):
    """The 36-bit signed result of floor(x * k / 2^sh) (Python >> on an int is floor)."""
    y = ((x * k) >> sh) & ((1 << 36) - 1)
    return y - (1 << 36) if y >> 35 else y


def rows():
    out = []
    for x in X_CORNERS:
        for k in K_CORNERS:
            for sh in SH_CORNERS:
                out.append((x, k, sh))
    rnd = random.Random(0x6d756c6b)
    for i in range(N_RANDOM):
        w = rnd.choice([36, 36, 34, 30, 20, 8])           # operand widths of every size, the full width most often
        x = rnd.randrange(-(1 << (w - 1)), 1 << (w - 1))
        k = rnd.randrange(0, 1 << 18) if i % 3 else rnd.choice([0, 1, (1 << 18) - 1, rnd.randrange(0, 1 << 18)])
        sh = rnd.randrange(0, 64) if i % 2 else rnd.choice([16, 18, 19, 20, 21, 22, 24, 25, 28, 29, 30, 31, 33, 35, 36])
        out.append((x, k, sh))
    return out


def vectors(path):
    with open(path, 'w') as f:
        f.write('# dk_rs_mulk vectors.  Row: x k sh | y (x, y 36-bit two\'s complement hex; k 18-bit hex; sh decimal); '
                'y = floor(x * k / 2^sh) mod 2^36\n')
        for x, k, sh in rows():
            f.write('%09x %05x %d %09x\n' % (x & ((1 << 36) - 1), k, sh, mulk(x, k, sh) & ((1 << 36) - 1)))


def selftest():
    ok = True
    big = -(1 << 35) * ((1 << 18) - 1)                    # the most negative product, low 36 bits = 2^35
    for (x, k, sh), want in [((-3, 1, 1), -2), ((5, 3, 1), 7), ((-(1 << 35), (1 << 18) - 1, 0), -(1 << 35)),
                             ((-(1 << 35), (1 << 18) - 1, 63), big >> 63), ((-1, 1, 63), -1),
                             ((1, (1 << 18) - 1, 63), 0), ((7, 131072, 18), 3), ((-7, 131072, 18), -4)]:
        got = mulk(x, k, sh)
        if got != want:
            print('FAIL mulk(%d, %d, %d) = %d, want %d' % (x, k, sh, got, want))
            ok = False
    for x in range(-1000, 1000):
        if mulk(x, 131072, 18) != x >> 1:
            print('FAIL mulk(x, 131072, 18) != x >>> 1 at %d' % x)
            ok = False
            break
    print('dk_rs_mulk selftest: %s' % ('PASS' if ok else 'FAIL'))
    return ok


def main():
    a = sys.argv[1:]
    if a[:1] == ['--vectors'] and len(a) == 2:
        vectors(a[1])
    elif a == ['--selftest']:
        sys.exit(0 if selftest() else 1)
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == '__main__':
    main()
