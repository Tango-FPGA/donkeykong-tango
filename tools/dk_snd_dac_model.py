#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_snd_dac_model.py -- fixed-point reference for rtl/dk/dk_snd_dac.v and its coefficients.

The circuit (TKG4 CPU sheet; the values equal MAME 0.264 dkong_a.cpp 343-461): the 8035's P1 drives a DAC-08 into a
current-to-voltage op-amp (0..5 V for codes 0..255); P2.7 low switches Q7 on and the level decays through R20 10k into
C32 10 uF (tau = 0.1 s), P2.7 high holds full level; then a unity-gain Sallen-Key low-pass, R 5.6k/5.6k,
C 22 nF/10 nF (f0 = 1916 Hz, Q = 0.74).

Model at fs = 24.576 MHz / 512 = 48 kHz:
    env  : 1.0 (Q20 = 2^20 - 1) while P2.7 = 1; otherwise env <- env * KDEC >> 20 each sample
           (KDEC = round(2^20 e^(-1/(fs tau))))
    x    : (code * env) >> 12, 0..65279
    y    : biquad, direct form I, bilinear transform with f0 prewarp, coefficients Q2.16, y in Q0 (signed, 20 bits)
           acc = B0 x + B1 x1 + B2 x2 - A1 y1 - A2 y2 ;  y = acc >>> 16 (floor)
    tools/dk_snd_dac_model.py            print the coefficients and the filter's response check
    tools/dk_snd_dac_model.py --vectors F   write test vectors (code, p27, expected y) for the bench
"""
import math, sys, random
FS = 24.576e6 / 512
R1 = R2 = 5600.0
C1, C2 = 22e-9, 10e-9
TAU = 10e3 * 10e-6
W0 = 1 / math.sqrt(R1 * R2 * C1 * C2)
F0 = W0 / (2 * math.pi)
Q = math.sqrt(R1 * R2 * C1 * C2) / (C2 * (R1 + R2))
ENVB = 20
ENV1 = (1 << ENVB) - 1
KDEC = round((1 << ENVB) * math.exp(-1 / (FS * TAU)))
FRAC = 16

def coeffs():
    k = W0 / math.tan(W0 / (2 * FS))            # prewarped bilinear: s = k (z-1)/(z+1)
    a0 = k * k + k * W0 / Q + W0 * W0
    b0 = W0 * W0 / a0
    b = [b0, 2 * b0, b0]
    a1 = (2 * W0 * W0 - 2 * k * k) / a0
    a2 = (k * k - k * W0 / Q + W0 * W0) / a0
    return b, a1, a2

def qcoeffs():
    b, a1, a2 = coeffs()
    B0 = round(b[0] * (1 << FRAC)); A1 = round(a1 * (1 << FRAC)); A2 = round(a2 * (1 << FRAC))
    # unity DC gain kept exact: B0 + 2 B0 + B0 = (1 << FRAC) + A1 + A2
    B0 = ((1 << FRAC) + A1 + A2) // 4
    A2 = 4 * B0 - (1 << FRAC) - A1
    return B0, 2 * B0, B0, A1, A2

class Model:
    def __init__(self):
        self.B0, self.B1, self.B2, self.A1, self.A2 = qcoeffs()
        self.env = ENV1; self.x1 = self.x2 = 0; self.y1 = self.y2 = 0
    def step(self, code, p27):
        self.env = ENV1 if p27 else (self.env * KDEC) >> ENVB
        x = (code * self.env) >> 12
        acc = self.B0 * x + self.B1 * self.x1 + self.B2 * self.x2 - self.A1 * self.y1 - self.A2 * self.y2
        y = acc >> FRAC
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y

def main():
    B0, B1, B2, A1, A2 = qcoeffs()
    if '--vectors' in sys.argv:
        fn = sys.argv[sys.argv.index('--vectors') + 1]
        m = Model(); rnd = random.Random(1)
        code, p27 = 0, 1
        with open(fn, 'w') as f:
            for n in range(60000):
                if n % 4 == 0: code = rnd.choice([0, 255, rnd.randrange(256), code])   # DAC steps at about 12 kHz
                if n % 9000 == 0: p27 = 1 - p27 if n else 1
                if 20000 <= n < 21000: code = 255
                f.write('%02x %d %05x\n' % (code, p27, m.step(code, p27) & 0xFFFFF))
        return
    print('fs %.1f Hz  f0 %.1f Hz  Q %.4f  tau %.3f s  KDEC %d' % (FS, F0, Q, TAU, KDEC))
    print('B0 %d B1 %d B2 %d A1 %d A2 %d (Q2.%d)' % (B0, B1, B2, A1, A2, FRAC))
    # response of the quantised filter against the analog one
    for f in (100, 500, 1000, 1916, 3000, 6000, 12000):
        w = 2 * math.pi * f / FS; z = complex(math.cos(w), math.sin(w))
        h = (B0 + B1 / z + B2 / z / z) / ((1 << FRAC) + A1 / z + A2 / z / z)
        s = complex(0, 2 * math.pi * f)
        ha = W0 * W0 / (s * s + s * W0 / Q + W0 * W0)
        print('  %5d Hz  digital %6.2f dB  analog %6.2f dB' % (f, 20 * math.log10(abs(h)), 20 * math.log10(abs(ha))))
    m = Model(); ys = [m.step(255, 1) for _ in range(2000)]
    print('  step 255: final %d (x = %d), peak %d' % (ys[-1], (255 * ENV1) >> 12, max(ys)))
    m2 = Model(); [m2.step(255, 1) for _ in range(2000)]; e = [m2.step(255, 0) for _ in range(int(FS * 0.1))]
    print('  decay after 0.1 s: %d (expect about %d)' % (e[-1], int(((255 * ENV1) >> 12) / math.e)))

if __name__ == '__main__':
    main()
