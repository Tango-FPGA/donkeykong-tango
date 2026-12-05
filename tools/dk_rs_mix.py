#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_mix.py -- reference model for dk_rs_mix: the Radar Scope pixel select.  Where the colour PROMs are disabled
(pen 00, dk_colour pen_off = 1) the 4066 switches put the background on the output: a star dot (red) when STAREN is
on, a radar dot in the grid colour when the grid is enabled, else the blue background level.  Elsewhere the PROM
colour.  The result is a 10-bit pen for dk_rs_colour_dac (0-255 PROM code, 256 + blue level, 512 + aref, 520 star).
MAME 0.264 radarscp_scanline / radarscp_draw_background (dkong_v.cpp:794-850) make the same choice: the background
pen replaces a pixel whose two colour bits are 00; a dot is a star if D7 and the star enable are 1, a grid dot if D7
is 0 and the grid signal is 1, else the blue level.

    python3 -I tools/dk_rs_mix.py --selftest
    python3 -I tools/dk_rs_mix.py --vectors OUT.txt
"""
import random
import sys

N_ROWS = 4096


def pen_of(pen_off, code, radar_n, star_n, staren, grid_sig, aref, blue_level):
    if not pen_off:
        return code & 0xFF
    if not star_n and staren:
        return 520
    if not radar_n and grid_sig:
        return 512 | (aref & 7)
    return 256 | (blue_level & 0xFF)


class Mix:
    def __init__(self):
        self.pen = 0

    def edge(self, reset, ce, *ins):
        if reset:
            self.pen = 0
        elif ce:
            self.pen = pen_of(*ins)


def stimulus(n=N_ROWS, seed=0x52530201):
    """Rows of (reset, ce, pen_off, code, radar_n, star_n, staren, grid_sig, aref, blue_level).  radar_n and
    star_n are never both 0 (dk_rs_radar decodes one or the other)."""
    rnd = random.Random(seed)
    rows = [(1, 0, 0, 0, 1, 1, 0, 0, 0, 0), (1, 1, 1, 0x55, 0, 1, 1, 1, 5, 0x80)]
    for i in range(n):
        dot = rnd.getrandbits(2)            # 0 none, 1 radar, 2 star, 3 none
        radar_n = 0 if dot == 1 else 1
        star_n = 0 if dot == 2 else 1
        rows.append((1 if i == n // 2 else 0, 1 if rnd.getrandbits(2) else 0, rnd.getrandbits(1),
                     rnd.getrandbits(8), radar_n, star_n, rnd.getrandbits(1), rnd.getrandbits(1),
                     rnd.getrandbits(3), rnd.getrandbits(8)))
    return rows


def run(path=None):
    m = Mix()
    out = []
    for n, r in enumerate(stimulus(), 1):
        m.edge(r[0], r[1], *r[2:])
        out.append((n,) + r + (m.pen,))
    if path:
        with open(path, 'w') as fh:
            fh.write('# dk_rs_mix vectors: edge n, inputs at that edge (reset ce pen_off code radar_n star_n staren '
                     'grid_sig aref blue_level; code and blue_level hex), then pen after it (hex)\n')
            for r in out:
                fh.write('%d %d %d %d %02X %d %d %d %d %d %02X | %03X\n' % r)
    return out


def selftest():
    ok = True
    cases = [
        ((0, 0xA7, 0, 1, 1, 1, 6, 0x10), 0x0A7),        # PROM pixel: the code, whatever the dots
        ((1, 0xA7, 1, 1, 1, 1, 6, 0x10), 0x110),        # pen 00, no dot: blue level 0x10
        ((1, 0xA7, 0, 1, 1, 1, 2, 0x10), 0x202),        # radar dot, grid on, aref 2 (7C80 = 0x0A): green
        ((1, 0xA7, 0, 1, 1, 0, 2, 0x10), 0x110),        # radar dot, grid off: blue
        ((1, 0xA7, 1, 0, 1, 0, 2, 0x10), 0x208),        # star dot, STAREN 1: the star pen (520)
        ((1, 0xA7, 1, 0, 0, 1, 2, 0x10), 0x110),        # star dot, STAREN 0: blue
    ]
    for ins, exp in cases:
        got = pen_of(*ins)
        if got != exp:
            print(ins, '->', hex(got), 'expected', hex(exp))
            ok = False
    rows = run(None)
    print('vector rows', len(rows))
    print('selftest', 'PASS' if ok else 'FAIL')
    return ok


def main(argv):
    if '--vectors' in argv:
        run(argv[argv.index('--vectors') + 1])
        return 0
    return 0 if selftest() else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
