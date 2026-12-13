"""Render the nine phase-locked stems for Totally Earthling! with NumPy.

Run from anywhere with python tools/compose_undercover.py. All oscillators,
drums, room responses and arrangements are made here. No samples required.
The loop is cut on the exact beat, including tails from the previous cycle.
"""
from pathlib import Path
import wave
import numpy as np

OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "score"
RATE = 24000
BEAT = 60 / 100
BARS = 16
N = round(BARS * 4 * BEAT * RATE)
TAU = 2 * np.pi
sin, exp = np.sin, np.exp

# Each arrangement follows the same changes. Root, fifth, four-note comping
# voicing, and a set of melody pitches arranged from low to high.
CHANGES = {
    "d": (38, 45, [53, 60, 64, 69], [57, 60, 62, 64, 65, 69, 72, 74]),
    "g": (43, 50, [53, 59, 64, 69], [55, 59, 62, 64, 65, 69, 71, 74]),
    "f": (41, 48, [52, 57, 60, 67], [57, 60, 64, 65, 67, 69, 72, 76]),
    "b": (34, 41, [53, 57, 60, 62], [53, 57, 58, 60, 62, 65, 69, 72]),
    "e": (40, 46, [55, 58, 62, 67], [58, 62, 64, 67, 70, 74, 76, 79]),
    "a": (33, 40, [55, 58, 61, 64], [57, 58, 61, 64, 67, 69, 70, 73]),
}
FORM = "dgdg fbea dgfb eada".replace(" ", "")

# The lobby hook. A two-note pickup on the last bar leads into the first.
# Positions and lengths are in quarter notes, with light swing applied later.
THEME = [
    [(0, 74, .62), (1, 69, .24), (1.5, 72, .26), (2, 65, .76), (3.5, 64, .3)],
    [(0, 65, .23), (.5, 67, .23), (1, 71, .75), (2.5, 69, .78)],
    [(0, 65, .18), (.5, 64, .22), (1, 62, 1.1), (2.5, 57, .27), (3, 60, .25), (3.5, 62, .25)],
    [(0, 64, .6), (1, 62, .23), (1.5, 59, .45)],
    [(.5, 60, .27), (1, 64, .28), (1.5, 67, .28), (2, 69, .9), (3.5, 72, .35)],
    [(0, 74, .5), (1, 72, .27), (1.5, 69, .55), (2.5, 65, .84)],
    [(.5, 67, .4), (1.5, 70, .26), (2, 67, .25), (2.5, 64, .25), (3, 62, .43)],
    [(0, 61, .93), (1.5, 64, .31), (2, 67, .31), (3, 69, .25), (3.5, 73, .27)],
    [(0, 74, .68), (1, 69, .23), (1.5, 72, .26), (2, 65, 1.03)],
    [(.5, 64, .26), (1, 65, .25), (1.5, 67, .28), (2, 71, .47), (3, 69, .53)],
    [(0, 72, .27), (.5, 69, .24), (1, 67, .25), (1.5, 64, .84), (3, 60, .68)],
    [(.5, 62, .26), (1, 65, .55), (2, 69, .35), (2.5, 65, .25), (3, 62, .3)],
    [(0, 64, .81), (1.5, 67, .29), (2, 70, .71), (3.5, 74, .23)],
    [(0, 73, .7), (1, 70, .28), (1.5, 69, .23), (2, 64, .57), (3, 61, .51)],
    [(0, 62, 1.4), (2, 65, .22), (2.5, 69, .22), (3, 72, .46)],
    [(.5, 69, .18), (1, 67, .26), (1.5, 64, .27), (3, 69, .22), (3.5, 73, .31)],
]


def ease(x):
    u = np.clip(x, 0, 1)
    return u * u * (3 - 2 * u)


def envelope(t, hold, attack, release):
    return ease(t / attack) * ease((hold + release - t) / release)


def tone(kind, hz, dur, rng):
    attack, tail = {
        "bass": (.006, .103), "reed": (.025, .108), "keys": (.009, .23),
        "bell": (.005, .41), "wood": (.003, .094), "pluck": (.004, .065),
        "pad": (.24, .56), "bow": (.015, .082), "hush": (.035, .17),
        "throb": (.008, .076), "tape": (.008, .12),
        "glock": (.004, .64), "halo": (.28, .74), "comet": (.032, .34),
    }[kind]
    t = np.arange(round(RATE * (dur + tail))) / RATE
    phase = TAU * hz * t
    env = envelope(t, dur, attack, tail)
    if kind == "bass":
        # Fingered upright, a short, sharp pull settling onto the pitch.
        p = phase + hz * .013 * (1 - exp(-52*t))
        y = sin(p) + .56*sin(2*p + .14)*exp(-4*t) + .23*sin(3*p)*exp(-8*t)
        y += .18*sin(5*p)*exp(-25*t) + .13*sin(TAU*168*t)*exp(-49*t)
        return env * y * exp(-2.4*t)
    if kind == "keys":
        # Tine piano. Unequal decay of hammer and pickup, slow tremolo.
        p = phase + .36*exp(-6.1*t)*sin(phase*3.005)
        y = sin(p) + .26*sin(phase*2.002)*exp(-4*t) + .13*sin(phase*.998)
        return env * y * exp(-2.1*t) * (.9 + .1*sin(TAU*4.6*t))
    if kind == "bell":
        y = .58*sin(phase) + .42*sin(phase*1.005)
        y += .19*sin(phase*2.005)*exp(-7*t) + .1*sin(phase*3.98)*exp(-20*t)
        return env * y * exp(-3.3*t) * (.93 + .07*sin(TAU*5*t))
    if kind == "glock":
        # Struck steel bars. Let the little inharmonic strike fade first.
        y = .78*sin(phase) + .22*sin(phase*1.002)
        y += .21*sin(phase*2.757)*exp(-11*t) + .08*sin(phase*5.405)*exp(-36*t)
        return env * y * exp(-3.4*t)
    if kind == "halo":
        # Two drifting voices open up, then fold back toward a pure sine.
        p = phase + .24*sin(TAU*.69*t) + .38*env*sin(phase*1.002)
        return env * (.55*sin(p) + .45*sin(phase*.996) + .09*sin(2.003*phase))
    if kind == "comet":
        p = phase + .27*exp(-7*t)*sin(2.003*phase)
        return env * (sin(p)+.2*sin(.999*phase)) * exp(-3.9*t)
    if kind == "wood":
        y = sin(phase) + .37*sin(phase*3.01)*exp(-26*t) + .13*sin(phase*5.76)*exp(-47*t)
        return env * y * exp(-10*t)
    if kind == "reed":
        # Breathy stopped pipe, a hint of portamento and late vibrato.
        p = phase - .005*hz*(1-exp(-33*t)) + .00031*hz*sin(TAU*5.3*t)*ease(t/.32)
        buzz = .26*sin(3*p) + .073*sin(5*p) + .12*sin(2*p)
        breath = np.convolve(rng.normal(size=t.size), np.ones(9)/9, "same")
        return env * (sin(p) + (.48+.52*exp(-6*t))*buzz + .071*breath) * (.71+.29*exp(-6*t))
    if kind == "pluck":
        p = phase + .29*(1-exp(-90*t))
        y = sin(p) + (.34*sin(2*p)+.29*sin(3*p)+.14*sin(5*p))*exp(-17*t)
        return env * y * exp(-6.9*t)
    if kind == "hush":
        p = phase + .08*sin(TAU*4.6*t) - .8*(1-exp(-22*t))
        return env * (.8*sin(p) + .2*sin(phase*1.004) + .12*sin(3*p)*exp(-6*t)) * exp(-1.7*t)
    if kind == "pad":
        p = phase + .13*sin(TAU*3.3*t)
        y = .52*sin(p*.997) + .48*sin(p*1.003) + .18*sin(p*2.001) + .065*sin(3*p)
        return env * y
    if kind == "bow":
        p = phase + .17*sin(TAU*5.3*t)
        y = .67*sin(p*.995)+.33*sin(p*1.005)
        for n, a in [(2, .33), (3, .21), (4, .13), (5, .07)]:
            y += a*sin(n*p)*exp(-8*t)
        return env * y * exp(-4*t)
    if kind == "throb":
        return env * (sin(phase)+.34*sin(2*phase)*exp(-13*t)) * exp(-5.1*t)
    p = phase + .41*sin(2.005*phase)*exp(-23*t)
    return env * (sin(p)+.15*sin(3*p)*exp(-11*t)) * exp(-3.5*t)


def drum(kind, rng):
    t = np.arange(int(.38*RATE)) / RATE
    noise = rng.standard_normal(t.size)
    soft = np.convolve(noise, np.ones(9)/3, "same")
    high = np.diff(noise, prepend=0)
    bright = np.convolve(high, np.ones(4)/2, "same")
    env = ease(t / .0015) * ease((.38 - t) / .08)
    if kind == "kick":
        p = TAU * (51*t + 1.48*(1-exp(-49*t)))
        return env * (sin(p)*exp(-13*t)+.23*sin(2*p)*exp(-39*t)+.11*soft*exp(-80*t))
    if kind == "snare":
        return env * ((.34*bright+.53*soft)*exp(-23*t)+.54*sin(TAU*189*t)*exp(-32*t))
    if kind == "rim":
        return env * (sin(TAU*428*t)+.59*sin(TAU*738*t)+.43*soft)*exp(-63*t)
    if kind == "brush":
        return env * ease(t/.028) * (.49*bright+.24*soft)*exp(-10*t)
    if kind == "hat":
        return env * (.36*high+.56*bright) * exp(-48*t)
    if kind == "flick":
        return env * (.39*bright+.4*soft+sin(TAU*1340*t)) * exp(-95*t)
    if kind == "tom":
        return env * (sin(TAU*(94*t+.73*(1-exp(-58*t))))+.15*soft*exp(-35*t))*exp(-17*t)
    if kind == "lock":
        # Pneumatic latch: body resonance, second contact, then escaping air.
        punch = sin(TAU*(105*t+.96*(1-exp(-48*t)))) * exp(-18*t)
        latch = (.48*sin(TAU*298*t)+.24*soft) * ease((t-.028)/.003)*exp(-40*(t-.028))
        air = (.32*soft+.17*bright) * ease((t-.04)/.05)*exp(-10*(t-.08))
        return env * (punch+latch+air)
    raise ValueError(kind)


class Mix:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.bus = np.zeros((2, N))

    def place(self, beat, sound, gain, pan, jitter=.005):
        # Shared, slightly lopsided eighths. Event positions use the master
        # beat rather than accumulating floating point note lengths.
        swing = .054 * (1 - abs(beat % 1 - .5) * 2)
        time = (beat + swing) * BEAT + self.rng.uniform(-jitter, jitter)
        start = round(time*RATE) % N
        gain *= self.rng.uniform(.94, 1.06)
        sides = gain * np.sqrt([1-pan, 1+pan])[:, None]
        end = min(start+len(sound), N)
        self.bus[:, start:end] += sides * sound[:end-start]
        if end-start < len(sound):
            self.bus[:, :len(sound)-(end-start)] += sides * sound[end-start:]

    def note(self, b, kind, midi, dur, level, pan=0):
        hz = 440 * 2 ** ((midi-69)/12)
        self.place(b, tone(kind, hz, dur*BEAT, self.rng), level, pan)

    def chord(self, b, kind, notes, dur, level, pan=0, spread=.007):
        for i, n in enumerate(notes):
            self.note(b+spread*i, kind, n, dur, level, pan + (i-len(notes)*.5)*.09)

    def hit(self, b, kind, level, pan=0):
        self.place(b, drum(kind, self.rng), level, pan, .0025)

    def finish(self, name, rms, room):
        # Circular convolution makes every tail audible across the seam.
        tap = np.arange(int(.78 * RATE)) / RATE
        mono = np.fft.rfft(self.bus.mean(axis=0))
        for channel, x in enumerate(self.bus):
            ir = self.rng.standard_normal(tap.size) * exp(-7.2*tap) * ease((tap-.018)/.012)
            ir = np.convolve(ir, np.hanning(15), "same")
            ir /= np.sqrt(np.sum(ir**2))
            x += room * np.fft.irfft(mono * np.fft.rfft(ir, N), N)
            x += .052*np.roll(x, round(RATE * (.067 + channel*.018)))
            x -= x.mean()
        # Soft tape compression, then a linked stereo level for the runtime mix.
        peak = np.sqrt(np.mean(self.bus**2))
        out = np.tanh(self.bus * (.265/peak))
        out *= 10**(rms/20) / np.sqrt(np.mean(out**2))
        assert np.max(np.abs(out)) < .96
        data = np.round(out.T * 32767).astype("<i2")
        with wave.open(str(OUTPUT / (name+".wav")), "wb") as wav:
            wav.setparams((2, 2, RATE, N, "NONE", "not compressed"))
            wav.writeframes(data.tobytes())
        print(f"{name:6} rms {rms:.1f}dB, peak {20*np.log10(np.abs(out).max()):.1f}dB,"
              f" seam {np.max(np.abs(out[:,0]-out[:,-1])):.5f}")


def bar(m, scene, i):
    b = i * 4
    root, fifth, voicing, scale = CHANGES[FORM[i]]
    upcoming = CHANGES[FORM[(i+1) % BARS]][0]
    turn = i % 4 == 3
    reply = i % 2 == 1
    n, h, c = m.note, m.hit, m.chord
    if scene == "lounge":
        n(b, "bass", root, .91, .76)
        n(b+1.5, "bass", fifth, .32, .44)
        n(b+2, "bass", root+12 if reply else fifth, .81, .56)
        n(b+3.5, "bass", upcoming-1, .35, .38)
        for beat, length in [(0, 1.18), (1.5, .45), (2.75 if reply else 3, .46)]:
            c(b+beat, "keys", voicing, length, .195 if beat==0 else .15, -.26)
        for beat, pitch, length in THEME[i]:
            voice = "bell" if 4 <= i <= 7 else "reed"
            n(b+beat, voice, pitch, length, .52 if voice=="bell" else .38, .13)
            if beat == 0 and i % 4 == 0:
                n(b, "bell", pitch+12, .42, .13, -.33)
        if reply:
            for j, ix in enumerate([4, 3, 1]):
                n(b+2.5+j*.5, "wood", scale[ix], .28, .18, -.45)
        h(b, "kick", .51)
        h(b+2.5, "kick", .36)
        for j in range(8):
            h(b+j*.5, "hat", .127 if j%2 else .068, .48)
        for j in (1, 3):
            h(b+j, "rim", .23, -.17)
            h(b+j, "brush", .16, -.27)
        if turn:
            for j in range(3):
                h(b+3.25+j*.25, "snare", .076+.04*j, -.25+j*.25)
    elif scene == "tailor":
        # Two-beat toy workshop. Detuned pitched wood and plucked strings
        # answer the lobby hook in a higher register.
        n(b, "bass", root, .61, .71)
        n(b+2, "bass", fifth, .48, .67)
        for j in range(4):
            c(b+.5+j, "pluck", voicing[1:], .32, .19 if j%2 else .142, -.29, .017)
            h(b+j+.5, "brush", .13, -.36)
            h(b+j, "hat", .073, .51)
        if reply:
            n(b+3, "bass", root+12, .38, .36)
            n(b+3.5, "bass", upcoming+1, .26, .29)
        for j, ix in enumerate(([4, 2, 1, 3, 4, 5], [2, 4, 5, 6, 5, 4], [5, 3, 5, 2, 1, 3], [1, 2, 4, 2, 0, 2])[i%4]):
            at = (0, .5, 1, 2, 2.5, 3.5)[j]
            if (4 <= i <= 7 or i >= 12) and j>=3:
                continue
            n(b+at, "wood", scale[ix]+(12 if i in [2, 8, 9, 10] else 0), .37, .52, .19)
            if not j % 3:
                n(b+at, "bell", scale[ix], .8, .22, .37)
        if 4 <= i <= 7 or i >= 12:
            for at, pitch, length in THEME[i]:
                if at>=1.5:
                    n(b+at, "reed", pitch, length, .35, -.1)
        h(b, "kick", .42)
        h(b+2, "kick", .29)
        for j in [1, 3]:
            h(b+j, "rim", .18, .33)
        if turn:
            for j in range(4):
                h(b+3+j*.25, "flick", .15, .38-.24*j)
    elif scene == "sneak":
        # Tip-toe bass line with a gap after each phrase to leave room for chat.
        n(b, "bass", root, .8, .62)
        n(b+1.5, "bass", root+12, .25, .32)
        n(b+2.5 if reply else b+2, "bass", fifth, .64, .5)
        if turn:
            n(b+3.5, "bass", upcoming-1, .31, .35)
        c(b+.43, "keys", voicing, .58, .119, -.29)
        c(b+2.48, "keys", voicing[1:], .31, .101, -.22)
        c(b+.08, "pad", voicing[:3], 3.4, .048, .11)
        for j in range(4):
            h(b+j+.5, "brush", .105 if j%2 else .084, .45)
        h(b+1, "rim", .099, -.25)
        h(b+3, "snare", .064, -.23)
        if i in (0, 2, 5, 8, 10, 12, 14):
            for at, pitch, length in THEME[i][:4]:
                n(b+at, "hush", pitch, length, .19, .21)
        elif i in (1, 4, 9, 11, 15):
            for j, ix in enumerate([2, 4, 5] if i < 8 else [5, 4, 2]):
                n(b+1.5+j*.5, "wood", scale[ix], .34, .21, -.32)
        if turn:
            n(b+3, "bell", scale[5], .49, .109, .4)
    elif scene == "depot":
        # Downstroke and return. Alternate between the two sides of the
        # gantry, leaving gaps for spoken calls and the hazard sounds.
        n(b, "bass", root, .66, .62)
        n(b+1.5, "pluck", root+12, .27, .33, -.24)
        n(b+2, "bass", fifth if reply else root, .51, .52)
        h(b, "kick", .41)
        h(b+2, "kick", .32)
        for beat, pan in [(1, -.34), (3, .34)]:
            h(b+beat, "lock", .34, pan)
            c(b+beat+.5, "bow", voicing[:3], .23, .11, -pan)
        c(b-.09, "pad", voicing[1:], 3.33, .063, .09)
        if turn:
            h(b+3.5, "tom", .18, -.21)
            n(b+3.5, "bass", upcoming-1, .26, .33)
        if i in (0, 2, 5, 8, 10, 12, 14, 15):
            for at, pitch, length in THEME[i]:
                n(b+at, "glock", pitch+12, length, .178, .24)
                n(b+at, "wood", pitch, .25, .12, -.19)
        elif not turn:
            for j, ix in enumerate([2, 4, 5] if i < 8 else [5, 3, 2]):
                n(b+1.5+j*.5, "keys", scale[ix], .43, .19, -.32)
    elif scene == "orbit":
        # Slow, overlapping suspensions and a broken-chord figure circling
        # the listener. Rounded attacks keep timing signals easy to hear.
        n(b-.17, "halo", root, 3.64, .39)
        n(b, "throb", root+12, .78, .29)
        n(b+2.5, "throb", fifth, .63, .24)
        for j, pitch in enumerate(voicing):
            pan = .46*sin(TAU*(i/8+j/4))
            n(b-.23+.09*j, "halo", pitch, 3.57, .123, pan)
        order = (3, 2, 1, 2, 0, 1) if reply else (0, 1, 2, 1, 3, 2)
        for j, ix in enumerate(order):
            if turn and j >= 3:
                break
            at = (.5, 1, 1.5, 2.5, 3, 3.5)[j]
            pan = .59*sin(TAU*(b+at)/8)
            pitch = voicing[ix] + (12 if 8 <= i < 12 else 0)
            n(b+at, "comet", pitch, .54, .207, pan)
            n(b+at+.75, "comet", pitch, .39, .062, -pan)
        if i in (0, 3, 5, 7, 12, 14, 15):
            for at, pitch, length in THEME[i][:3]:
                n(b+at, "hush", pitch, length+.46, .16, -.17)
    elif scene == "till":
        # Conveyor ostinato with a mechanical cross-stick and muted tines.
        n(b, "bass", root, 1.28, .59)
        n(b+2, "bass", fifth, .8, .39)
        c(b, "pad", voicing[:3], 3.73, .095, -.21)
        for j, ix in enumerate([0, 1, 2, 1, 0, 1, 3 if reply else 2, 1]):
            at = b+.5*j
            n(at, "tape", voicing[ix]-12, .32, .219 if j%2 else .271, .24)
            h(at, "rim" if j%2 else "flick", .068 if j%2 else .091, -.28 if j%2 else .25)
        c(b+1.5, "keys", voicing[1:], .45, .13, -.32)
        if reply:
            for j, ix in enumerate([5, 2, 3]):
                n(b+2+.5*j, "bell", scale[ix], .36, .14, .21)
        h(b+3, "brush", .174, -.5)
        if turn:
            h(b+3.5, "tom", .15, .36)
    elif scene == "jury":
        # No cadence or signal indicating the result. Rising, repeated swells
        # can be entered at any beat and end on receipt of the host's verdict.
        n(b-.13, "pad", root, 3.96, .41)
        c(b-.11, "pad", voicing[:3], 3.72, .176, -.19)
        for j in range(4):
            n(b+j, "throb", root+12, .5, .38)
            n(b+j+.5, "bow", voicing[0], .39, .24, .23)
            n(b+j+.75, "bow", voicing[1], .29, .17, -.32)
            length = round(RATE*BEAT*1.85)
            t = np.arange(length)/RATE
            # A very soft reverse glissando and tremolo, not a verdict cue.
            if j%2 == 0:
                f = 440*2**((voicing[2]-69)/12)
                sound = sin(TAU*f*(.963*t+.017*t*t)) * ease(t/1.02)*ease((t[-1]-t)/.16)
                m.place(b+j, sound*(.67+.33*sin(TAU*t*7.1)), .17, .53 if j else -.53)
    elif scene == "pulse":
        for j in range(4):
            h(b+j, "kick", .72 if j%2==0 else .48)
            n(b+j+.5, "throb", root+12, .36, .41)
            h(b+j+.5, "brush", .18, .26)
        for j in (1, 3):
            h(b+j, "snare", .23, -.13)
        if turn:
            h(b+3.5, "tom", .32, .34)
            h(b+3.75, "tom", .22, -.34)
    elif scene == "chase":
        for j in range(16):
            at = b+j*.25
            ix = ([0, 1, 2, 1, 0, 1, 3, 2] if reply else [0, 1, 2, 1, 3, 2, 1, 2])[j%8]
            if j%8 != 7:
                n(at, "bow", voicing[ix], .19, .25 if j%2 else .32, .24 if j%2 else -.23)
            h(at, "hat", .074 if j%2 else .131, .4)
        for j in (0, 1.5, 2.5):
            n(b+j, "bow", root+12, .38, .41, -.22)
            h(b+j, "tom", .24, -.31)
        if turn:
            for j in range(4):
                h(b+3+.25*j, "snare", .09+.03*j, -.32+j*.16)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for seed, (name, level, room) in enumerate([
        ("lounge", -19., .048), ("tailor", -19., .048), ("sneak", -20., .061),
        ("till", -19.5, .047), ("jury", -19.8, .063),
        ("pulse", -22., .021), ("chase", -22.5, .043),
        ("depot", -20., .064), ("orbit", -20., .079),
    ]):
        mix = Mix(4200+seed)
        for index in range(BARS):
            bar(mix, name, index)
        mix.finish(name, level, room)
