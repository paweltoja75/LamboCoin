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
fm = 1900 + 250 * np.sin(2 * np.pi * 23 * tt) + 80 * rng.standard_normal(n).cumsum() / np.sqrt(n)
screech = np.sin(2 * np.pi * np.cumsum(fm) / RATE) * 0.7 + lowpass(rng.standard_normal(n), 2) * 0.3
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
