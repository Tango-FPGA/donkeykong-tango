#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_bg.py -- reference model for dk_rs_amp_rom (two generated tables), dk_rs_bg (blue background) and
dk_rs_grid (grid enable): the Radar Scope TRS02-CPU analog background chain as per-line fixed-point recurrences.

The circuit (TRS02-CPU sheet):
  blue:  3J LS00 NAND(QF, SOU2) -> 1N LS86 XOR 128V -> R76 2.2K / C39 22u (cv1) -> C38 33u (cv2) -> R29 10K ->
         4049UB with feedback (75K, MAME; the scan reads 95K) -> R15 560K -> 4049UB with R16 560K -> C17 33u (vc17)
         -> Q3 base (R19 10K to +5, R18 30K to ground) -> Q3 emitter follower -> blue switch.
  grid:  DISPLAY -> LS04 (R21 360 pull-up) -> R56 16K -> R57 68K with D6 across (anode at R56) -> C41 33u (cv3) ->
         R58 91K -> node (R59 390K to ground, C40 0.47u from the first 4049UB output = vg2, cv4 across C40) ->
         4049UB -> 4049UB -> grid gate.
The model structure is MAME 0.264 radarscp_step (dkong_v.cpp:660-790): the same RC recurrences in the same order,
the same CD4049 transfer function and the same state carried between lines.  Two differences besides part values,
line time and fixed point: each CD4049 amplifier is solved at its operating point (the circuit is a resistive-
feedback inverter with one stable solution), where MAME runs 11 relaxation steps per line from the previous line's
value.  MAME's second-stage relaxation (f up to 0.5, |f x dG/du| up to 1.63) is period-2 unstable and alternates
line to line in its high-gain region; the circuit cannot.  Both solved stages are static functions, tabulated.

    python3 -I tools/dk_rs_bg.py --selftest       checks (no PROM or ROM needed)
    python3 -I tools/dk_rs_bg.py --vectors OUT.txt [--dly N]   dk_rs_bg / dk_rs_grid known-answer vectors
    python3 -I tools/dk_rs_bg.py --lut1 OUT.hex   dk_rs_amp_rom table 1 (x -> vg2), one 4-digit hex word per line
    python3 -I tools/dk_rs_bg.py --lut2 OUT.hex   dk_rs_amp_rom table 2 (vg2 -> vg3)
    python3 -I tools/dk_rs_bg.py --verilog [OUT.v]   writes dk_rs_amp_rom.v (both tables, registered reads);
                                                     default rtl/dk/dk_rs_amp_rom.v
    python3 -I tools/dk_rs_bg.py --check [PATH.v]    exit 1 if PATH.v (default rtl/dk/dk_rs_amp_rom.v) differs from
                                                     what --verilog writes
    python3 -I dk_rs_bg.py --compare              fixed point against the float circuit model; MAME report
    python3 -I dk_rs_bg.py --constants            every integer constant of the spec
    python3 -I dk_rs_bg.py --example              the worked example rows
"""
import math
import os
import sys

AMP_ROM_OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'rtl', 'dk', 'dk_rs_amp_rom.v'))

# ---------------------------------------------------------------- MAME's CD4049 transfer function
CD_VL, CD_VH, CD_AL = 1.5 / 5.0, 3.5 / 5.0, 0.01
CD_B = (math.log(0.0 - math.log(CD_AL)) - math.log(0.0 - math.log(1.0 - CD_AL))) / math.log(CD_VH / CD_VL)
CD_A = math.log(0.0 - math.log(CD_AL)) - CD_B * math.log(CD_VH)


def cd4049(x):
    """MAME dkong_state::CD4049, x normalised to 5 V.  MAME multiplies by its constant a directly (a is computed as
    a logarithm); the function is reproduced exactly as MAME evaluates it."""
    return math.exp(-CD_A * math.pow(x, CD_B)) if x > 0 else 1.0


def g5(v):
    """Inverter output in volts for input v volts."""
    return 5.0 * cd4049(v / 5.0)


# ---------------------------------------------------------------- part values
SHEET = dict(
    dt=384 / 6.144e6,                       # one line: 384 pixels at 6.144 MHz (62.5 us)
    vhi=4.8,                                # LS86 high level into R76 (MAME's value)
    rc1=2.2e3 * 22e-6,                      # R76 x C39
    rc2=10e3 * 33e-6,                       # R29 x C38
    f1=10.0 / (10.0 + 75.0),                # R29 / (R29 + Rf), Rf = 75K
    f2=0.5,                                 # R15 / (R15 + R16), 560K / 560K
    rc17=33e-6 * (10e3 * 30e3 / 40e3),      # C17 x (R19 || R18)
    vb=5.0 * 30e3 / 40e3 - 0.7,             # Q3 base bias R18 / (R18 + R19) x 5 V, less Q3's Vbe
    rc31=16e3 * 33e-6,                      # R56 x C41 (D6 conducts: DISPLAY = 0, C41 charges)
    rc32=(16e3 + 68e3) * 33e-6,             # (R56 + R57) x C41 (D6 blocks: DISPLAY = 1, C41 discharges)
    rc4=(91e3 * 390e3 / 481e3) * 0.47e-6,   # (R58 || R59) x C40
    divk=390e3 / 481e3,                     # R59 / (R58 + R59)
)
MAME = dict(
    dt=1.0 / 60.0 / 264.0, vhi=4.8, rc1=2.2e3 * 22e-6, rc2=10e3 * 33e-6, f1=0.11, f2=0.5,
    rc17=33e-6 * 1e3 * (0 * 4.7 + 1.0 / (1.0 / 10.0 + 1.0 / 20.0 + 0.0 / 0.3)),
    vb=20.0 / (20.0 + 10.0) * 5, rc31=18e3 * 33e-6, rc32=(18e3 + 68e3) * 33e-6, rc4=90e3 * 0.47e-6, divk=0.8,
)

# ---------------------------------------------------------------- the solved amplifier stages (float)


def stage1(x, f1=SHEET['f1']):
    """Solve vg1 = x (1 - f1) + f1 g5(vg1); return (vg1, vg2 = g5(vg1)).  The right side falls as vg1 rises, so
    vg1 - rhs is increasing: bisection finds the one root."""
    lo, hi = -20.0, 20.0
    for _ in range(80):
        mid = 0.5 * (lo + hi)
        if mid - (x * (1 - f1) + f1 * g5(mid)) > 0:
            hi = mid
        else:
            lo = mid
    v1 = 0.5 * (lo + hi)
    return v1, g5(v1)


def stage2(vg2, f2=SHEET['f2']):
    """Solve t = (1 - f2) vg2 + f2 g5(t); return vg3 = g5(t)."""
    lo, hi = -20.0, 20.0
    for _ in range(80):
        mid = 0.5 * (lo + hi)
        if mid - ((1 - f2) * vg2 + f2 * g5(mid)) > 0:
            hi = mid
        else:
            lo = mid
    return g5(0.5 * (lo + hi))


# ---------------------------------------------------------------- fixed-point constants
F = 20                      # voltages: signed two's complement, volts x 2^20, 28-bit registers (+-128 V)
W = 28
KS = 24                     # RC coefficients: K = round((1 - exp(-dt / RC)) x 2^24)
FS = 16                     # mixing factors: round(f x 2^16)
LUT_N = 2048                # each table: 2048 entries, 3.9 mV per entry (index = volts x 256)
LUT_SH = 12                 # index = clamp(v >>> 12, 0, 2047)
LUT_F = 13                  # entries: volts x 2^13 (5 V = 40960), 16 bits unsigned; F20 value = entry << 7
X_OFS = 1 << F              # table 1 is indexed by x + 1 V (covers -1 .. +7 V)


def kcoef(rc, dt):
    return round((1.0 - math.exp(-dt / rc)) * (1 << KS))


def uth_volts():
    """grid_sig = 1 exactly when CD4049(CD4049(u)) <= 2.4/5 with u = (vg2 - cv4) / 5.  CD4049 is decreasing, so
    the double inversion increases with u and the test is u <= w*.  Returns 5 w* (volts)."""
    ys = math.pow(math.log(1.0 / 0.48) / CD_A, 1.0 / CD_B)
    ws = math.pow(math.log(1.0 / ys) / CD_A, 1.0 / CD_B)
    return 5.0 * ws


def consts(p=SHEET):
    return dict(
        K1=kcoef(p['rc1'], p['dt']), K2=kcoef(p['rc2'], p['dt']), K17=kcoef(p['rc17'], p['dt']),
        K31=kcoef(p['rc31'], p['dt']), K32=kcoef(p['rc32'], p['dt']), K4=kcoef(p['rc4'], p['dt']),
        F1=round(p['f1'] * (1 << FS)), VHI=round(p['vhi'] * (1 << F)), VB=round(p['vb'] * (1 << F)), V5=5 << F,
        DIVK=round(p['divk'] * (1 << FS)), UTH=round(uth_volts() * (1 << F)),
    )


C = consts()
UTH_V = uth_volts()


def lut1_table():
    """Table 1: entry i = vg2 for x = (i + 0.5) / 256 - 1 volts (the cell centre), volts x 2^13, rounded."""
    return [int(round(stage1((i + 0.5) / 256.0 - 1.0)[1] * (1 << LUT_F))) for i in range(LUT_N)]


def lut2_table():
    """Table 2: entry i = vg3 for vg2 = (i + 0.5) / 256 volts."""
    return [int(round(stage2((i + 0.5) / 256.0) * (1 << LUT_F))) for i in range(LUT_N)]


LUT1 = lut1_table()
LUT2 = lut2_table()


def wrap(x, bits=W):
    m = 1 << bits
    x &= m - 1
    return x - m if x >= (m >> 1) else x


def idx(v):
    i = v >> LUT_SH
    return 0 if i < 0 else (LUT_N - 1 if i > LUT_N - 1 else i)


def rc(v, tgt, k):
    return wrap(v + (((tgt - v) * k) >> KS))


class BgFix:
    """dk_rs_bg + dk_rs_grid, bit-exact fixed point (the spec)."""

    def __init__(self, c=None, v128_dly=0):
        self.c = c or C
        self.dly = v128_dly
        self.reset()

    def reset(self):
        self.cv1 = self.cv2 = self.vg1 = self.vg2 = self.vg3 = self.vc17 = 0
        self.cv3 = self.cv4 = 0
        self.sr = 0                 # 8-bit history of v128 (bit 0 = the previous line_stb's)
        self.level = 0
        self.grid = 0
        self.i1 = self.i2 = 0       # the table indices used (bench taps / range check)

    def line(self, v128, noise_g, display):
        c = self.c
        v = v128 if self.dly == 0 else (self.sr >> (self.dly - 1)) & 1
        self.sr = ((self.sr << 1) | (v128 & 1)) & 0xFF
        sig = (noise_g ^ v) & 1
        # 1. cv1 (R76 / C39)
        self.cv1 = rc(self.cv1, 0 if sig else c['VHI'], c['K1'])
        # 2. cv2 (C38 through R29), with the OLD vg1
        self.cv2 = wrap(self.cv2 + (((self.cv1 - self.cv2 - self.vg1) * c['K2']) >> KS))
        # 3. first amplifier: table 1 on x + 1 V; vg1 = x + f1 (vg2 - x)
        x = wrap(self.cv1 - self.cv2)
        self.i1 = idx(x + X_OFS)
        self.vg2 = LUT1[self.i1] << (F - LUT_F)
        self.vg1 = wrap(x + (((self.vg2 - x) * c['F1']) >> FS))
        # 4. second amplifier: table 2 on vg2
        self.i2 = idx(self.vg2)
        self.vg3 = LUT2[self.i2] << (F - LUT_F)
        # 5. C17 (vc17) and the level
        self.vc17 = rc(self.vc17, self.vg3, c['K17'])
        vo = wrap(self.vg3 - self.vc17 + c['VB'])
        lv = (vo * 51) >> F
        self.level = 0 if lv < 0 else (255 if lv > 255 else lv)
        # 6. grid (dk_rs_grid), with the new vg2
        if display:
            self.cv3 = rc(self.cv3, 0, c['K32'])
        else:
            self.cv3 = rc(self.cv3, c['V5'], c['K31'])
        self.cv4 = wrap(self.cv4 + (((self.vg2 - ((self.cv3 * c['DIVK']) >> FS) - self.cv4) * c['K4']) >> KS))
        self.grid = 1 if wrap(self.vg2 - self.cv4) <= c['UTH'] else 0
        return self.level, self.grid


class BgCircuit:
    """Float model of the same circuit and values (the solved stages, continuous): the fixed point's reference."""

    def __init__(self, p=SHEET, v128_dly=0):
        self.p = p
        self.dly = v128_dly
        self.sr = 0
        self.cv1 = self.cv2 = self.vg1 = self.vg2 = self.vg3 = self.vc17 = self.cv3 = self.cv4 = 0.0
        self.level = 0
        self.grid = 0

    def line(self, v128, noise_g, display):
        p = self.p
        a = lambda rcv: 1.0 - math.exp(-p['dt'] / rcv)
        v = v128 if self.dly == 0 else (self.sr >> (self.dly - 1)) & 1
        self.sr = ((self.sr << 1) | (v128 & 1)) & 0xFF
        sig = (noise_g ^ v) & 1
        self.cv1 += ((0.0 if sig else p['vhi']) - self.cv1) * a(p['rc1'])
        self.cv2 += (self.cv1 - self.cv2 - self.vg1) * a(p['rc2'])
        x = self.cv1 - self.cv2
        self.vg1, self.vg2 = stage1(x, p['f1'])
        self.vg3 = stage2(self.vg2, p['f2'])
        self.vc17 += (self.vg3 - self.vc17) * a(p['rc17'])
        vo = self.vg3 - self.vc17 + p['vb']
        self.level = max(0, min(255, math.floor(vo * 51)))
        if display:
            self.cv3 += (0.0 - self.cv3) * a(p['rc32'])
        else:
            self.cv3 += (5.0 - self.cv3) * a(p['rc31'])
        self.cv4 += (self.vg2 - p['divk'] * self.cv3 - self.cv4) * a(p['rc4'])
        self.margin = (self.vg2 - self.cv4) - UTH_V
        self.grid = 1 if self.margin <= 0 else 0
        return self.level, self.grid


class BgMame:
    """Transliteration of MAME 0.264 radarscp_step (float, MAME's values, its 11-step relaxations).  128V is given
    by the caller (MAME's +249 line offset applied there).  No ANS input: grid_on is the grid input as given."""

    def __init__(self, p=MAME):
        self.p = p
        self.cv1 = self.cv2 = self.vg1 = self.vg2 = self.vg3 = self.vc17 = self.cv3 = self.cv4 = 0.0
        self.blue_raw = 0
        self.grid = 0

    def line(self, v128, rflip_sig, grid_on):
        p = self.p
        dt = p['dt']
        sig = rflip_sig ^ v128
        diff = (0.0 - self.cv1) if sig else (p['vhi'] - self.cv1)
        diff = diff - diff * math.exp(0.0 - (1.0 / p['rc1'] * dt))
        self.cv1 += diff
        diff = (self.cv1 - self.cv2 - self.vg1)
        diff = diff - diff * math.exp(0.0 - (1.0 / p['rc2'] * dt))
        self.cv2 += diff
        for j in range(1, 12):
            f = j / 100.0
            self.vg1 = (self.cv1 - self.cv2) * (1 - f) + f * self.vg2
            self.vg2 = 5 * cd4049(self.vg1 / 5)
        for j in range(10, 21):
            f = j / 40.0
            vg3i = (1.0 - f) * self.vg2 + f * self.vg3
            self.vg3 = 5 * cd4049(vg3i / 5)
        diff = (self.vg3 - self.vc17)
        diff = diff - diff * math.exp(0.0 - (1.0 / p['rc17'] * dt))
        self.vc17 += diff
        vo = (self.vg3 - self.vc17) + p['vb']
        self.blue_raw = int(vo / 5.0 * 255)          # C++ (int) truncates; MAME stores it in a uint8_t
        if grid_on:
            diff = (0.0 - self.cv3)
            diff = diff - diff * math.exp(0.0 - (1.0 / p['rc32'] * dt))
        else:
            diff = (5.0 - self.cv3)
            diff = diff - diff * math.exp(0.0 - (1.0 / p['rc31'] * dt))
        self.cv3 += diff
        diff = (self.vg2 - p['divk'] * self.cv3 - self.cv4)
        diff = diff - diff * math.exp(0.0 - (1.0 / p['rc4'] * dt))
        self.cv4 += diff
        self.grid = 0 if cd4049(cd4049((self.vg2 - self.cv4) / 5.0)) > 2.4 / 5 else 1
        return self.blue_raw & 0xFF, self.grid


# ---------------------------------------------------------------- stimulus: frames of 264 lines
LINES = 264


def v128_of_line(n):
    """dk_hv v[7] on line n (0..263): v9 = n for n < 256, else 504 + (n - 256)."""
    v9 = n if n < 256 else 504 + (n - 256)
    return (v9 >> 7) & 1


def v128_mame(n):
    """MAME radarscp_step's 128V for scanline n: bit 7 of n + 249 (less VTOTAL above 511)."""
    lc = n + (256 - 8) + 1
    if lc > 511:
        lc -= LINES
    return (lc >> 7) & 1


class Lfsr4P:
    """4P LS164 as dk_rs_radar: shifts on each second VBLK rise (the 1E toggle going 0 -> 1); serial in =
    XNOR(QG, QH); output QF."""

    def __init__(self):
        self.q = 0
        self.t30 = 0

    def vblank_rise(self):
        old = self.t30
        self.t30 ^= 1
        if old == 0:
            fb = 1 ^ (((self.q >> 6) ^ (self.q >> 7)) & 1)
            self.q = ((self.q << 1) | fb) & 0xFF

    def qf(self):
        return (self.q >> 5) & 1


def program():
    """The vector scenario, per frame: (frame, sou2, display).  Frames 0-59 settle (DISPLAY 0), 60-239 DISPLAY 1
    (the grid appears), 180-239 and 300-359 SOU2 1 (the explosion flash), 240-299 DISPLAY 0 (the grid goes)."""
    for f in range(360):
        sou2 = 1 if (180 <= f < 240 or 300 <= f < 360) else 0
        display = 1 if (60 <= f < 240) else 0
        yield f, sou2, display


def stimulus():
    """(frame, line, v128, noise_g, display) for every line_stb of the scenario.  The 4P LFSR steps at line 240
    (the VBLK rise), as in the core."""
    lf = Lfsr4P()
    for f, sou2, display in program():
        for n in range(LINES):
            if n == 240:
                lf.vblank_rise()
            yield f, n, v128_of_line(n), lf.qf() & sou2, display


M28 = (1 << W) - 1


def run_vectors(path=None, v128_dly=0):
    m = BgFix(v128_dly=v128_dly)
    rows = []
    for f, n, v128, ng, disp in stimulus():
        lvl, grid = m.line(v128, ng, disp)
        rows.append((len(rows), v128, ng, disp, lvl, grid, m.vg2 & M28, m.cv1 & M28, m.cv2 & M28, m.vg1 & M28,
                     m.vg3 & M28, m.vc17 & M28, m.cv3 & M28, m.cv4 & M28, m.i1, m.i2))
    if path:
        with open(path, 'w') as fh:
            fh.write('# dk_rs_bg / dk_rs_grid known-answer vectors: one row per line_stb, from reset; V128_DLY=%d\n'
                     % v128_dly)
            fh.write('# n v128 noise_g display | blue_level grid_sig vg2 | cv1 cv2 vg1 vg3 vc17 cv3 cv4 | a1 a2\n')
            fh.write('# decimal n and bits; hex outputs; 28-bit registers as two\'s complement hex; a1/a2 = the '
                     'table indices (hex)\n')
            for r in rows:
                fh.write('%06d %d %d %d | %02X %d %07X | %07X %07X %07X %07X %07X %07X %07X | %03X %03X\n' % r)
    return rows


def compare(verbose=True):
    """Fixed point against the float circuit model (same values); MAME's transliteration as a report."""
    fx = BgFix()
    fc = BgCircuit()
    fm = BgMame()
    dmax = 0
    gdiff = 0
    gmargin = 0.0
    nlines = 0
    i1min, i1max, i2min, i2max = 9999, -1, 9999, -1
    m_lo, m_hi, m_alt, m_vis = 999, -999, 0, 0
    prev = None
    band = {}                       # (frame group, 16-line band) -> [sum ours, sum MAME, count]
    for f, n, v128, ng, disp in stimulus():
        a, ga = fx.line(v128, ng, disp)
        b, gb = fc.line(v128, ng, disp)
        fm.line(v128_mame(n), ng, disp)
        i1min, i1max = min(i1min, fx.i1), max(i1max, fx.i1)
        i2min, i2max = min(i2min, fx.i2), max(i2max, fx.i2)
        dmax = max(dmax, abs(a - b))
        if ga != gb:
            gdiff += 1
            gmargin = max(gmargin, abs(fc.margin))
        nlines += 1
        m_lo, m_hi = min(m_lo, fm.blue_raw), max(m_hi, fm.blue_raw)
        if f >= 120 and 16 <= n < 240:
            m_vis += 1
            if prev is not None and abs(fm.blue_raw - prev) > 20:
                m_alt += 1
            if 120 <= f < 180:
                k = n // 16
                s = band.setdefault(k, [0, 0, 0])
                s[0] += a
                s[1] += max(0, min(255, fm.blue_raw))
                s[2] += 1
        prev = fm.blue_raw
    if verbose:
        print('lines %d: blue_level fixed vs float circuit max |diff| %d; grid_sig differs on %d lines, all within '
              '%.1f mV of the threshold' % (nlines, dmax, gdiff, gmargin * 1000))
        print('table indices used: i1 %d..%d, i2 %d..%d (of 0..%d)' % (i1min, i1max, i2min, i2max, LUT_N - 1))
        print('MAME transliteration: blue_raw %d..%d (uint8 wraps outside 0..255); frames 120-359 visible lines '
              'with a jump > 20 levels from the line before: %d of %d' % (m_lo, m_hi, m_alt, m_vis))
        print('frames 120-179 (DISPLAY 1, SOU2 0), mean level per 16-line band, ours / MAME (MAME 128V offset +249):')
        print('  ' + ' '.join('%d:%d/%d' % (k * 16, s[0] // s[2], s[1] // s[2]) for k, s in sorted(band.items())))
    return dict(dmax=dmax, gdiff=gdiff, gmargin=gmargin, i1=(i1min, i1max), i2=(i2min, i2max), mame=(m_lo, m_hi, m_alt, m_vis))


EXP_C = dict(K1=21651, K2=3177, K17=4236, K31=1986, K32=378, K4=30210, F1=7710, VHI=5033165, VB=3198157,
             V5=5242880, DIVK=53137, UTH=3536352)
EXAMPLE = [
    (255, 0, 6495, 1, 622530, 5242880, 2825344, 713, 620, 9439, 257, 1280),
    (255, 0, 12981, -115, 628355, 5242880, 2825344, 1426, 1240, 18860, 259, 1280),
    (255, 0, 12964, -232, 628443, 5242880, 2825344, 2138, 1860, 28263, 259, 1280),
]
EXAMPLE_AT = 40000      # the mid-run worked example: the state after this many line_stb of the scenario


def example_mid():
    """One line_stb from the scenario state after EXAMPLE_AT lines, with every intermediate value."""
    m = BgFix()
    st = stimulus()
    for _ in range(EXAMPLE_AT):
        f, n, v128, ng, disp = next(st)
        m.line(v128, ng, disp)
    f, n, v128, ng, disp = next(st)
    c = C
    old = dict(cv1=m.cv1, cv2=m.cv2, vg1=m.vg1, vg2=m.vg2, vg3=m.vg3, vc17=m.vc17, cv3=m.cv3, cv4=m.cv4)
    sig = (ng ^ v128) & 1
    tgt = 0 if sig else c['VHI']
    cv1 = rc(m.cv1, tgt, c['K1'])
    cv2 = wrap(m.cv2 + (((cv1 - m.cv2 - m.vg1) * c['K2']) >> KS))
    x = wrap(cv1 - cv2)
    i1 = idx(x + X_OFS)
    vg2 = LUT1[i1] << (F - LUT_F)
    vg1 = wrap(x + (((vg2 - x) * c['F1']) >> FS))
    i2 = idx(vg2)
    vg3 = LUT2[i2] << (F - LUT_F)
    vc17 = rc(m.vc17, vg3, c['K17'])
    vo = wrap(vg3 - vc17 + c['VB'])
    lvl = max(0, min(255, (vo * 51) >> F))
    cv3 = rc(m.cv3, 0, c['K32']) if disp else rc(m.cv3, c['V5'], c['K31'])
    d3 = (cv3 * c['DIVK']) >> FS
    cv4 = wrap(m.cv4 + (((vg2 - d3 - m.cv4) * c['K4']) >> KS))
    grid = 1 if wrap(vg2 - cv4) <= c['UTH'] else 0
    m.line(v128, ng, disp)
    assert (m.level, m.grid, m.cv1, m.cv2, m.vg1, m.vg2, m.vg3, m.vc17, m.cv3, m.cv4) == \
        (lvl, grid, cv1, cv2, vg1, vg2, vg3, vc17, cv3, cv4)
    return dict(frame=f, line=n, v128=v128, noise_g=ng, display=disp, old=old, sig=sig, tgt=tgt, cv1=cv1, cv2=cv2,
                x=x, i1=i1, lut1=LUT1[i1], vg2=vg2, vg1=vg1, i2=i2, lut2=LUT2[i2], vg3=vg3, vc17=vc17, vo=vo,
                level=lvl, cv3=cv3, d3=d3, cv4=cv4, grid=grid)


def example_rows():
    m = BgFix()
    out = []
    for v128 in (0, 0, 1):
        lvl, grid = m.line(v128, 0, 0)
        out.append((lvl, grid, m.cv1, m.cv2, m.vg1, m.vg2, m.vg3, m.vc17, m.cv3, m.cv4, m.i1, m.i2))
    return out


def selftest():
    ok = True
    assert abs(CD_B - 7.231611) < 1e-5 and abs(CD_A - 4.106514) < 1e-5, (CD_A, CD_B)
    # tables: range and monotonic
    assert all(0 <= v <= 40960 for v in LUT1 + LUT2)
    assert all(LUT1[i] >= LUT1[i + 1] for i in range(LUT_N - 1)) and LUT1[0] == 40960
    assert all(LUT2[i] >= LUT2[i + 1] for i in range(LUT_N - 1))
    # table spot checks against a direct solve
    for i in (0, 85, 170, 255, 1000, 1200, 2047):
        assert LUT1[i] == int(round(stage1((i + 0.5) / 256.0 - 1.0)[1] * 8192))
    # the solved stage-1 point satisfies its equation
    v1, v2 = stage1(2.5)
    assert abs(v1 - (2.5 * (1 - SHEET['f1']) + SHEET['f1'] * v2)) < 1e-9
    # the grid threshold equals MAME's double-inversion test
    u = uth_volts()
    for vv in (u - 0.001, u + 0.001, 0.0, -1.0, 4.0):
        g = 0 if cd4049(cd4049(vv / 5.0)) > 2.4 / 5 else 1
        assert g == (1 if vv <= u else 0), vv
    if EXP_C is not None:
        for k, v in EXP_C.items():
            if C[k] != v:
                print('constant %s = %d, expected %d' % (k, C[k], v))
                ok = False
    r = compare(verbose=True)
    if r['dmax'] > 2 or r['gdiff'] > 200 or r['gmargin'] > 0.010:
        print('fixed point too far from the float circuit model')
        ok = False
    if r['i1'][0] == 0 or r['i1'][1] == LUT_N - 1 or r['i2'][1] == LUT_N - 1:
        print('a table index reached a clamp end in the scenario', r['i1'], r['i2'])
        ok = False
    if EXAMPLE is not None and example_rows() != EXAMPLE:
        print('worked example changed:', example_rows())
        ok = False
    print('selftest', 'PASS' if ok else 'FAIL')
    return ok


def amp_rom_verilog():
    def case(name, a, tab):
        out = ['    always @(posedge clk) begin', '        case (%s)' % a]
        out += ["            11'd%d: %s <= 16'h%04X;" % (i, name, v) for i, v in enumerate(tab)]
        out += ['        endcase', '    end']
        return out
    return '\n'.join([
        '// SPDX-License-Identifier: GPL-3.0-or-later',
        '// Copyright (c) 2026 the Tango authors',
        '// dk_rs_amp_rom.v -- GENERATED by tools/dk_rs_bg.py --verilog; do not edit.  The two CD4049UB amplifier',
        '// stages of the Radar Scope blue background, each solved at its operating point: q1 = vg2 for x = a1 / 256 - 1 V,',
        '// q2 = vg3 for vg2 = a2 / 256 V (cell centres), volts x 2^13.  Registered reads (one clk).',
        '`default_nettype none',
        'module dk_rs_amp_rom (',
        '    input  wire        clk,',
        '    input  wire [10:0] a1,',
        '    input  wire [10:0] a2,',
        '    output reg  [15:0] q1,',
        '    output reg  [15:0] q2',
        ');',
    ] + case('q1', 'a1', LUT1) + case('q2', 'a2', LUT2) + ['endmodule', '`default_nettype wire', ''])


def path_arg(argv, opt, default):
    i = argv.index(opt)
    return argv[i + 1] if i + 1 < len(argv) and not argv[i + 1].startswith('--') else default


def main(argv):
    if '--verilog' in argv:
        with open(path_arg(argv, '--verilog', AMP_ROM_OUT), 'w') as fh:
            fh.write(amp_rom_verilog())
        return 0
    if '--check' in argv:
        p = path_arg(argv, '--check', AMP_ROM_OUT)
        cur = open(p).read() if os.path.exists(p) else ''
        if cur != amp_rom_verilog():
            print('dk_rs_bg.py: %s is not what --verilog writes' % p)
            return 1
        print('dk_rs_bg.py: %s up to date' % p)
        return 0
    if '--constants' in argv:
        for k in sorted(C):
            print('%-5s %d' % (k, C[k]))
        print('CD_A %.9f CD_B %.9f UTH %.6f V' % (CD_A, CD_B, uth_volts()))
        for name, p in (('SHEET', SHEET), ('MAME', MAME)):
            print(name, ' '.join('%s=%.6g' % kv for kv in sorted(p.items())))
        return 0
    for opt, tab in (('--lut1', LUT1), ('--lut2', LUT2)):
        if opt in argv:
            with open(argv[argv.index(opt) + 1], 'w') as fh:
                for v in tab:
                    fh.write('%04X\n' % v)
            return 0
    if '--vectors' in argv:
        dly = int(argv[argv.index('--dly') + 1]) if '--dly' in argv else 0
        run_vectors(argv[argv.index('--vectors') + 1], dly)
        return 0
    if '--compare' in argv:
        compare()
        return 0
    if '--example' in argv:
        for row in example_rows():
            print(row)
        for k, v in example_mid().items():
            print(k, v)
        return 0
    return 0 if selftest() else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
