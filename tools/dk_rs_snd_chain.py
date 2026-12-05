#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_chain.py -- bit-exact reference for dk_rs_snd_chain: the Radar Scope sound section after the 8035
(TRS2-03-SOU): the noise source, the laser, the two explosions, SOUND7, the DAC path (Donkey Kong's dk_snd_dac, the
same DAC-08 / Sallen-Key / decay circuit) and the mixer, giving 48 kHz PCM.  Same clocking as dk_snd_chain: one
9-bit counter; ce_au on one clock in 128 (192 kHz), ce48 on one clock in 512, every ce48 clock also a ce_au clock.

    trig[4:0] = {SOUND7, SOUND6, SOUND2, SOUND1, SOUND0} = 6H {Q7, Q6, Q2, Q1, Q0}

    python3 -I dk_rs_snd_chain.py --selftest
    python3 -I dk_rs_snd_chain.py --chain FILE [--stim STIM] [--ticks N] [--vf2-phase P] [--wav WAV]
        one line per ce_au edge (tick) from reset: the inputs applied before the edge and the values the edge reads.
        STIM: change records 'tick p1(hex) p27 trig(hex, 0..1f)', ticks ascending, each holding until the next;
        without it a generated game-like stimulus.  2VF is a square, 24 ticks per half period (4 kHz), high from
        tick 24 - P.  WAV: the 48 kHz pcm.
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dk_rs_snd_common as cm  # noqa: E402
import dk_rs_snd_noise as nz  # noqa: E402
import dk_rs_snd_expl as ex  # noqa: E402
import dk_rs_snd_laser as la  # noqa: E402
import dk_rs_snd_s7 as s7  # noqa: E402
import dk_rs_snd_mix as mx  # noqa: E402
import dk_snd_dac_model as dac  # noqa: E402  (donkeykong-tango tools/)

VF2_HALF = 3072 // 128


def chain_reset():
    return dict(nz=nz.Noise(), sl=la.laser_reset(), s1=ex.reset(), s2=ex.reset(), s7=s7.s7_reset(), mix=mx.RESET,
                dm=dac.Model(), y=0)


def chain_tick(s, k, p1, p27, trig, vf2):
    """One ce_au edge, tick k counted from 0 after the reset (ce48 on k % 4 == 3).  The inputs are those applied
    since the previous edge: dk_rs_snd_noise has already clocked any 2VF rise and any SOUND6 clear among them; every
    other leaf samples its inputs at this edge.  Returns the values this edge reads (OLD): (qb, qc, v_laser, v_ex1,
    v_ex2, v_s7, dac_y, pcm), and the new pcm when this edge sets pcm_stb, else None."""
    sou0, sou1, sou2, sou6, sou7 = trig & 1, (trig >> 1) & 1, (trig >> 2) & 1, (trig >> 3) & 1, (trig >> 4) & 1
    s['nz'].edge(0, vf2, sou6)
    qb, qc = s['nz'].qb(), s['nz'].qc()
    vl, v1, v2, v7 = la.laser_out(s['sl']), ex.out(s['s1'], 'E1'), ex.out(s['s2'], 'E2'), s7.s7_out(s['s7'])
    obs = (qb, qc, vl, v1, v2, v7, s['y'], s['mix'][4])
    ce = 1 if k % 4 == 3 else 0
    s['mix'] = mx.mix_step(s['mix'], ce, vl, v1, v2, v7, s['y'])
    s['sl'] = la.laser_step(s['sl'], sou0, sou6)
    s['s1'] = ex.step(s['s1'], sou1, qb, 'E1')
    s['s2'] = ex.step(s['s2'], sou2, qc, 'E2')
    s['s7'] = s7.s7_step(s['s7'], sou7)
    if ce:
        s['y'] = s['dm'].step(p1, p27)
    return obs, (s['mix'][4] if s['mix'][5] else None)


def stim_gen(n_):
    """Game-like: SOUND6 on in long stretches with 99 ms laser shots every 0.4 s; enemy explosions every 0.8 s; a
    my-ship explosion, single and as a burst of fast retriggers; SOUND7 on for 1.5 s; a random tune on the DAC with
    P2.7 decays and a stretch of full-scale DAC steps."""
    rnd = random.Random(271)
    l0 = cm.game_latch(n_, 76800, 19008, 4000)
    l1 = cm.game_latch(n_, 153600, 9600, 40000)
    l2 = [0] * n_
    for i in range(n_):
        if 250000 <= i < 260000 or (600000 <= i < 700000 and (i // 2400) % 2 == 0):
            l2[i] = 1
    l6 = [1 if (2000 <= i < 500000 or 560000 <= i) else 0 for i in range(n_)]
    l7 = [1 if 700000 <= i < 988000 else 0 for i in range(n_)]
    code, p27, last = 0, 1, None
    for i in range(n_):
        if i % 16 == 0:
            code = rnd.choice([0, 255, rnd.randrange(256), code, 128])
        if i % 40000 == 0 and i:
            p27 = 1 - p27
        if 1000000 <= i < 1040000:
            code, p27 = (255 if (i // 400) & 1 else 0), 1
        trig = l0[i] | l1[i] << 1 | l2[i] << 2 | l6[i] << 3 | l7[i] << 4
        rec = (code, p27, trig)
        if rec != last:
            yield (i,) + rec
            last = rec


def chain_run(fn, stim, n_, vph, wav, quiet=False):
    recs = stim_gen(n_) if stim is None else (
        (int(a), int(b, 16), int(c), int(d, 16)) for a, b, c, d in (ln.split() for ln in open(stim) if ln.strip()))
    nxt = next(recs, None)
    p1, p27, trig = 0, 1, 0
    s = chain_reset()
    pcm = []
    peak = [0] * 5
    f = open(fn, 'w') if fn else None
    if f:
        f.write('// p1 p27 trig vf2 | qb qc v_laser v_ex1 v_ex2 v_s7 dac_y pcm  (one ce_au edge per line)\n')
    for k in range(n_):
        while nxt is not None and nxt[0] <= k:
            _, p1, p27, trig = nxt
            nxt = next(recs, None)
        vf2 = ((k + vph) // VF2_HALF) & 1
        obs, out = chain_tick(s, k, p1, p27, trig, vf2)
        if f:
            f.write('%02x %d %02x %d %d %d %s %s %s %s %05x %04x\n' % (
                p1, p27, trig, vf2, obs[0], obs[1], cm.h32(obs[2]), cm.h32(obs[3]), cm.h32(obs[4]), cm.h32(obs[5]),
                obs[6] & 0xFFFFF, obs[7] & 0xFFFF))
        for j in range(4):
            peak[j] = max(peak[j], abs(obs[2 + j]))
        if out is not None:
            pcm.append(out)
            peak[4] = max(peak[4], abs(out))
    if f:
        f.close()
    sat = sum(1 for v in pcm if v in (-32768, 32767))
    if not quiet:
        print('chain: %d ticks, %d pcm samples, peak |v_laser| %.3f V |v_ex1| %.3f V |v_ex2| %.3f V |v_s7| %.3f V '
              '|pcm| %d, saturated %d' % (n_, len(pcm), peak[0] / cm.VS, peak[1] / cm.VS, peak[2] / cm.VS,
                                          peak[3] / cm.VS, peak[4], sat))
    if wav:
        import struct
        import wave
        w = wave.open(wav, 'wb')
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(48000)
        w.writeframes(struct.pack('<%dh' % len(pcm), *pcm))
        w.close()
    return pcm, peak


def selftest():
    """Settle 1.2 s from reset with SOUND6 on and everything else idle (the power-up charge of C45, the envelopes and
    the coupling capacitors makes a thump first), then trigger each effect alone from that state for 0.5 s and
    report its pcm peak, against the DAC's full-scale 400 Hz square; then the generated stimulus."""
    import copy
    ok = True
    s0 = chain_reset()
    settle = 230400
    for k in range(settle):
        chain_tick(s0, k, 0, 1, 8, ((k + 5) // VF2_HALF) & 1)
    res = {}
    for nm, trig, held in (('laser (SOUND0 99 ms, SOUND6 on)', 1, False), ('enemy explosion (SOUND1 99 ms)', 2, False),
                           ('my-ship explosion (SOUND2 99 ms)', 4, False), ('SOUND7 held', 16, True),
                           ('DAC full-scale 400 Hz square', 0, True)):
        s = copy.deepcopy(s0)
        pk = 0
        for k in range(settle, settle + 96000):
            t = 8 | (trig if (held or k < settle + 19008) else 0)
            code = 255 if (trig == 0 and (k // 240) & 1) else 0
            _, out = chain_tick(s, k, code, 1, t, ((k + 5) // VF2_HALF) & 1)
            if out is not None:
                pk = max(pk, abs(out))
        res[nm] = pk
        print('%-34s pcm peak %5d' % (nm, pk))
    if res['DAC full-scale 400 Hz square'] < 1000 or max(res.values()) >= 32767:
        ok = False
    pcm, peak = chain_run(None, None, 300000, 5, None, quiet=True)
    print('generated stimulus, 300,000 ticks: |pcm| peak %d' % peak[4])
    if peak[4] >= 32767:
        ok = False
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def main():
    a = sys.argv
    if '--selftest' in a:
        sys.exit(0 if selftest() else 1)
    if '--chain' in a:
        arg = lambda k, d: a[a.index(k) + 1] if k in a else d  # noqa: E731
        chain_run(arg('--chain', None), arg('--stim', None), int(arg('--ticks', '1100000')),
                  int(arg('--vf2-phase', '5')), arg('--wav', None))
        return
    print(__doc__)


if __name__ == '__main__':
    main()
