# Generuje wszystkie dźwięki i muzykę gry w Unity (bez cudzych nagrań, sama synteza).
#   python3 tools/unity/make_audio.py
# Wynik: unity/Assets/Resources/Audio/*.wav (44.1 kHz, 16 bit).
# Silniki to pętle grane w grze z pitch zależnym od prędkości (obroty).
import os
import wave

import numpy as np

RATE = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "unity", "Assets", "Resources", "Audio")
rng = np.random.default_rng(42)


def save(name, x, peak=0.9, stereo=None):
    os.makedirs(OUT, exist_ok=True)
    if stereo is not None:
        l, r = x, stereo
        m = max(1e-6, np.max(np.abs(l)), np.max(np.abs(r)))
        data = np.stack([l, r], axis=1) / m * peak
        ch = 2
    else:
        data = x / max(1e-6, np.max(np.abs(x))) * peak
        ch = 1
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((np.clip(data, -1, 1) * 32767).astype(np.int16).tobytes())


def T(sec):
    return np.arange(int(RATE * sec)) / RATE


def env_ar(n, a, r, curve=2.0):
    e = np.ones(n)
    ai = max(1, int(RATE * a))
    ri = max(1, int(RATE * r))
    e[:ai] = np.linspace(0, 1, ai)
    e[n - ri:] *= np.linspace(1, 0, ri) ** curve
    return e


def exp_decay(n, tau):
    return np.exp(-np.arange(n) / (RATE * tau))


def onepole_lp(x, fc):
    a = np.exp(-2 * np.pi * fc / RATE)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s = (1 - a) * x[i] + a * s
        y[i] = s
    return y


def lp(x, fc, order=2):
    # szybki filtr dolnoprzepustowy (FFT), wystarczy do syntezy offline
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    H = 1 / np.sqrt(1 + (f / max(fc, 1)) ** (2 * order))
    return np.fft.irfft(X * H, len(x))


def hp(x, fc, order=2):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    H = 1 / np.sqrt(1 + (max(fc, 1) / np.maximum(f, 1e-3)) ** (2 * order))
    return np.fft.irfft(X * H, len(x))


def bp(x, lo, hi):
    return hp(lp(x, hi), lo)


def noise(n):
    return rng.uniform(-1, 1, n)


def saw(ph):
    return 2 * (ph % 1.0) - 1


def softclip(x, drive=1.0):
    return np.tanh(x * drive)


def reverb(x, mix=0.25, room=0.82):
    y = x.copy()
    out = np.zeros(len(x) + RATE)
    out[:len(x)] = x
    for d, g in ((1557, room), (1617, room * 0.97), (1491, room * 0.95), (1422, room * 0.93)):
        buf = np.zeros_like(out)
        for k in range(1, 9):
            off = d * k
            if off >= len(out):
                break
            buf[off:] += out[:len(out) - off] * (g ** k)
        y = y + mix * 0.25 * buf[:len(x)]
    return y


def loop_crossfade(x, fade):
    # bezszwowa pętla: koniec wtapia się w początek
    f = int(RATE * fade)
    a = x[:-f].copy()
    tail = x[-f:]
    w = np.linspace(0, 1, f)
    a[:f] = a[:f] * w + tail * (1 - w)
    return a


# ---------------- Silniki ----------------
def engine(name, fire_hz, cyl_char, rough, bright, crackle=0.0, dur=2.0):
    """fire_hz = częstotliwość zapłonu przy bazowych obrotach (pitch=1)."""
    n = int(RATE * (dur + 0.25))
    t = np.arange(n) / RATE
    # lekkie wahania obrotów -> żywszy dźwięk
    wob = 1 + 0.004 * np.sin(2 * np.pi * 3.1 * t) + 0.002 * np.sin(2 * np.pi * 7.3 * t)
    ph = np.cumsum(fire_hz * wob) / RATE
    x = np.zeros(n)
    # impulsy zapłonu o nierównej sile (charakter cylindrów)
    for k, (h, amp) in enumerate(cyl_char):
        x += amp * np.sin(2 * np.pi * ph * h + k * 0.7)
    # "pulsy" wydechu: piła przepuszczona przez filtr
    pulse = saw(ph) ** 3
    x += 0.6 * lp(pulse, bright)
    # nierównomierność pracy
    sub = np.sin(2 * np.pi * ph * 0.5) * rough
    x *= (1 + 0.35 * sub)
    rumble = lp(noise(n), 180) * 0.6 * rough
    x += rumble
    x += 0.08 * bp(noise(n), 1500, 5000) * (0.5 + 0.5 * np.sin(2 * np.pi * ph))
    if crackle > 0:
        c = (rng.random(n) < crackle / RATE * 40).astype(float)
        c = np.convolve(c, exp_decay(400, 0.002), mode="same")
        x += 0.5 * bp(c * noise(n), 400, 4000)
    x = softclip(x * 1.6, 1.2)
    x = lp(x, bright * 2.5)
    save(name, loop_crossfade(x, 0.25), 0.8)


engine("engine_stock", 90, [(1, 1.0), (2, 0.45), (3, 0.2), (4, 0.1)], 0.25, 900)
engine("engine_sport", 105, [(1, 1.0), (1.5, 0.35), (2, 0.6), (3, 0.35), (4, 0.2)], 0.45, 1400, crackle=1.0)
engine("engine_race", 125, [(1, 0.9), (0.5, 0.5), (2, 0.7), (3, 0.5), (5, 0.25), (6, 0.15)], 0.7, 2200, crackle=3.0)
engine("engine_v12", 140, [(1, 1.0), (2, 0.8), (3, 0.6), (4, 0.45), (6, 0.3), (8, 0.15)], 0.2, 3000)

# Tesla: elektryczny świst + niski szum
n = int(RATE * 2.25)
t = np.arange(n) / RATE
x = 0.6 * np.sin(2 * np.pi * 620 * t) + 0.3 * np.sin(2 * np.pi * 1240 * t + 0.3) + 0.2 * np.sin(2 * np.pi * 310 * t)
x *= 1 + 0.1 * np.sin(2 * np.pi * 5 * t)
x += 0.5 * lp(noise(n), 400) + 0.15 * bp(noise(n), 2000, 6000)
save("tesla_hum", loop_crossfade(x, 0.25), 0.6)

# ---------------- Efekty ----------------
# Wystrzał z wydechu (płomień): krótki huk + trzaski
n = int(RATE * 0.45)
x = np.zeros(n)
for k, (at, amp) in enumerate([(0.0, 1.0), (0.07, 0.6), (0.12, 0.8), (0.21, 0.45), (0.29, 0.3)]):
    i = int(at * RATE)
    m = n - i
    burst = noise(m) * exp_decay(m, 0.012 + 0.004 * k)
    burst = lp(burst, 2500) + 0.6 * np.sin(2 * np.pi * 70 * np.arange(m) / RATE) * exp_decay(m, 0.02)
    x[i:] += amp * burst
save("backfire", softclip(x * 2.5), 0.95)

# Moneta: jasny dwutonowy dzwonek
def chime(freqs, dur, tau, name, sparkle=0.0):
    n = int(RATE * dur)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for i, f in enumerate(freqs):
        st = int(i * 0.055 * RATE)
        tt = t[: n - st]
        tone = np.sin(2 * np.pi * f * tt) + 0.35 * np.sin(2 * np.pi * 2.01 * f * tt) + 0.12 * np.sin(2 * np.pi * 3.98 * f * tt)
        x[st:] += tone * exp_decay(n - st, tau)
    if sparkle:
        x += sparkle * bp(noise(n), 6000, 12000) * exp_decay(n, 0.05)
    x *= env_ar(n, 0.002, 0.05)
    save(name, x, 0.7)


chime([1568, 2349], 0.35, 0.09, "coin", 0.15)
chime([1319, 1760, 2637], 0.6, 0.16, "coin_big", 0.25)
chime([523, 659, 784, 1047, 1319], 0.9, 0.2, "mult_up", 0.2)
chime([784, 988, 1175, 1568], 0.7, 0.18, "powerup", 0.3)
chime([1047, 1319, 1568, 2093], 0.8, 0.25, "ui_buy", 0.35)
chime([880, 1320], 0.25, 0.05, "ui_equip", 0.1)

# Klik UI
n = int(RATE * 0.06)
x = np.sin(2 * np.pi * 1800 * np.arange(n) / RATE) * exp_decay(n, 0.008) + 0.3 * noise(n) * exp_decay(n, 0.003)
save("ui_click", x, 0.5)

# Wjazd na rampę: metaliczny stuk + świst powietrza w górę
n = int(RATE * 0.9)
t = np.arange(n) / RATE
clank = sum(np.sin(2 * np.pi * f * t) * exp_decay(n, 0.06) for f in (180, 467, 912, 1530)) * 0.5
sweep = bp(noise(n), 300, 3000) * np.sin(np.pi * np.clip(t / 0.9, 0, 1)) * 0.8
save("ramp", clank + sweep, 0.85)

# Lądowanie: dudnienie zawieszenia + krótki pisk
n = int(RATE * 0.6)
t = np.arange(n) / RATE
thud = np.sin(2 * np.pi * (60 + 40 * np.exp(-t * 20)) * t) * exp_decay(n, 0.09)
thud += 0.6 * lp(noise(n), 300) * exp_decay(n, 0.05)
squeal = 0.25 * np.sin(2 * np.pi * (2100 + 120 * np.sin(2 * np.pi * 30 * t)) * t) * exp_decay(n, 0.12) * (t > 0.03)
save("land", softclip((thud + squeal) * 1.5), 0.9)

# Świst w powietrzu / przelot obok auta (dopplerowski)
n = int(RATE * 0.8)
t = np.arange(n) / RATE
e = np.exp(-((t - 0.32) / 0.13) ** 2)
x = bp(noise(n), 250, 2500) * e
tone = np.sin(2 * np.pi * np.cumsum(220 - 120 * np.tanh((t - 0.32) * 12)) / RATE) * e * 0.3
save("whoosh", x + tone, 0.8)

# Pisk opon (pętla do driftu)
n = int(RATE * 1.25)
t = np.arange(n) / RATE
f = 1900 + 160 * np.sin(2 * np.pi * 7 * t) + 60 * lp(noise(n), 30) * 20
x = np.sin(2 * np.pi * np.cumsum(f) / RATE) * 0.5 + 0.25 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / RATE)
x += 0.5 * bp(noise(n), 1500, 5000)
x *= 0.8 + 0.2 * np.sin(2 * np.pi * 11 * t)
save("screech", loop_crossfade(x, 0.25), 0.6)

# Wypadek: huk, metal, szkło
n = int(RATE * 1.6)
t = np.arange(n) / RATE
boom = lp(noise(n), 600) * exp_decay(n, 0.18) * 1.5 + np.sin(2 * np.pi * 50 * t) * exp_decay(n, 0.2)
metal = sum(np.sin(2 * np.pi * f * t + rng.random() * 6) * exp_decay(n, 0.25 + rng.random() * 0.3) for f in (231, 377, 612, 845, 1233, 1876)) * 0.35
glass = np.zeros(n)
for _ in range(40):
    i = int(rng.uniform(0.05, 0.9) * RATE)
    m = min(int(0.08 * RATE), n - i)
    glass[i:i + m] += np.sin(2 * np.pi * rng.uniform(3000, 8000) * np.arange(m) / RATE) * exp_decay(m, 0.01) * rng.uniform(0.1, 0.4)
save("crash", softclip((boom + metal + glass) * 1.4), 0.95)

# Dron: brzęczenie śmigieł (pętla)
n = int(RATE * 1.25)
t = np.arange(n) / RATE
x = sum(saw(t * f) * a for f, a in ((180, 0.5), (183.5, 0.5), (361, 0.25), (540, 0.1)))
x = lp(x, 2500) * (0.8 + 0.2 * np.sin(2 * np.pi * 9 * t))
save("drone", loop_crossfade(x, 0.25), 0.6)

# Ptak: dwa ćwierknięcia + trzepot
n = int(RATE * 0.7)
t = np.arange(n) / RATE
x = np.zeros(n)
for st in (0.0, 0.18):
    i = int(st * RATE)
    m = int(0.12 * RATE)
    tt = np.arange(m) / RATE
    f = 3200 + 1800 * np.sin(np.pi * tt / 0.12)
    x[i:i + m] += np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.sin(np.pi * tt / 0.12)
flap = lp(noise(n), 800) * (np.sin(2 * np.pi * 12 * t) > 0.6) * 0.3
save("bird", x + flap, 0.6)

# Tarcza / ochrona
n = int(RATE * 0.8)
t = np.arange(n) / RATE
x = np.sin(2 * np.pi * np.cumsum(300 + 900 * t) / RATE) * exp_decay(n, 0.3) + 0.3 * np.sin(2 * np.pi * 1200 * t) * exp_decay(n, 0.2)
save("shield", x, 0.7)

# Nitro / dopalacz
n = int(RATE * 1.2)
t = np.arange(n) / RATE
x = bp(noise(n), 200, 3500) * env_ar(n, 0.05, 0.6) + 0.4 * np.sin(2 * np.pi * np.cumsum(120 + 200 * t) / RATE) * env_ar(n, 0.05, 0.6)
save("nitro", softclip(x * 1.5), 0.85)

# Gaz w garażu: obroty w górę i w dół (na bazie silnika sport) + strzał na końcu
def rev(name, fire_hz, bright, rough):
    n = int(RATE * 1.8)
    t = np.arange(n) / RATE
    rpm = 1 + 1.6 * np.clip(np.sin(np.pi * np.clip(t / 1.2, 0, 1)), 0, 1) ** 0.7
    ph = np.cumsum(fire_hz * rpm) / RATE
    x = np.sin(2 * np.pi * ph) + 0.6 * np.sin(2 * np.pi * 2 * ph) + 0.35 * np.sin(2 * np.pi * 3 * ph)
    x += 0.6 * lp(saw(ph) ** 3, bright)
    x *= 1 + 0.3 * rough * np.sin(np.pi * ph)
    x += lp(noise(n), 200) * 0.4 * rough
    x = softclip(x * 1.8)
    x *= env_ar(n, 0.02, 0.4)
    save(name, x, 0.85)


rev("rev_stock", 90, 900, 0.3)
rev("rev_sport", 105, 1500, 0.5)
rev("rev_race", 125, 2300, 0.8)
rev("rev_v12", 140, 3200, 0.2)


# ---------------- Muzyka ----------------
def note_hz(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def music(name, bpm, bars, prog, energy):
    beat = 60.0 / bpm
    n = int(RATE * beat * 4 * bars)
    t = np.arange(n) / RATE
    L = np.zeros(n)
    R = np.zeros(n)
    step = beat / 4  # szesnastki

    def place(buf, sig, at):
        i = int(at * RATE)
        if i >= n:
            return
        m = min(len(sig), n - i)
        buf[i:i + m] += sig[:m]

    kick_n = int(RATE * 0.35)
    kt = np.arange(kick_n) / RATE
    kick = np.sin(2 * np.pi * np.cumsum(45 + 110 * np.exp(-kt * 30)) / RATE) * exp_decay(kick_n, 0.12)
    kick += 0.3 * noise(kick_n) * exp_decay(kick_n, 0.002)
    sn_n = int(RATE * 0.25)
    snare = bp(noise(sn_n), 900, 7000) * exp_decay(sn_n, 0.06) + 0.4 * np.sin(2 * np.pi * 190 * np.arange(sn_n) / RATE) * exp_decay(sn_n, 0.04)
    hh_n = int(RATE * 0.06)
    hat = hp(noise(hh_n), 7000) * exp_decay(hh_n, 0.012)
    ohat = hp(noise(int(RATE * 0.2)), 6000) * exp_decay(int(RATE * 0.2), 0.05)

    sidechain = np.ones(n)
    for b in range(bars * 4):
        at = b * beat
        place(L, kick * 1.0, at)
        place(R, kick * 1.0, at)
        i = int(at * RATE)
        m = min(int(0.25 * RATE), n - i)
        sidechain[i:i + m] = np.minimum(sidechain[i:i + m], 0.35 + 0.65 * np.linspace(0, 1, m) ** 0.6)
        if b % 2 == 1:
            place(L, snare * 0.55, at)
            place(R, snare * 0.55, at)
        for s in range(4):
            if energy > 0.5 or s % 2 == 0:
                g = 0.12 if s % 2 else 0.18
                place(L, hat * g * (0.8 if s % 2 else 1.0), at + s * step)
                place(R, hat * g, at + s * step + 0.004)
        if b % 2 == 1 and energy > 0.5:
            place(L, ohat * 0.08, at + 2 * step)
            place(R, ohat * 0.1, at + 2 * step)

    bass = np.zeros(n)
    pad = np.zeros(n)
    arp_l = np.zeros(n)
    arp_r = np.zeros(n)
    for bar in range(bars):
        root, chord = prog[bar % len(prog)]
        bar_t = bar * 4 * beat
        # bas: ósemki z oktawą
        for k in range(8):
            f = note_hz(root - 24 + (12 if k % 4 == 3 else 0))
            m = int(RATE * beat / 2)
            tt = np.arange(m) / RATE
            ph = f * tt
            s = (saw(ph) + 0.5 * saw(ph * 1.005)) * exp_decay(m, 0.18)
            s = lp(s, 500 + 900 * energy)
            place(bass, s * 0.5, bar_t + k * beat / 2)
        # pad: akord z rozstrojonych pił
        m = int(RATE * 4 * beat)
        tt = np.arange(m) / RATE
        s = np.zeros(m)
        for iv in chord:
            f = note_hz(root + iv)
            for det in (-0.006, 0.0, 0.007):
                s += saw(f * (1 + det) * tt + rng.random())
        s = lp(s, 1400) * env_ar(m, 0.3, 0.6, 1.0) * 0.08
        place(pad, s, bar_t)
        # arpeggio szesnastkami
        notes = [root + iv + 12 for iv in chord] + [root + chord[1] + 24]
        for k in range(16):
            if energy < 0.5 and k % 2:
                continue
            f = note_hz(notes[k % len(notes)])
            m2 = int(RATE * step * 1.5)
            tt = np.arange(m2) / RATE
            s = (np.sign(np.sin(2 * np.pi * f * tt)) * 0.5 + saw(f * tt * 1.003) * 0.5) * exp_decay(m2, 0.07)
            s = lp(s, 2600)
            pan = 0.5 + 0.35 * np.sin(k * 0.8)
            place(arp_l, s * 0.11 * (1 - pan), bar_t + k * step)
            place(arp_r, s * 0.11 * pan, bar_t + k * step)
    bass *= sidechain
    pad *= sidechain ** 0.7
    L += bass + pad + arp_l
    R += bass + pad + arp_r
    # echo arpeggia (3/16)
    d = int(RATE * step * 3)
    L[d:] += 0.35 * arp_r[:-d]
    R[d:] += 0.35 * arp_l[:-d]
    L = reverb(L, 0.18)
    R = reverb(R, 0.18)
    save(name, softclip(L * 1.2), 0.85, softclip(R * 1.2))


# Am - F - C - G (synthwave), wolniej w menu
PROG = [(57, [0, 3, 7]), (53, [0, 4, 7]), (60, [0, 4, 7]), (55, [0, 4, 7])]
PROG2 = [(57, [0, 3, 7, 10]), (53, [0, 4, 7, 11]), (55, [0, 4, 7]), (52, [0, 3, 7])]
music("music_menu", 96, 8, PROG2, 0.3)
music("music_run", 124, 16, PROG, 0.9)
print("ok ->", OUT)
