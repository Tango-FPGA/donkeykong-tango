#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
"""dk_rs_snd_common.py -- part values, fixed-point helpers and instance constants shared by the Radar Scope
(TRS2-03-SOU / TRS2-04-SOU, Radar_Scope_Schematics.pdf page 11) sound reference models dk_rs_snd_*.py.

The Radar Scope effects are built from the same circuit primitives as Donkey Kong's (CD4049 oscillators, NE556 VCOs,
latch-triggered one-shots, emitter followers), so these models reuse the Donkey Kong sound model,
donkeykong-tango tools/dk_snd_model.py, for the shared primitives (invosc_step, cvmix_step, a555_step, trig_step,
efrc_step, noise_edge) and its fixed-point conventions (V32 = volts x 2^26, (K, SH) coefficients, ce_au = 192 kHz).
That file is found next to this one (tools/), else in $DK_TOOLS.

Every constant is computed from the part values below; nothing is typed in by hand except the two CD4049 switching
threshold pairs, which are the Donkey Kong model's fits (see TH_TYPE1 / TH_TYPE2).

    python3 -I dk_rs_snd_common.py --selftest      check the helpers against Donkey Kong's published constants and
                                                    report the oscillator frequencies against MAME's model
    python3 -I dk_rs_snd_common.py                  print every Radar Scope constant
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def _find_dk():
    for d in (HERE, os.environ.get('DK_TOOLS', '')):
        if d and os.path.isfile(os.path.join(d, 'dk_snd_model.py')):
            return d
    sys.exit('dk_rs_snd_common.py: tools/dk_snd_model.py of donkeykong-tango not found (set DK_TOOLS)')


DK_TOOLS = _find_dk()
if DK_TOOLS not in sys.path:
    sys.path.insert(0, DK_TOOLS)
import dk_snd_model as dk  # noqa: E402

V, coef, krc, mul, step, par = dk.V, dk.coef, dk.krc, dk.mul, dk.step, dk.par
FS, FS48, VS = dk.FS, dk.FS48, dk.VS
V5, VD, VCL, VBE, VBE_EF, VOH555, VNOISE, VCLAMP = (dk.V5, dk.VD, dk.VCL, dk.VBE, dk.VBE_EF, dk.VOH555, dk.VNOISE,
                                                    dk.VCLAMP)
invosc_step, cvmix_step, a555_step = dk.invosc_step, dk.cvmix_step, dk.a555_step
trig_step, efrc_step, efrc_out, noise_edge = dk.trig_step, dk.efrc_step, dk.efrc_out, dk.noise_edge
cvmix_consts, a555_consts, trig_consts, efrc_consts = dk.cvmix_consts, dk.a555_consts, dk.trig_consts, dk.efrc_consts
h32, latch_pattern, game_latch, resets = dk.h32, dk.latch_pattern, dk.game_latch, dk.resets

K = 1e3
u = 1e-6
n = 1e-9

# ------------------------------------------------------------------------------------------------- part values
# TRS2-03-SOU sheet (page 11).  Where MAME 0.264 radarscp_discrete (dkong_a.cpp 504-575, 621-746) differs, MAME_DIFF
# lists its value; the sheet's value is used.
PARTS = dict(
    # laser, SOUND0 (enabled by SOUND6): 4049 3C osc R57 (R) R58 (Rp) C53; CV network R56 R55 R54 C51; 556 3B half A
    # R52 R53 C49; pulse network: LS05 2I pull-up R39, R18, C22, node P with D5 and an unlabelled 10K to ground (RL),
    # R38 to Tr6's collector (Tr6 base through R37 from the 556 output); output C33, R16 into R15; R14 to the mix
    R57=4.3 * K, R58=43 * K, C53=3.3 * u, R56=12 * K, R55=10 * K, R54=1.2 * K, C51=3.3 * u,
    R52=47 * K, R53=27 * K, C49=10 * n,
    R39=1 * K, R18=4.7 * K, C22=47 * u, RL=10 * K, R38=1 * K, C33=4.7 * u, R16=5.6 * K, R15=5.6 * K, R14=10 * K,
    # enemy explosion, SOUND1: LS05 2I pull-up RPU1 10K, C31, R32 into Tr5; R31 R30 C30; noise QB and the envelope
    # into Tr4 (D6, D7 + D8); Tr4: R29 (emitter), R28 (series), C29, R27 then R26 to ground; R25 to the mix
    RPU1=10 * K, C31=1 * u, R32=10 * K, R31=100 * K, R30=10 * K, C30=10 * u,
    R29=4.7 * K, R28=150.0, C29=1 * u, R27=10 * K, R26=5.1 * K, R25=10 * K,
    # my-ship explosion, SOUND2: pull-up RPU2 10K, C20, R9 into Tr2; R8 R7 C19; noise QC (D2 + D3) and D1 into Tr1;
    # Tr1: R6, R5, C18, R4 then R3; R2 to the mix
    RPU2=10 * K, C20=1 * u, R9=10 * K, R8=100 * K, R7=10 * K, C19=22 * u,
    R6=4.7 * K, R5=750.0, C18=1 * u, R4=2 * K, R3=5.1 * K, R2=10 * K,
    # SOUND7: 4049 3C osc R62 (R) R61 (Rp) C54; CV network R63 R60 R59 C50; 556 half B R50 R51 C48; 4049 3A
    # three-inverter osc R48 (R) R49 (Rp) C47, first inverter's output through R47 to Tr9 (emitter follower);
    # R46 into C45; R45 to node M; D10 from M to Tr8's collector (C44 to ground there; Tr8 base through R41 from the
    # 556 output); M -> C46 -> R43 into R44; R42 to the mix
    R62=2 * K, R61=20 * K, C54=1 * u, R63=130.0, R60=10 * K, R59=1.2 * K, C50=3.3 * u,
    R50=47 * K, R51=27 * K, C48=33 * n,
    R48=18 * K, R49=3.3e6, C47=22 * u, R46=1 * K, C45=22 * u, R45=1 * K, C44=68 * n, C46=1 * u, R43=5.1 * K,
    R44=3.9 * K, R42=10 * K,
    # DAC path into the mix: the Sallen-Key output across VR3 (10K), wiper through R1
    R1=10 * K, VR3=10 * K,
)

MAME_DIFF = dict(
    RL='1K: MAME passes R38 as RCDISC_MODULATED R4 (the resistor to ground at node P); the sheet has a 10K there',
    R9='20K: MAME passes RS_R9*2 as the trigger base resistor',
    R27='2K: MAME "10k in schematics - but will oscillate"',
    C44='omitted by MAME (its Tr8 gate is ideal)',
    R45='MAME loads C45 by R45 at all times; on the sheet R45 conducts only through D10 into Tr8 or C44',
)

# Device and setting values the sheet leaves open (MAME's, or the Donkey Kong model's).
DEVICE = dict(
    VR3_POS=0.35,            # PORT_ADJUSTER(35, "VR2 - DAC Volume") for radarscp (dkong.cpp 1115); a set-up pot
    RF_MIX=3.6 * K,          # the mix node's load: the Tr9 TV-audio stage (R11 43K, R12 100K, R13 1K, R34 150,
                             # C32 33 uF), the same stage and values as Donkey Kong's Q3, so the DK model's 3.6K
    R_AMP=100 * K, C_AMP=1 * u,   # MAME's coupling capacitor into the stage (cAmp, 100K "final stage impedance")
    R_OUT=1 * K, C_OUT=33 * u,    # MAME radarscp: CRFILTER(NODE_295, NODE_294, 1000, DK_C13), 4.8 Hz
    OUT_SCALE=32767.0 / 5.0 * 3.0 * 0.7,   # DISCRETE_OUTPUT gain 3 x the "mono" route 0.7 (dkong_a.cpp 1360)
    MAME_RF=10 * K,          # MAME radarscp_mixer_desc rF (load at the node)
)

# CD4049 switching thresholds (volts) of the ideal-switch oscillator model: the Donkey Kong model's fits to MAME's
# CD4049 transfer curve (walk: two inverters, Rp / R = 10; jump: three inverters).  They depend on the stage count
# and Rp / R only, not on the time scale: the Radar Scope two-inverter oscillators have Rp / R = 10 as well.
TH_TYPE2 = (2.481, 2.927)
TH_TYPE1 = (2.316, 2.978)


def invosc_consts(R, Rp, C, th):
    """dk_snd_invosc parameters for R (charge), Rp (to the first input), C and thresholds th = (VT_UP, VT_DN)."""
    ratio = Rp / (R + Rp)
    ser, ppar = krc(R * C), krc(par(R, Rp) * C)
    cl = dk.DV['CD40_CLAMP']
    return dict(K_SER=ser[0], SH_SER=ser[1], K_PAR=ppar[0], SH_PAR=ppar[1], VT_UP=V(th[0]), VT_DN=V(th[1]),
                T_RAT=V(5.0 * ratio), T_CLL=V(-cl * (1 - ratio)), T_CLH=V((5.0 + cl) * (1 - ratio)))


def cvmix0_consts(R2, R3, R4, C):
    """dk_snd_cvmix parameters for a CV network with no latch input (lat tied to 0): the oscillator through R3, R2 to
    ground at the junction, R4 into the CV pin with C.  The lat = 1 set is a copy of the lat = 0 set (unused)."""
    c = cvmix_consts(1 * K, R2, R3, R4, C)
    c['K1'], c['SH1'], c['T10'], c['T11'] = c['K0'], c['SH0'], c['T00'], c['T01']
    return c


P = PARTS
C = {}


def build():
    if C:
        return C
    C['OSC_L'] = invosc_consts(P['R57'], P['R58'], P['C53'], TH_TYPE2)
    C['CV_L'] = cvmix0_consts(P['R55'], P['R56'], P['R54'], P['C51'])
    C['A555_L'] = a555_consts(P['R52'], P['R53'], P['C49'])
    C['OSC_FM'] = invosc_consts(P['R62'], P['R61'], P['C54'], TH_TYPE2)
    C['CV_7'] = cvmix0_consts(P['R60'], P['R63'], P['R59'], P['C50'])
    C['A555_7'] = a555_consts(P['R50'], P['R51'], P['C48'])
    C['OSC_LFO'] = invosc_consts(P['R48'], P['R49'], P['C47'], TH_TYPE1)
    C['TRIG_E1'] = trig_consts(P['RPU1'], P['C31'], P['R32'], P['R31'], P['R30'], P['C30'])
    C['EF_E1'] = efrc_consts(P['R29'], P['R28'], P['R27'], P['R26'], P['C29'])
    C['TRIG_E2'] = trig_consts(P['RPU2'], P['C20'], P['R9'], P['R8'], P['R7'], P['C19'])
    C['EF_E2'] = efrc_consts(P['R6'], P['R5'], P['R4'], P['R3'], P['C18'])
    return C


# Thevenin source resistance each effect presents to its mixer resistor (its output divider, capacitors short).
def thevenin():
    return dict(laser=par(P['R15'], P['R16']), ex1=par(P['R27'], P['R26']), ex2=par(P['R4'], P['R3']),
                s7=par(P['R43'], P['R44']),
                dac=DEVICE['VR3_POS'] * (1 - DEVICE['VR3_POS']) * P['VR3'])


# ------------------------------------------------------------------------------------------------- self-test
# Donkey Kong's instance constants, as in its RTL (rtl/dk/: dk_snd_invosc / cvmix / 555cv / trig / efrc and their users).
DK_PUBLISHED = dict(
    OSC_JUMP=dict(K_SER=188288, SH_SER=31, K_PAR=189315, SH_PAR=31, VT_UP=155424129, VT_DN=199850197,
                  T_RAT=333724007, T_CLL=-36406, T_CLH=1856719),
    OSC_WALK=dict(K_SER=260096, SH_SER=31, K_PAR=143052, SH_PAR=30, VT_UP=166497092, VT_DN=196427645,
                  T_RAT=305040291, T_CLL=-610081, T_CLH=31114110),
    A555_WALK=dict(K_CH=142978, SH_CH=26, K_DIS=195570, SH_DIS=25),
    TRIG_STOMP=dict(K_EC=246495, SH_EC=34, K_ED=169453, SH_ED=30, K_T1=139792, SH_T1=29, G_T1=131072, SH_G=18),
    EF_STOMP=dict(K_ON=256645, SH_ON=25, G_ON=237098, K_OFF=226533, G_E=226069),
)


def osc_hz(c, n_=400000):
    """Frequency of the fixed-point oscillator (dk_snd_invosc) from its g changes."""
    st, prev, ch = (0, 0), 0, []
    for i in range(n_):
        st = invosc_step(st, c)
        if st[1] != prev:
            ch.append(i)
        prev = st[1]
    per = ch[-1] - ch[-3]
    return FS / per


def selftest():
    ok = True
    dkp = dk.PARTS
    mine = dict(OSC_JUMP=invosc_consts(dkp['R38'], dkp['R39'], dkp['C26'], TH_TYPE1),
                OSC_WALK=invosc_consts(dkp['R47'], dkp['R48'], dkp['C30'], TH_TYPE2),
                A555_WALK=a555_consts(dkp['R42'], dkp['R43'], dkp['C28']),
                TRIG_STOMP=trig_consts(dkp['R10'], dkp['C21'], dkp['R9'], dkp['R8'], dkp['R7'], dkp['C20']),
                EF_STOMP=efrc_consts(dkp['R6'], dkp['R5'], dkp['R4'], dkp['R3'], dkp['C19']))
    for nm, ref in DK_PUBLISHED.items():
        for k, v in ref.items():
            if mine[nm][k] != v:
                print('FAIL %s %s = %d, Donkey Kong spec %d' % (nm, k, mine[nm][k], v))
                ok = False
    print('Donkey Kong constants rebuilt from its part values: %s' % ('equal to the spec' if ok else 'DIFFER'))
    c = build()
    # The Radar Scope 556 half B equals Donkey Kong's walk 556 (47K, 27K, 33 nF).
    for k in ('K_CH', 'SH_CH', 'K_DIS', 'SH_DIS'):
        if c['A555_7'][k] != DK_PUBLISHED['A555_WALK'][k]:
            print('FAIL A555_7 %s' % k)
            ok = False
    # Oscillators against MAME's inverter-oscillator step (48 kHz, its CD4049 transfer curve).
    for nm, (R, Rp, Cc, stages) in dict(OSC_L=(P['R57'], P['R58'], P['C53'], 2),
                                        OSC_FM=(P['R62'], P['R61'], P['C54'], 2),
                                        OSC_LFO=(P['R48'], P['R49'], P['C47'], 3)).items():
        th, tl = dk.mame_invosc_halves(R, Rp, Cc, stages)
        mhz = 1.0 / (th + tl)
        fhz = osc_hz(c[nm], 1200000 if nm == 'OSC_LFO' else 200000)
        dev = fhz / mhz - 1
        print('%-8s model %.3f Hz, MAME %.3f Hz (%+.1f %%)' % (nm, fhz, mhz, 100 * dev))
        lim = 0.06 if nm == 'OSC_FM' else 0.01
        if abs(dev) > lim:
            print('FAIL %s frequency' % nm)
            ok = False
    print('(OSC_FM: MAME feeds G2 back one 48 kHz sample late; at RC = 2 ms that lowers its frequency by about 5 %;'
          ' the thresholds are a property of the inverter and are taken where MAME resolves the RC well.)')
    print('SELFTEST %s' % ('PASS' if ok else 'FAIL'))
    return ok


def show():
    c = build()
    for nm in sorted(c):
        print(nm)
        for k, v in c[nm].items():
            print('  %-7s = %d' % (k, v))
    print('Thevenin source resistances (ohms):', {k: round(v, 1) for k, v in thevenin().items()})


if __name__ == '__main__':
    if '--selftest' in sys.argv:
        sys.exit(0 if selftest() else 1)
    show()
