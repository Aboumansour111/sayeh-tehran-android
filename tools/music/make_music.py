#!/usr/bin/env python3
"""Offline music generator for Sayeh Tehran (v9.3). Builds three seamless loops by synthesis
(no samples, no external material: the output is original and free to use) and writes them as OGG
into assets/music with ffmpeg. Run from the repository root:  python3 tools/music/make_music.py

  calm   - menu / start: 84 BPM, soft pads, Rhodes-like keys, a slow santur-style arpeggio
  drive  - free driving: 116 BPM, four-on-the-floor, sidechained bass, plucked arpeggio
  chase  - chase / tense mission: 140 BPM, broken beat, driving 16th bass, stabs and a riser

The melodic material uses the Homayoun / Hejaz colour (phrygian dominant: E F G# A B C D), played
inside a modern electronic production. Each loop is rendered with one extra bar whose tail (reverb,
release) is folded back onto the start, so the loop point has no click and no gap.
Needs numpy and scipy (pip install numpy scipy) and ffmpeg on the PATH.
"""
import os
import subprocess
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
rng = np.random.default_rng(1404)


def note_hz(n):  # MIDI note number -> Hz
    return 440.0 * 2 ** ((n - 69) / 12)


def lp(x, hz, order=2):
    return sosfilt(butter(order, hz, 'low', fs=SR, output='sos'), x)


def hp(x, hz, order=2):
    return sosfilt(butter(order, hz, 'high', fs=SR, output='sos'), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)


def env_adsr(n, a, d, s, r, hold):
    a, d, r = int(a * SR), int(d * SR), int(r * SR)
    h = max(int(hold * SR) - a - d, 0)
    e = np.concatenate([np.linspace(0, 1, max(a, 1)), np.linspace(1, s, max(d, 1)), np.full(h, s), np.linspace(s, 0, max(r, 1))])
    out = np.zeros(n)
    m = min(n, len(e))
    out[:m] = e[:m]
    return out


def osc(kind, f, n, phase=0.0, detune=0.0):
    t = np.arange(n) / SR
    ph = 2 * np.pi * f * (1 + detune) * t + phase
    if kind == 'sin':
        return np.sin(ph)
    if kind == 'saw':  # band-limited enough after the filters used below
        return 2 * ((f * (1 + detune) * t + phase / (2 * np.pi)) % 1.0) - 1
    if kind == 'sq':
        return np.sign(np.sin(ph))
    if kind == 'tri':
        return 2 * np.abs(2 * ((f * t) % 1.0) - 1) - 1


def add(buf, x, at):
    at = int(at)
    if at >= len(buf):
        return
    m = min(len(x), len(buf) - at)
    buf[at:at + m] += x[:m]


# ---------------------------------------------------------------- instruments

def kick(punch=1.0):
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    f = 48 + 110 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) * np.exp(-t * 7.5) * punch
    x[:200] += rng.uniform(-1, 1, 200) * np.linspace(0.5, 0, 200)
    return np.tanh(x * 1.6) * 0.9


def snare():
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * 185 * t) * np.exp(-t * 22) * 0.5
    noise = bp(rng.uniform(-1, 1, n), 1500, 8000) * np.exp(-t * 16)
    return (body + noise * 0.9) * 0.6


def clap():
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for d in (0.0, 0.011, 0.022):
        i = int(d * SR)
        x[i:] += np.exp(-(t[: n - i]) * 60)
    x += np.exp(-t * 9) * 0.35
    return bp(rng.uniform(-1, 1, n), 900, 5000) * x * 0.55


def hat(open_=False):
    n = int((0.28 if open_ else 0.06) * SR)
    t = np.arange(n) / SR
    x = hp(rng.uniform(-1, 1, n), 7000, 4)
    return x * np.exp(-t * (9 if open_ else 70)) * (0.22 if open_ else 0.18)


def pad(freqs, dur, bright=1800):
    n = int(dur * SR)
    x = np.zeros(n)
    for f in freqs:
        for dt in (-0.004, 0.0, 0.005):
            x += osc('saw', f, n, rng.uniform(0, 6.28), dt)
    x = lp(x / (3 * len(freqs)), bright)
    return x * env_adsr(n, 0.6, 0.4, 0.85, 0.9, dur - 0.9) * 0.5


def keys(f, dur):  # soft electric-piano: sine + 2nd partial with a bell attack
    n = int((dur + 0.8) * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 3) + 0.15 * np.sin(2 * np.pi * 7 * f * t) * np.exp(-t * 14)
    return x * env_adsr(n, 0.004, 0.5, 0.5, 0.6, dur) * 0.28


def pluck(f, dur, bright=4000):  # santur-like: Karplus-Strong string
    n = int((dur + 0.6) * SR)
    p = max(int(SR / f), 2)
    buf = rng.uniform(-1, 1, p)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        buf[i % p] = 0.5 * (buf[i % p] + buf[(i + 1) % p]) * 0.996
    return lp(out, bright) * 0.35


def bass(f, dur, cutoff=600, kind='saw'):
    n = int(dur * SR)
    x = osc(kind, f, n) * 0.6 + osc('sin', f / 2 if kind == 'saw' and f > 80 else f, n) * 0.5
    return lp(x, cutoff, 2) * env_adsr(n, 0.005, 0.08, 0.8, 0.04, dur) * 0.5


def stab(freqs, dur):
    n = int(dur * SR)
    x = sum(osc('saw', f, n, 0, d) for f in freqs for d in (-0.006, 0.006))
    return lp(x / (2 * len(freqs)), 2600) * env_adsr(n, 0.003, 0.12, 0.25, 0.05, dur) * 0.4


def reverb(x, mix=0.25, decay=1.6):
    n = int(decay * SR)
    ir = rng.uniform(-1, 1, n) * np.exp(-np.arange(n) / SR * (6.9 / decay))
    ir = lp(ir, 5000)
    wet = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(ir, len(x) + n))[: len(x)]
    wet /= np.max(np.abs(wet)) + 1e-9
    return x * (1 - mix) + wet * mix * np.max(np.abs(x))


# ---------------------------------------------------------------- scale and harmony
# E phrygian dominant (Homayoun colour) over E: E F G# A B C D
SCALE = [64, 65, 68, 69, 71, 72, 74]
CHORDS = {  # roots and voicings (MIDI) for i - II - iv - i style moves of the mode
    'E': [52, 56, 59, 64], 'F': [53, 57, 60, 65], 'Am': [57, 60, 64, 69], 'Dm': [50, 53, 57, 62], 'G#dim': [56, 59, 62, 68],
}


def render(name, bpm, bars, build):
    beat = 60.0 / bpm
    bar = beat * 4
    n = int(bar * (bars + 1) * SR)
    mix = {'drums': np.zeros(n), 'music': np.zeros(n), 'bass': np.zeros(n)}
    build(mix, beat, bar, bars)
    side = np.ones(n)
    if name != 'calm':  # sidechain pump from the kick on every beat
        for b in range(int((bars + 1) * 4)):
            i = int(b * beat * SR)
            m = min(int(0.22 * SR), n - i)
            if m > 0:
                side[i:i + m] = np.minimum(side[i:i + m], 0.45 + 0.55 * np.linspace(0, 1, m) ** 0.6)
    music = reverb(mix['music'], 0.3 if name == 'calm' else 0.2, 2.4 if name == 'calm' else 1.4)
    x = mix['drums'] + mix['bass'] * side + music * (side if name != 'calm' else 1)
    x = hp(x, 28)
    # fold the extra bar (tails) onto the start: a seamless loop of exactly `bars` bars
    L = int(bar * bars * SR)
    y = x[:L].copy()
    tail = x[L:]
    y[: len(tail)] += tail
    y = np.tanh(y / (np.max(np.abs(y)) + 1e-9) * 1.25) * 0.82
    stereo = np.stack([y, np.roll(y, int(0.0004 * SR)) * 0.98], 1)
    pcm = (stereo * 32767).astype('<i2').tobytes()
    os.makedirs('assets/music', exist_ok=True)
    out = 'assets/music/%s.ogg' % name
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', '-',
                    '-c:a', 'libvorbis', '-q:a', '2', out], input=pcm, check=True)
    print(out, '%.1f s' % (L / SR), os.path.getsize(out), 'bytes')


def calm(mix, beat, bar, bars):
    prog = ['Am', 'F', 'Dm', 'E']
    for b in range(bars):
        ch = CHORDS[prog[b % 4]]
        add(mix['music'], pad([note_hz(m) for m in ch], bar, 1400) * 0.8, b * bar * SR)
        add(mix['bass'], bass(note_hz(ch[0] - 12), bar * 0.95, 300, 'sin') * 0.7, b * bar * SR)
        for k, step in enumerate([0, 1.5, 2, 3]):
            add(mix['music'], keys(note_hz(ch[(k + b) % 4] + 12), beat * 0.9) * 0.7, (b * bar + step * beat) * SR)
        if b >= 4:  # santur-like arpeggio in the mode, eighth notes
            for e in range(8):
                deg = [0, 2, 4, 3, 1, 3, 2, 5][(e + b * 3) % 8]
                add(mix['music'], pluck(note_hz(SCALE[deg] + 12), beat * 0.5) * 0.45, (b * bar + e * beat * 0.5) * SR)
        if b >= 8:
            for q in range(4):
                add(mix['drums'], hat() * 0.5, (b * bar + (q + 0.5) * beat) * SR)
            add(mix['drums'], kick(0.5), b * bar * SR)
            add(mix['drums'], kick(0.4), (b * bar + 2.5 * beat) * SR)


def drive(mix, beat, bar, bars):
    prog = ['E', 'F', 'Dm', 'E', 'Am', 'F', 'G#dim', 'E']
    riff = [0, 0, 1, 0, 2, 3, 2, 1, 0, 0, 1, 0, 4, 3, 2, 1]
    for b in range(bars):
        ch = CHORDS[prog[b % 8]]
        for q in range(4):
            add(mix['drums'], kick(), (b * bar + q * beat) * SR)
            add(mix['drums'], hat(open_=True), (b * bar + (q + 0.5) * beat) * SR)
            add(mix['drums'], hat() * 0.6, (b * bar + (q + 0.25) * beat) * SR)
            add(mix['drums'], hat() * 0.5, (b * bar + (q + 0.75) * beat) * SR)
        add(mix['drums'], clap(), (b * bar + beat) * SR)
        add(mix['drums'], clap(), (b * bar + 3 * beat) * SR)
        for e in range(8):  # offbeat bass
            add(mix['bass'], bass(note_hz(ch[0] - 12 + (12 if e % 2 else 0)), beat * 0.45, 700), (b * bar + (e * 0.5 + 0.25) * beat) * SR)
        add(mix['music'], pad([note_hz(m) for m in ch], bar, 2200) * 0.45, b * bar * SR)
        if b >= 4:
            for s16 in range(16):
                deg = riff[(s16 + (b % 2) * 4) % 16]
                if (s16 % 4) != 3:
                    add(mix['music'], pluck(note_hz(SCALE[deg] + 12), beat * 0.25, 5000) * 0.55, (b * bar + s16 * beat * 0.25) * SR)
        if b >= 8 and b % 4 == 0:
            for k, d in enumerate([4, 5, 4, 2, 1, 0]):
                add(mix['music'], keys(note_hz(SCALE[d] + 12), beat * 0.9) * 0.9, (b * bar + k * beat * 0.66) * SR)


def chase(mix, beat, bar, bars):
    prog = ['E', 'E', 'F', 'E', 'Dm', 'F', 'G#dim', 'E']
    for b in range(bars):
        ch = CHORDS[prog[b % 8]]
        for pos in [0, 0.75, 1.5, 2.5, 2.75]:  # broken beat
            add(mix['drums'], kick(), (b * bar + pos * beat) * SR)
        for pos in [1, 3]:
            add(mix['drums'], snare(), (b * bar + pos * beat) * SR)
        if b % 2 == 1:
            add(mix['drums'], snare() * 0.5, (b * bar + 3.75 * beat) * SR)
        for s16 in range(16):
            add(mix['drums'], hat() * (0.8 if s16 % 2 else 0.45), (b * bar + s16 * beat * 0.25) * SR)
            note = ch[0] - 12 + (7 if s16 % 8 == 6 else 0) + (1 if s16 == 15 else 0)
            add(mix['bass'], bass(note_hz(note), beat * 0.22, 900 + 500 * (s16 % 4 == 0)), (b * bar + s16 * beat * 0.25) * SR)
        for pos in [0, 1.5, 3]:
            add(mix['music'], stab([note_hz(m + 12) for m in ch[1:]], beat * 0.3) * 0.8, (b * bar + pos * beat) * SR)
        if b >= 4:
            mel = [4, 5, 4, 2, 4, 5, 6, 5, 4, 2, 1, 2, 4, 2, 1, 0]
            for s8 in range(8):
                deg = mel[(s8 + (b % 2) * 8) % 16]
                add(mix['music'], pluck(note_hz(SCALE[deg] + 24), beat * 0.5, 6000) * 0.5, (b * bar + s8 * beat * 0.5) * SR)
        if b % 8 == 7:  # riser into the next phrase
            n = int(bar * SR)
            t = np.arange(n) / SR
            r = bp(rng.uniform(-1, 1, n), 800, 9000) * (t / t[-1]) ** 2 * 0.35
            add(mix['music'], r, b * bar * SR)


if __name__ == '__main__':
    render('calm', 84, 16, calm)
    render('drive', 116, 24, drive)
    render('chase', 140, 24, chase)
