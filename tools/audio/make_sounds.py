# Generuje proste efekty dźwiękowe gry (bez cudzych nagrań): syrena, wypadek,
# pisk opon, power-up, nitro. Uruchom: python3 tools/audio/make_sounds.py
import os, wave
import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sounds")
rng = np.random.default_rng(7)


def save(name, x):
    x = np.clip(x / max(1e-6, np.max(np.abs(x))) * 0.9, -1, 1)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def t(sec):
    return np.arange(int(RATE * sec)) / RATE


def env(n, a, r):
    e = np.ones(n)
    ai, ri = int(RATE * a), int(RATE * r)
    e[:ai] = np.linspace(0, 1, ai)
    e[n - ri:] *= np.linspace(1, 0, ri)
    return e


def lowpass(x, k):
    return np.convolve(x, np.ones(k) / k, mode="same")


# Syrena: europejskie "na-no" (dwa tony), pętla 2 s
tt = t(2.0)
f = np.where((tt % 1.0) < 0.5, 660.0, 880.0)
ph = 2 * np.pi * np.cumsum(f) / RATE
siren = np.sign(np.sin(ph)) * 0.35 + np.sin(ph) * 0.65
siren = lowpass(siren, 4)
save("siren.wav", siren)

# Wypadek: uderzenie (niskie), trzask blachy i sypiące się szkło
tt = t(1.4)
n = len(tt)
boom = np.sin(2 * np.pi * 55 * tt * (1 - tt * 0.3)) * np.exp(-tt * 6)
crunch = lowpass(rng.standard_normal(n), 3) * np.exp(-tt * 4.5)
glass = rng.standard_normal(n) * (rng.random(n) < 0.02) * np.exp(-(tt - 0.15).clip(0) * 3)
save("crash.wav", boom * 1.6 + crunch * 0.8 + glass * 1.2)

# Pisk opon: szum przefiltrowany wokół ~2 kHz z drżeniem
tt = t(0.7)
n = len(tt)
fm = 1200 + 180 * np.sin(2 * np.pi * 23 * tt) + 80 * rng.standard_normal(n).cumsum() / np.sqrt(n)
screech = np.sin(2 * np.pi * np.cumsum(fm) / RATE) * 0.4 + lowpass(rng.standard_normal(n), 3) * 0.6
save("screech.wav", screech * env(n, 0.03, 0.25))

# Power-up: wznoszące się arpeggio
tt = t(0.45)
notes = [523, 659, 784, 1046]
pu = np.zeros(len(tt))
for i, fr in enumerate(notes):
    s = int(i * 0.09 * RATE)
    seg = tt[: len(tt) - s]
    pu[s:] += np.sin(2 * np.pi * fr * seg) * np.exp(-seg * 7)
save("powerup.wav", pu)

# Nitro / przelot: szum z rosnącą wysokością
tt = t(0.9)
n = len(tt)
noise = rng.standard_normal(n)
whoosh = np.zeros(n)
for k, a in [(12, 1.0), (6, 0.6), (3, 0.3)]:
    whoosh += lowpass(noise, k) * a
whoosh *= np.sin(np.pi * tt / tt[-1]) ** 2
save("nitro.wav", whoosh)

# Tarcza: metaliczne "dzyń"
tt = t(0.6)
shield = sum(np.sin(2 * np.pi * fr * tt) * np.exp(-tt * d) for fr, d in [(1200, 6), (1810, 8), (2650, 10)])
save("shield.wav", shield)
print("ok")


# ---------- Silnik (pętla 1 s): V10, kilka harmonicznych + nierówny takt + szum ----------
tt = t(1.0)
n = len(tt)
base = 90.0  # całkowita liczba okresów w 1 s -> pętla bez trzasku
engine = np.zeros(n)
for k, a in [(1, 1.0), (2, 0.55), (3, 0.35), (4, 0.22), (5, 0.18), (7, 0.1), (10, 0.06)]:
    engine += a * np.sin(2 * np.pi * base * k * tt + k * 0.7)
# "Bulgotanie": modulacja amplitudy takiem zapłonu
engine *= 0.75 + 0.25 * np.sin(2 * np.pi * 45 * tt) ** 2
engine += lowpass(rng.standard_normal(n), 6) * 0.25
engine = np.tanh(engine * 1.4)
save("engine.wav", lowpass(engine, 3))

# ---------- Muzyka: synthwave 120 BPM, 8 taktów (16 s), pętla ----------
bpm = 120
beat = 60 / bpm
bars = 8
total = bars * 4 * beat
tt = t(total)
n = len(tt)
music = np.zeros(n)


def note(freq, start, dur, kind="saw", amp=1.0, decay=3.0):
    s = int(start * RATE)
    e = min(n, s + int(dur * RATE))
    seg = np.arange(e - s) / RATE
    if kind == "saw":
        w = 2 * ((seg * freq) % 1.0) - 1
    elif kind == "square":
        w = np.sign(np.sin(2 * np.pi * freq * seg))
    else:
        w = np.sin(2 * np.pi * freq * seg)
    env = np.exp(-seg * decay)
    att = min(len(seg), int(0.005 * RATE))
    env[:att] *= np.linspace(0, 1, att)
    music[s:e] += w * env * amp


A2, F2, C3, G2 = 110.0, 87.31, 130.81, 98.0
chords = [  # Am F C G
    [220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [261.63, 329.63, 392.0], [196.0, 246.94, 293.66]]
roots = [A2, F2, C3, G2]
for bar in range(bars):
    ci = (bar // 2) % 4
    t0 = bar * 4 * beat
    # Bas: ósemki
    for i in range(8):
        note(roots[ci] / 2, t0 + i * beat / 2, beat / 2 * 0.9, "saw", 0.35, 6.0)
    # Pad: akord na cały takt
    for f in chords[ci]:
        note(f, t0, 4 * beat, "saw", 0.06, 0.4)
    # Arpeggio: szesnastki z wyższej oktawy
    for i in range(16):
        f = chords[ci][i % 3] * 2
        note(f, t0 + i * beat / 4, beat / 4 * 0.8, "square", 0.05, 10.0)
    for b in range(4):
        tb = t0 + b * beat
        # Stopa
        s = int(tb * RATE)
        seg = np.arange(int(0.25 * RATE)) / RATE
        kick = np.sin(2 * np.pi * (50 + 90 * np.exp(-seg * 30)) * seg) * np.exp(-seg * 9)
        music[s:s + len(seg)] += kick[: n - s] * 0.9
        # Werbel na 2 i 4
        if b % 2 == 1:
            seg = np.arange(int(0.2 * RATE)) / RATE
            sn = lowpass(rng.standard_normal(len(seg)), 2) * np.exp(-seg * 14) * 0.35
            music[s:s + len(seg)] += sn[: n - s]
        # Hi-hat na ósemkach
        for h in range(2):
            sh = int((tb + h * beat / 2) * RATE)
            seg = np.arange(int(0.05 * RATE)) / RATE
            hh = (rng.standard_normal(len(seg)) - lowpass(rng.standard_normal(len(seg)), 2)) * np.exp(-seg * 60) * 0.12
            music[sh:sh + len(seg)] += hh[: n - sh]
music = np.tanh(lowpass(music, 2) * 0.9)
save("music.wav", music)
print("engine + music ok")
