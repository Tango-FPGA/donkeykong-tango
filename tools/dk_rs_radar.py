#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_radar.py -- reference model for dk_rs_radar: the TRS02-VIDEO 3E timing-PROM dot generator (2E/1G address
counter held at 0 in VBLK, 1F/2F 74LS85 compare, 1E 74LS175 edge detector, 1D 74LS10 decode), the 30 Hz toggle
(TRS02-CLK 1E, VBLK / 2), the 4P 74LS164 LFSR of the CPU sheet and the PROM A10 select.

Clock-exact model of the module together with a model of dk_hv (rtl/dk/dk_hv.v) and the timing-PROM RAM
(a synchronous read: data = the word at the address presented on the previous clk edge).

    python3 -I tools/dk_rs_radar.py --selftest                       checks with a synthetic PROM
    python3 -I tools/dk_rs_radar.py --selftest --prom ZIP MEMBER     also checks the real PROM against MAME's dot rule
    python3 -I tools/dk_rs_radar.py --vectors OUT.txt --tphex OUT.hex [--prom ZIP MEMBER] [--hofs N] [--ungated]
        writes the PROM image used (hex, 2048 lines) and the change-list vectors
    python3 -I tools/dk_rs_radar.py --render OUT.pgm [--prom ZIP MEMBER] [--half N]
        one frame of dots as a 256 x 224 PGM image (no PROM bytes in it, only the picture)

No PROM bytes are stored here; the real PROM is read from the MAME zip at run time.
"""
import sys
import zipfile

CLK_LINE = 1536
LINES = 264
CLK_FRAME = CLK_LINE * LINES


def synth_prom(term=True):
    """A synthetic 2 KB timing PROM for the known-answer bench (not the game's): 7-bit X values that rise along a
    line, wrap to start the next, include a repeated X and one unreachable entry (X 100) in half 0, and a star bit
    on every seventh entry (half 1: the other phase)."""
    t = []
    for half in (0, 1):
        for a in range(1024):
            x = (a * 9 + 5 * half) % 90
            if a % 37 == 36:
                x = (((a - 1) * 9 + 5 * half) % 90)          # the same X as the entry before
            if term and half == 0 and a == 1000:
                x = 100                                      # never reached: stalls the counter until VBLK
            star = 1 if (a % 7) == (3 if half == 0 else 4) else 0
            t.append((star << 7) | x)
    return t


def load_prom(zpath, member):
    data = zipfile.ZipFile(zpath).read(member)
    if len(data) != 2048:
        raise SystemExit('%s: %s is %d bytes, expected 2048' % (zpath, member, len(data)))
    return list(data)


class Hv:
    """dk_hv, the subset used here (rtl/dk/dk_hv.v)."""

    def __init__(self):
        self.c = 0
        self.v9 = 0
        self.vblank = 0

    def comb(self):
        c = self.c
        v_inc = 1 if c == 1151 else 0
        return dict(h=c >> 1, ce_6m=1 if (c & 3) == 1 else 0, vblank=self.vblank,
                    vblank_rise=1 if (v_inc and self.v9 == 239) else 0, v_inc=v_inc, v=self.v9 & 0xFF)

    def edge(self, reset):
        if reset:
            self.c = self.v9 = self.vblank = 0
            return
        c = self.c
        if c == 1151:
            if self.v9 == 239:
                self.vblank = 1
            elif self.v9 == 15:
                self.vblank = 0
            self.v9 = 504 if self.v9 == 255 else (self.v9 + 1) & 511
        self.c = 0 if c == 1535 else c + 1


class Radar:
    """dk_rs_radar registers and outputs."""

    def __init__(self, hofs=0, gated=1):
        self.hofs = hofs
        self.gated = gated
        self.cnt = 0
        self.q4 = self.q3 = self.q2 = 0
        self.t30 = 0
        self.lfsr = 0
        self.tpq = 0                # the RAM's output register (not this module's; the bench's RAM)

    def qf(self):
        return (self.lfsr >> 5) & 1

    def a10(self, flip, sou2):
        rflip = (self.qf() & sou2) if self.gated else self.qf()
        return 1 ^ ((flip ^ rflip) & 1)

    def outs(self, flip, sou2):
        tp_addr = (self.a10(flip, sou2) << 10) | self.cnt
        pulse = self.q4 & (1 ^ self.q3)
        radar_n = 1 ^ (pulse & (1 ^ self.q2))
        star_n = 1 ^ (pulse & self.q2)
        return tp_addr, radar_n, star_n, self.qf() & sou2

    def edge(self, hv, reset, flip, sou2, prom):
        """One clk edge.  hv = dk_hv's combinational outputs before the edge."""
        addr_now = self.outs(flip, sou2)[0]
        new_tpq = prom[addr_now]
        if reset:
            self.cnt = 0
            self.q4 = self.q3 = self.q2 = 0
            self.t30 = 0
            self.lfsr = 0
        else:
            cnt = self.cnt
            if hv['ce_6m']:
                p = (hv['h'] >> 1) & 511
                pp = p - self.hofs
                if pp < 0:
                    pp += 384
                match = 1 if (((pp >> 1) & 1) == 0 and ((pp >> 2) & 0x7F) == (self.tpq & 0x7F)) else 0
                if match and not self.q4:
                    cnt = (cnt + 1) & 1023
                self.q3 = self.q4
                self.q4 = match
                self.q2 = (self.tpq >> 7) & 1
            if hv['vblank']:
                cnt = 0
            self.cnt = cnt
            if hv['vblank_rise']:
                if self.t30 == 0:
                    fb = 1 ^ (((self.lfsr >> 6) ^ (self.lfsr >> 7)) & 1)
                    self.lfsr = ((self.lfsr << 1) | fb) & 0xFF
                self.t30 ^= 1
        self.tpq = new_tpq


def schedule(n):
    """Bench inputs for clock edge n (n = 1, 2, ...): (reset, flip, sou2).  13 frames."""
    reset = 1 if n <= 4 else 0
    k = n - 5
    frame, rem = divmod(k, CLK_FRAME) if k >= 0 else (0, 0)
    line = rem // CLK_LINE
    flip = 0 if (5 <= frame <= 6 or (frame == 7 and line < 100)) else 1
    sou2 = 1 if (3 <= frame <= 4 or (frame >= 11 and not (frame == 12 and 100 <= line < 180))) else 0
    return reset, flip, sou2


N_EDGES = 4 + 13 * CLK_FRAME
LFSR_PC = (0, 63)     # (steps before the cycle, cycle length)
NG_FIRST = 5 + 11 * CLK_FRAME   # the edge where noise_g first becomes 1 in the 13-frame schedule


def run(prom, hofs=0, gated=1, path=None, n_edges=N_EDGES, collect_frame=None):
    """Clock the bench.  Returns (rows, dots): rows = the change list; dots = {(line, window X): 'R' / 'S'} seen at
    the output-register sample point (c[1:0] = 3) during frame collect_frame (0-based, counted after reset)."""
    hv = Hv()
    rd = Radar(hofs, gated)
    rows = []
    last = None
    dots = {}
    fh = open(path, 'w') if path else None
    if fh:
        fh.write('# dk_rs_radar change-list vectors.  HOFS=%d RFLIP_GATED=%d.  Row: edge n (1-based), the inputs '
                 'held at that edge (reset flip sou2), then the outputs after it: tp_addr (hex) radar_n star_n '
                 'noise_g; a row is written whenever any field differs from the row before.\n' % (hofs, gated))
    for n in range(1, n_edges + 1):
        reset, flip, sou2 = schedule(n)
        c = hv.comb()
        # output-register sample point of dk_top (out_edge: c[1:0] = 3): read the dots as dk_rs_mix would
        if collect_frame is not None and not reset and (hv.c & 3) == 3:
            fr = (n - 5) // CLK_FRAME
            if fr == collect_frame and not hv.vblank:
                p = hv.c >> 2
                if 8 <= p <= 263:
                    o = rd.outs(flip, sou2)
                    if not o[1]:
                        dots[(hv.v9, p - 8)] = 'R'
                    elif not o[2]:
                        dots[(hv.v9, p - 8)] = 'S'
        rd.edge(c, reset, flip, sou2, prom)
        hv.edge(reset)
        o = rd.outs(flip, sou2)
        cur = (reset, flip, sou2) + o
        if cur != last:
            rows.append((n,) + cur)
            if fh:
                fh.write('%d %d %d %d | %03X %d %d %d\n' % ((n,) + cur))
            last = cur
    if fh:
        fh.close()
    return rows, dots


def mame_dots(prom, half):
    """MAME 0.264 radarscp_scanline for one frame, literally (table_len = 2048, index = counter | offset), with the
    star and grid enables both on.  Returns ({(line, x): 'R' / 'S'} for lines 16..239 and x 0..255, the first line
    on which MAME's counter starts at 1024 or more (from there the board's 10-bit counter has wrapped instead))."""
    offset = 0x400 * half
    counter = 0
    dots = {}
    wrap_line = 264
    for y in range(264):
        if y <= 16 or y > 239:
            counter = 0
        if counter >= 1024 and wrap_line == 264:
            wrap_line = y
        x = 0
        while x < 384:
            if counter < 2048 and x == 4 * (prom[counter | offset] & 0x7F):
                if 16 <= y <= 239 and x < 256:
                    dots[(y, x)] = 'S' if prom[counter | offset] & 0x80 else 'R'
                counter += 1
            x += 1
        while counter < 2048 and x < 4 * (prom[counter | offset] & 0x7F):
            counter += 1
    return dots, wrap_line


def write_pgm(path, dots):
    img = bytearray(256 * 224)
    for (y, x), k in dots.items():
        if 16 <= y < 240 and 0 <= x < 256:
            img[(y - 16) * 256 + x] = 255 if k == 'R' else 128
    with open(path, 'wb') as fh:
        fh.write(b'P5\n256 224\n255\n' + bytes(img))


def lfsr_step(q):
    fb = 1 ^ (((q >> 6) ^ (q >> 7)) & 1)
    return ((q << 1) | fb) & 0xFF


def lfsr_period():
    """Steps from the cleared register until a state repeats, and the cycle length."""
    seen, q, n = {}, 0, 0
    while q not in seen:
        seen[q] = n
        q = lfsr_step(q)
        n += 1
    return seen[q], n - seen[q]


def selftest(real=None):
    ok = True
    # the LS164 with XNOR feedback from a cleared register fills with ones and stays at FF
    q, seq = 0, []
    for _ in range(10):
        q = lfsr_step(q)
        seq.append(q)
    pre, cyc = lfsr_period()
    print('4P LFSR from clear: %s ...; enters a cycle of %d states after %d steps (all-ones is unreachable)'
          % (' '.join('%02X' % v for v in seq), cyc, pre))
    if seq != [0x01, 0x03, 0x07, 0x0F, 0x1F, 0x3F, 0x7F, 0xFE, 0xFD, 0xFB] or (pre, cyc) != LFSR_PC:
        print('LFSR sequence changed')
        ok = False
    syn = synth_prom()
    # frame 1 (flip 1, sou2 0: half 0), HOFS 8: the dots equal MAME's rule exactly (no unreachable entry: MAME
    # skips one at the end of a line, the board stalls on it)
    for prom, name in ((synth_prom(term=False), 'synthetic'),) + (((real, 'real'),) if real else ()):
        _, d8 = run(prom, hofs=8, n_edges=4 + 2 * CLK_FRAME, collect_frame=1)
        m, wl = mame_dots(prom, 0)
        m = {k: v for k, v in m.items() if k[0] < wl}
        d8 = {k: v for k, v in d8.items() if k[0] < wl}
        if d8 != m:
            diff = set(d8.items()) ^ set(m.items())
            print('%s PROM, HOFS 8: %d dot differences against MAME, e.g. %s' % (name, len(diff), sorted(diff)[:6]))
            ok = False
        else:
            print('%s PROM, HOFS 8, half 0: %d dots on lines 16..%d, identical to MAME radarscp_scanline'
                  % (name, len(d8), min(wl, 240) - 1))
        _, d0 = run(prom, hofs=0, n_edges=4 + 2 * CLK_FRAME, collect_frame=1)
        shifted = {(y, x - 8): k for (y, x), k in m.items() if x >= 8}
        mine = {(y, x): k for (y, x), k in d0.items() if x < 248 and y < wl}
        if mine != shifted:
            print('%s PROM, HOFS 0: not MAME shifted 8 pixels left' % name)
            ok = False
        else:
            print('%s PROM, HOFS 0: MAME\'s dots 8 pixels left (window X = 4 D - 8)' % name)
    # frame 5 (flip 0, sou2 0): half 1, HOFS 8, against MAME
    for prom, name in ((synth_prom(term=False), 'synthetic'),) + (((real, 'real'),) if real else ()):
        _, d1 = run(prom, hofs=8, n_edges=4 + 6 * CLK_FRAME, collect_frame=5)
        m, wl = mame_dots(prom, 1)
        m = {k: v for k, v in m.items() if k[0] < wl}
        d1 = {k: v for k, v in d1.items() if k[0] < wl}
        print('%s PROM, HOFS 8, flip 0 (half 1): %s' % (name, 'identical to MAME' if d1 == m else 'DIFFERS'))
        ok = ok and d1 == m
    # the unreachable entry (X 100 at half 0 entry 1000) stalls the counter: no dot after it until VBLK
    _, dt = run(syn, hofs=0, n_edges=4 + 2 * CLK_FRAME, collect_frame=1)
    last = max(y for (y, x) in dt)
    _, dn = run(synth_prom(term=False), hofs=0, n_edges=4 + 2 * CLK_FRAME, collect_frame=1)
    print('synthetic PROM with the unreachable entry: last dot on line %d (without it: line %d)'
          % (last, max(y for (y, x) in dn)))
    if last >= max(y for (y, x) in dn):
        ok = False
    # change-list vectors on the synthetic PROM (13 frames)
    rows, _ = run(syn, n_edges=N_EDGES)
    ng = [r[0] for r in rows if r[7] == 1]
    print('vector rows %d; noise_g first 1 at edge %s (frame %s)' % (len(rows), ng[0] if ng else None,
                                                                    (ng[0] - 5) // CLK_FRAME if ng else None))
    if not ng or ng[0] != NG_FIRST:
        ok = False
    print('selftest', 'PASS' if ok else 'FAIL')
    return ok


def main(argv):
    prom = synth_prom()
    real = None
    if '--prom' in argv:
        i = argv.index('--prom')
        real = load_prom(argv[i + 1], argv[i + 2])
    hofs = int(argv[argv.index('--hofs') + 1]) if '--hofs' in argv else 0
    gated = 0 if '--ungated' in argv else 1
    if '--render' in argv:
        half = int(argv[argv.index('--half') + 1]) if '--half' in argv else 0
        write_pgm(argv[argv.index('--render') + 1], mame_dots(real or prom, half)[0])
        return 0
    if '--vectors' in argv:
        use = real or prom
        if '--tphex' in argv:
            with open(argv[argv.index('--tphex') + 1], 'w') as fh:
                for b in use:
                    fh.write('%02X\n' % b)
        run(use, hofs, gated, argv[argv.index('--vectors') + 1])
        return 0
    return 0 if selftest(real) else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
