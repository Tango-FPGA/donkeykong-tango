#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""gen_dk_rs_colour_dac.py -- writes dk_rs_colour_dac.v, the Radar Scope (TRS02) table from dk_rs_mix's 10-bit pen
to 8-bit RGB, and is its reference model.

Pens (dk_rs_mix's index space):
    0..255    a colour-PROM pixel: the 3-3-2 code dk_colour outputs ({r, g, b}, 7/7/3 = brightest)
    256..511  the blue background, level 0..255 (dk_rs_bg blue_level)
    512..519  the grid, 512 + aref (aref = the 7C80 latch, plain D0..D2: bit 0 red, 1 green, 2 blue, 1 = lit)
    520       a star
    521..1023 unused (black)

The circuit (TRS02-CPU sheet): the 2J / 2K MB7052 outputs drive 220 / 470 / 1K (red, green)
and 470 / 220 (blue) into nodes pulled up from LS04 outputs (J1 closed: R10 470 red, R4 470 green, R6 680 blue),
complementary darlingtons on red and green, an emitter follower on blue.  The sheet's values equal MAME 0.264's
radarscp_net_info.  What the sheet leaves open follows MAME 0.264 (dkong_v.cpp radarscp_palette): compute_res_net
(src/emu/video/resnet.cpp) transliterated in MAME's order, the background, grid and star pens from MAME's dummy
nets, and palette_t::normalize_range(0, 519) (src/lib/util/palette.cpp:503-536).

    python3 -I tools/gen_dk_rs_colour_dac.py --out [PATH.v]    write the Verilog table (default rtl/dk/dk_rs_colour_dac.v)
    python3 -I tools/gen_dk_rs_colour_dac.py --check [PATH.v]  exit 1 if PATH.v (same default) differs from what
                                                               would be written
    python3 -I tools/gen_dk_rs_colour_dac.py --vectors PATH    known-answer list: pen r g b (hex), 1024 rows
    python3 -I tools/gen_dk_rs_colour_dac.py --selftest [--dk rtl/dk/dk_colour_dac.v]
        (--dk: also check this compute_res_net against the DK table, built with MAME's dkong_net_info)
"""
import os
import sys

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'rtl', 'dk', 'dk_rs_colour_dac.v'))

# ---------------------------------------------------------------- compute_res_net, literally
TTL_VOL, TTL_VOH = 0.05, 4.0
AMP_DARL, AMP_EMIT = 'darl', 'emit'


def compute_res_net(inputs, ch, net):
    """net: dict(vbias='5V'|'TTL', vin='TTL_OUT'|'VCC', ch=[(amp, rbias, rgnd, [R0, R1, ...]) x 3]).
    VCC 5 V, SANYO EZV20 monitor, per-channel amplifier."""
    amp, rbias, rgnd, res = net['ch'][ch]
    vcc = 5.0
    vbias = 5.0 if net['vbias'] == '5V' else TTL_VOH
    if net['vin'] == 'VCC':
        vol, voh, opencol, ttlhres = 0.0, vcc, 0, 0.0
    else:                                   # TTL_OUT (MB7052)
        vol, voh, opencol, ttlhres = TTL_VOL, TTL_VOH, 0, 50.0
    minout, cut = (0.7, 0.0) if amp == AMP_DARL else (0.0, 0.7)
    rtotal = 0.0
    v = 0.0
    for i, r in enumerate(res):                     # low inputs
        if r != 0.0 and not ((inputs >> i) & 1):
            rtotal += 1.0 / r
            v += vol / r
    if rbias != 0.0:
        rtotal += 1.0 / rbias
        v += vbias / rbias
    if rgnd != 0.0:
        rtotal += 1.0 / rgnd
    if net['vin'] == 'TTL_OUT':
        # C: v / rTotal with rTotal == 0 is NaN (or inf); NaN > vOH is false.  Only a positive finite quotient can
        # switch the high inputs off.
        if rtotal != 0.0 and v / rtotal > voh:
            opencol = 1
    for i, r in enumerate(res):                     # high inputs
        if r != 0.0 and ((inputs >> i) & 1):
            if not opencol:
                rtotal += 1.0 / (r + ttlhres)
                v += voh / (r + ttlhres)
    rtotal = 1.0 / rtotal
    v *= rtotal
    v = max(minout, v - cut)
    v = vcc - v                                     # SANYO EZV20
    v = max(0.0, v - 0.7)
    v = min(v, vcc - 2 * 0.7)
    v = v / (vcc - 1.4)
    v = v * vcc
    return int(v * 255 / vcc + 0.4)


RADARSCP_NET = dict(vbias='TTL', vin='TTL_OUT', ch=[(AMP_DARL, 470.0, 0.0, [1000.0, 470.0, 220.0]),
                                                     (AMP_DARL, 470.0, 0.0, [1000.0, 470.0, 220.0]),
                                                     (AMP_EMIT, 680.0, 0.0, [470.0, 220.0])])
BCK_NET = dict(vbias='TTL', vin='TTL_OUT', ch=[(AMP_DARL, 470.0, 4700.0, []), (AMP_DARL, 470.0, 4700.0, []),
                                                (AMP_EMIT, 470.0, 4700.0, [])])
STARS_NET = dict(vbias='5V', vin='TTL_OUT', ch=[(AMP_DARL, 4700.0, 470.0, []), (AMP_DARL, 1.0, 0.0, []),
                                                 (AMP_EMIT, 1.0, 0.0, [])])
BLUE_NET = dict(vbias='5V', vin='VCC', ch=[(AMP_DARL, 470.0, 4700.0, []), (AMP_DARL, 470.0, 4700.0, []),
                                            (AMP_EMIT, 0.0, 0.0, [128.0, 64.0, 32.0, 16.0, 8.0, 4.0, 2.0, 1.0])])
GRID_NET = dict(vbias='5V', vin='TTL_OUT', ch=[(AMP_DARL, 0.0, 0.0, [1.0]), (AMP_DARL, 0.0, 0.0, [1.0]),
                                                (AMP_EMIT, 0.0, 0.0, [1.0])])


def tdiv(a, b):
    """C integer division (truncation toward zero)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def clamp(x):
    return max(0, min(255, x))


def mame_palette(prom_pens=None):
    """MAME's 521 radarscp pens before normalisation, in MAME's index order: 0..255 PROM pens (given as raw net
    inputs (r, g, b) per pen, or None for pens not needed), 256..511 blue, 512..519 grid, 520 star."""
    pens = [None] * 521
    if prom_pens:
        for i, (r, g, b) in enumerate(prom_pens):
            pens[i] = (compute_res_net(r, 0, RADARSCP_NET), compute_res_net(g, 1, RADARSCP_NET),
                       compute_res_net(b, 2, RADARSCP_NET))
    for i in range(256):
        if (i & 3) == 0:                    # pen 00: tri-state, the background net (MAME: m_vidhw != CONVERSION)
            pens[i] = tuple(compute_res_net(1, k, BCK_NET) for k in range(3))
    for i in range(256):
        pens[256 + i] = (compute_res_net(0, 0, BLUE_NET), compute_res_net(0, 1, BLUE_NET),
                         compute_res_net(i, 2, BLUE_NET))
    for i in range(8):
        pens[512 + i] = tuple(compute_res_net((i >> k) & 1, k, GRID_NET) for k in range(3))
    pens[520] = (compute_res_net(1, 0, STARS_NET), compute_res_net(0, 1, STARS_NET),
                 compute_res_net(0, 2, STARS_NET))
    return pens


def y_of(c):
    return 299 * c[0] + 587 * c[1] + 114 * c[2]


def norm_params(pens):
    ys = [y_of(p) for p in pens[:520] if p is not None]
    return min(ys), max(ys)


def normalize(c, ymin, ymax, tmin=0, tmax=255):
    r, g, b = c
    y = y_of(c)
    u = tdiv((b - tdiv(y, 1000)) * 492, 1000)
    v = tdiv((r - tdiv(y, 1000)) * 877, 1000)
    target = tmin + tdiv((y - ymin) * (tmax - tmin + 1), (ymax - ymin))
    return (clamp(target + tdiv(1140 * v, 1000)), clamp(target - tdiv(395 * u, 1000) - tdiv(581 * v, 1000)),
            clamp(target + tdiv(2032 * u, 1000)))


def prom_raw(code):
    """dk_colour's 3-3-2 code -> MAME's net inputs: the code is the PROM bits inverted (dk_colour r = ~j[3:1],
    g = ~{j[0], k[3], k[2]}, b = ~k[1:0]); MAME's inputs are the PROM bits in the same order."""
    rc, gc, bc = code >> 5, (code >> 2) & 7, code & 3
    return (~rc) & 7, (~gc) & 7, (~bc) & 3


# Normalisation range: the darkest pen of 0..519 is the blue background at level 255 (0, 0, 0) and the brightest is
# the grid pen with every input low (255, 255, 255), whatever the PROM holds, so ymin = 0 and ymax = 255000.
YMIN, YMAX = 0, 255000


def table():
    """1024 entries (r, g, b), indexed by dk_rs_mix's pen."""
    pal = mame_palette([prom_raw(c) for c in range(256)])
    ymin, ymax = norm_params(pal)
    assert (ymin, ymax) == (YMIN, YMAX), (ymin, ymax)
    t = [(0, 0, 0)] * 1024
    for code in range(256):
        rr, gg, bb = prom_raw(code)
        raw = (compute_res_net(rr, 0, RADARSCP_NET), compute_res_net(gg, 1, RADARSCP_NET),
               compute_res_net(bb, 2, RADARSCP_NET))
        t[code] = normalize(raw, YMIN, YMAX)
    for lv in range(256):
        t[256 + lv] = normalize(pal[256 + lv], YMIN, YMAX)
    for aref in range(8):
        t[512 + aref] = normalize(pal[512 + (aref ^ 7)], YMIN, YMAX)    # MAME pen 512 + (aref ^ 7)
    t[520] = pal[520]                                                   # outside normalize_range(0, 519)
    return t


def verilog(t):
    rows = []
    for pen in range(521):
        r, g, b = t[pen]
        rows.append("            10'd%d: q = 24'h%02X%02X%02X;" % (pen, r, g, b))
    return '\n'.join([
        '// SPDX-License-Identifier: GPL-3.0-or-later',
        '// Copyright (c) 2026 the Tango authors',
        '// dk_rs_colour_dac.v -- GENERATED by tools/gen_dk_rs_colour_dac.py; do not edit.  Radar Scope (TRS02): dk_rs_mix\'s',
        '// pen to 8-bit RGB.  0-255 the colour-PROM code (dk_colour 3-3-2), 256-511 the blue background level,',
        '// 512-519 the grid colour (7C80 D2..D0), 520 the star.  The CPU sheet\'s resistor networks and output stages,',
        '// the monitor transfer and the brightness normalisation as MAME 0.264 models them.',
        '`default_nettype none',
        'module dk_rs_colour_dac (',
        '    input  wire [9:0] pen,',
        '    output wire [7:0] ro,',
        '    output wire [7:0] go,',
        '    output wire [7:0] bo',
        ');',
        '    reg [23:0] q;',
        '    always @* begin',
        '        case (pen)',
    ] + rows + [
        "            default: q = 24'h000000;",
        '        endcase',
        '    end',
        '    assign ro = q[23:16];',
        '    assign go = q[15:8];',
        '    assign bo = q[7:0];',
        'endmodule',
        '`default_nettype wire',
        ''])


DK_NET = dict(vbias='5V', vin='TTL_OUT', ch=[(AMP_DARL, 470.0, 0.0, [1000.0, 470.0, 220.0]),
                                              (AMP_DARL, 470.0, 0.0, [1000.0, 470.0, 220.0]),
                                              (AMP_EMIT, 680.0, 0.0, [470.0, 220.0])])


def dk_check(path):
    """The same compute_res_net with MAME's dkong_net_info must give donkeykong-tango's dk_colour_dac.v exactly."""
    import re
    def lv(code):
        rr, gg, bb = prom_raw(code)
        return tuple(compute_res_net(x, k, DK_NET) for k, x in enumerate((rr, gg, bb)))
    ymin, ymax = y_of(lv(0)), y_of(lv(0xFF))
    bad = n = 0
    for m in re.finditer(r"8'h([0-9A-F]{2}): q = 24'h([0-9A-F]{6});", open(path).read()):
        n += 1
        bad += '%02X%02X%02X' % normalize(lv(int(m.group(1), 16)), ymin, ymax) != m.group(2)
    print('dk_colour_dac.v: %d entries, %d differ from compute_res_net with dkong_net_info' % (n, bad))
    return n == 256 and bad == 0


def selftest(dk_path=None):
    ok = True
    if dk_path:
        ok = dk_check(dk_path)
    t = table()
    pal = mame_palette()
    checks = [
        # raw MAME pens (before normalisation)
        ('star raw', pal[520], (255, 0, 0)),
        ('grid pen 512 raw (all inputs low)', pal[512], (255, 255, 255)),
        ('grid pen 519 raw (all inputs high)', pal[519], (21, 21, 71)),
        ('blue level 0 raw', pal[256], (0, 0, 255)),
        ('blue level 255 raw', pal[511], (0, 0, 0)),
        ('pen-00 background net raw', pal[0], (47, 47, 96)),
        # the table
        ('star', t[520], (255, 0, 0)),
        ('grid 7C80 = 0x0A (aref 2): green', t[512 + 2], T_GRID2),
        ('grid aref 4: blue', t[512 + 4], T_GRID4),
        ('grid aref 6: cyan', t[512 + 6], T_GRID6),
        ('grid aref 7: white', t[519], (255, 255, 255)),
        ('code 7/7/3', t[0xFF], T_WHITE),
        ('code 0', t[0x00], T_BLACK),
        ('blue level 165', t[256 + 165], T_BLUE165),
    ]
    for name, got, exp in checks:
        if exp is not None and tuple(got) != tuple(exp):
            print('%s: %s, expected %s' % (name, got, exp))
            ok = False
        else:
            print('%-36s %s' % (name, tuple(got)))
    # the grid entry lights channel n exactly when aref bit n is 1 (lit >= 240, unlit <= 80: MAME's floor)
    for a in range(8):
        lit = [t[512 + a][k] >= 240 for k in range(3)]
        if any(not l and t[512 + a][k] > 80 for k, l in enumerate(lit)):
            lit = None
        if lit != [bool((a >> k) & 1) for k in range(3)]:
            print('grid aref %d: %s' % (a, t[512 + a]))
            ok = False
    # blue pens get darker as the level rises
    if not all(t[256 + i][2] >= t[256 + i + 1][2] for i in range(255)):
        print('blue pens not monotonic')
        ok = False
    print('selftest', 'PASS' if ok else 'FAIL')
    return ok


T_GRID2 = (22, 253, 73)
T_GRID4 = (22, 19, 254)
T_GRID6 = (22, 255, 254)
T_WHITE = (242, 240, 254)
T_BLACK = (22, 20, 70)
T_BLUE165 = (1, 0, 123)


def path_arg(argv, opt, default):
    i = argv.index(opt)
    return argv[i + 1] if i + 1 < len(argv) and not argv[i + 1].startswith('--') else default


def main(argv):
    t = table()
    if '--out' in argv:
        with open(path_arg(argv, '--out', OUT), 'w') as fh:
            fh.write(verilog(t))
        return 0
    if '--check' in argv:
        p = path_arg(argv, '--check', OUT)
        try:
            cur = open(p).read()
        except OSError:
            cur = ''
        if cur != verilog(t):
            print('gen_dk_rs_colour_dac.py: %s is not what the generator writes' % p)
            return 1
        print('gen_dk_rs_colour_dac.py: %s up to date' % p)
        return 0
    if '--vectors' in argv:
        with open(argv[argv.index('--vectors') + 1], 'w') as fh:
            fh.write('# dk_rs_colour_dac known answers: pen (decimal) r g b (hex); pens 521-1023 are 0\n')
            for pen in range(1024):
                fh.write('%d %02X %02X %02X\n' % ((pen,) + t[pen]))
        return 0
    dk = argv[argv.index('--dk') + 1] if '--dk' in argv else None
    return 0 if selftest(dk) else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
