#!/usr/bin/env python3
"""Génère l'ambiance sonore d'Altitude (res://audio/*.ogg) : synthèse pure numpy, aucun échantillon externe.

Usage : python3 tools/gen_audio.py audio
Les boucles (vent, foule, remontée, musique) sont rendues « circulaires » : la traîne de fin est
repliée sur le début, la boucle ne claque pas. Mono, 22 050 Hz (32 000 pour la musique), Vorbis.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 22050
RNG = np.random.default_rng(1450)


def lowpass(x, cutoff, sr=SR):
    """Passe-bas doux par FFT (fenêtre en cosinus au-delà de la coupure) ; circulaire."""
    n = len(x)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    X = np.fft.rfft(x)
    g = np.clip(1.0 - (f - cutoff) / (cutoff * 0.6), 0.0, 1.0)
    return np.fft.irfft(X * g, n)


def bandpass(x, lo, hi, sr=SR):
    n = len(x)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    X = np.fft.rfft(x)
    g = np.exp(-0.5 * ((np.log(np.maximum(f, 1.0)) - np.log(np.sqrt(lo * hi))) / (np.log(hi / lo) * 0.5)) ** 2)
    return np.fft.irfft(X * g, n)


def smooth_noise(n, rate, sr=SR):
    """Bruit lent (modulation) circulaire : rate en Hz."""
    k = max(2, int(n / sr * rate))
    pts = RNG.standard_normal(k)
    t = np.arange(n) / n * k
    i = np.floor(t).astype(int)
    fr = t - i
    a = pts[i % k]
    b = pts[(i + 1) % k]
    s = fr * fr * (3 - 2 * fr)
    return a + (b - a) * s


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def fade(x, a=0.004, r=0.02, sr=SR):
    na, nr = int(a * sr), int(r * sr)
    x = x.copy()
    if na:
        x[:na] *= np.linspace(0, 1, na)
    if nr:
        x[-nr:] *= np.linspace(1, 0, nr)
    return x


def reverb(x, secs=1.6, mix=0.25, sr=SR, circular=False, damp=3500.0):
    n = int(secs * sr)
    ir = RNG.standard_normal(n) * np.exp(-np.arange(n) / sr * (6.9 / secs))
    ir = lowpass(ir, damp, sr)
    ir[0] = 0
    ir /= np.sqrt(np.sum(ir ** 2))
    if circular:
        L = len(x)
        wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, L), L)
    else:
        L = len(x) + n
        wet = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)
        x = np.concatenate([x, np.zeros(n)])
    return x * (1 - mix) + wet * mix


def write_ogg(path, x, sr=SR, q=2):
    x = np.clip(x, -1, 1)
    pcm = (x * 32000).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        tmp = tf.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.unlink(tmp)
    print(f"{path}: {os.path.getsize(path) // 1024} Ko, {len(x) / sr:.1f} s")


# --- Boucles d'ambiance -------------------------------------------------------------------------

def wind(secs=24.0):
    n = int(secs * SR)
    w = RNG.standard_normal(n)
    body = lowpass(w, 500.0)
    # Sifflement : bande étroite dont la hauteur glisse lentement.
    whistle = bandpass(RNG.standard_normal(n), 700, 1100)
    gust = 0.55 + 0.45 * np.tanh(smooth_noise(n, 0.18) * 1.2)
    swirl = 0.5 + 0.5 * np.tanh(smooth_noise(n, 0.5))
    x = body * gust + whistle * 0.25 * gust * swirl
    return norm(x, 0.7)


def crowd(secs=20.0):
    """Rumeur de station : brouhaha de voix (formants bruités), crissements de skis, rires lointains."""
    n = int(secs * SR)
    x = np.zeros(n)
    t = np.arange(n) / SR
    for _ in range(26):
        f0 = RNG.uniform(110, 260)
        ph = RNG.uniform(0, 1)
        syl = 0.5 + 0.5 * np.sin(2 * np.pi * (RNG.uniform(2.5, 5.0) * t + ph))
        on = np.clip(smooth_noise(n, 0.35) + 0.2, 0, 1)
        v = bandpass(RNG.standard_normal(n), f0 * 2.2, f0 * 7)
        x += v * syl ** 2 * on
    x = lowpass(x, 2200.0)
    # Crissements de skis (« chhh » courts) répartis.
    for _ in range(int(secs * 1.2)):
        s = int(RNG.uniform(0, secs) * SR)
        ln = int(RNG.uniform(0.25, 0.6) * SR)
        env = np.sin(np.linspace(0, np.pi, ln)) ** 2
        g = bandpass(RNG.standard_normal(ln), 2500, 7000) * env * RNG.uniform(0.3, 0.7)
        idx = (np.arange(ln) + s) % n
        x[idx] += g
    x = reverb(x, 1.2, 0.35, circular=True)
    return norm(x, 0.6)


def lift_clack(secs=8.0):
    """Remontée : ronronnement de câble + « clac-clac » régulier des pinces sur les poulies."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    hum = lowpass(RNG.standard_normal(n), 160.0) * 0.6 + 0.15 * np.sin(2 * np.pi * 62 * t)
    x = hum.copy()
    period = secs / 6.0   # 6 sièges par boucle : tombe juste
    for k in range(6):
        for j, (dt, amp) in enumerate([(0.0, 1.0), (0.16, 0.7)]):
            s = int((k * period + dt + 0.3) * SR) % n
            ln = int(0.09 * SR)
            tt = np.arange(ln) / SR
            click = (np.sin(2 * np.pi * 1450 * tt) * 0.4 + np.sin(2 * np.pi * 820 * tt) * 0.6
                     + RNG.standard_normal(ln) * 0.3) * np.exp(-tt * 70) * amp
            idx = (np.arange(ln) + s) % n
            x[idx] += click
    x = reverb(x, 0.5, 0.2, circular=True)
    return norm(x, 0.6)


# --- Effets d'interface -------------------------------------------------------------------------

def tone(freq, secs, decay, harm=((1, 1.0),), sr=SR):
    t = np.arange(int(secs * sr)) / sr
    x = sum(a * np.sin(2 * np.pi * freq * h * t) for h, a in harm)
    return x * np.exp(-t * decay)


def bell(freq, secs=1.4, sr=SR):
    """Cloche FM douce."""
    t = np.arange(int(secs * sr)) / sr
    mod = 1.4 * np.exp(-t * 4) * np.sin(2 * np.pi * freq * 3.5 * t)
    return np.sin(2 * np.pi * freq * t + mod) * np.exp(-t * 3.2)


def ui_tap():
    x = tone(1320, 0.07, 60, ((1, 1.0), (2.0, 0.2))) + tone(660, 0.07, 80) * 0.4
    return fade(norm(x, 0.5), 0.001, 0.01)


def ui_build():
    """Pose : choc de bois sourd + petit carillon montant."""
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    thud = (np.sin(2 * np.pi * 120 * t) + lowpass(RNG.standard_normal(n), 900) * 0.6) * np.exp(-t * 45)
    x = np.zeros(int(0.7 * SR))
    x[:n] += thud
    for i, f in enumerate([784.0, 1175.0]):
        b = bell(f, 0.55) * 0.35
        s = int((0.06 + i * 0.07) * SR)
        x[s:s + len(b)] += b[: len(x) - s]
    return fade(norm(reverb(x, 0.6, 0.2), 0.75))


def ui_coins():
    x = np.zeros(int(0.6 * SR))
    for i, f in enumerate([2093.0, 2637.0, 3136.0]):
        b = tone(f, 0.35, 14, ((1, 1.0), (2.76, 0.3), (5.4, 0.12)))
        s = int(i * 0.055 * SR)
        x[s:s + len(b)] += b[: len(x) - s] * (0.8 - i * 0.15)
    return fade(norm(reverb(x, 0.5, 0.15), 0.6))


def ui_objective():
    """Objectif atteint : arpège de cloches majeur (do-mi-sol-do)."""
    x = np.zeros(int(2.0 * SR))
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        b = bell(f, 1.3) * (0.6 if i < 3 else 0.8)
        s = int(i * 0.11 * SR)
        x[s:s + len(b)] += b[: len(x) - s]
    return fade(norm(reverb(x, 1.4, 0.3), 0.8), 0.002, 0.2)


def ui_purchase():
    """Achat de secteur : accord ample (cloches + pad) qui s'ouvre."""
    secs = 2.6
    x = np.zeros(int(secs * SR))
    t = np.arange(len(x)) / SR
    for f in [261.63, 392.0, 523.25, 659.25]:
        x += np.sin(2 * np.pi * f * t) * np.minimum(t / 0.4, 1) * np.exp(-t * 1.3) * 0.25
    for i, f in enumerate([783.99, 1046.5, 1318.5, 1568.0]):
        b = bell(f, 1.6) * 0.45
        s = int((0.15 + i * 0.09) * SR)
        x[s:s + len(b)] += b[: len(x) - s]
    return fade(norm(reverb(x, 1.8, 0.3), 0.8), 0.002, 0.3)


# --- Musique ------------------------------------------------------------------------------------

MSR = 32000


def piano(freq, secs, vel=0.6, sr=MSR):
    t = np.arange(int(secs * sr)) / sr
    x = np.zeros_like(t)
    for h in range(1, 7):
        fh = freq * h * (1 + 0.0004 * h * h)   # légère inharmonicité
        x += np.sin(2 * np.pi * fh * t) * (0.9 ** h) / h * np.exp(-t * (1.1 + 0.9 * h))
    hammer = np.exp(-t * 300) * RNG.standard_normal(len(t)) * 0.02
    return (x + hammer) * vel * np.minimum(t / 0.004, 1)


def mbell(freq, secs, vel=0.3, sr=MSR):
    t = np.arange(int(secs * sr)) / sr
    mod = 1.1 * np.exp(-t * 2.5) * np.sin(2 * np.pi * freq * 3.5 * t)
    return np.sin(2 * np.pi * freq * t + mod) * np.exp(-t * 1.6) * vel * np.minimum(t / 0.003, 1)


def note(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def music():
    """Boucle de 40 s (12 mesures à 72 bpm), ré majeur : piano feutré, basses, cloches éparses."""
    bpm = 72.0
    beat = 60.0 / bpm
    bars = 12
    L = int(bars * 4 * beat * MSR)
    out = np.zeros(L + 6 * MSR)

    def add(sig, at):
        s = int(at * MSR)
        out[s:s + len(sig)] += sig

    # Accords (MIDI) : D maj9, Bm7, Gmaj7, A sus, ... sur 12 mesures.
    prog = [
        (50, [62, 66, 69, 73]), (47, [62, 66, 69, 71]), (43, [62, 66, 67, 71]), (45, [62, 64, 69, 71]),
        (50, [62, 66, 69, 73]), (42, [61, 66, 69, 73]), (43, [59, 62, 67, 71]), (45, [61, 64, 69, 71]),
        (47, [62, 66, 69, 74]), (43, [62, 67, 71, 74]), (40, [59, 64, 67, 71]), (45, [61, 64, 67, 69]),
    ]
    melody = [  # (mesure, temps, note, durée en temps)
        (0, 0, 78, 2), (0, 2.5, 76, 1.5), (1, 0, 74, 3), (2, 0, 74, 1), (2, 1, 76, 1), (2, 2, 78, 2),
        (3, 0, 76, 4), (4, 0, 81, 2), (4, 2.5, 78, 1.5), (5, 0, 78, 1.5), (5, 1.5, 76, 2.5),
        (6, 0, 74, 2), (6, 2, 71, 2), (7, 0, 73, 4), (8, 0, 74, 1.5), (8, 1.5, 76, 1), (8, 2.5, 78, 1.5),
        (9, 0, 79, 3), (10, 0, 76, 2), (10, 2, 74, 2), (11, 0, 73, 2), (11, 2, 76, 2),
    ]
    for b, (bass, chord) in enumerate(prog):
        t0 = b * 4 * beat
        add(piano(note(bass), 4.5, 0.45), t0)
        add(piano(note(bass + 12), 3.0, 0.18), t0 + 2 * beat)
        # Arpège doux en croches irrégulières.
        pat = [0, 1, 2, 3, 2, 1, 2, 3]
        for i, k in enumerate(pat):
            v = 0.17 if i % 2 == 0 else 0.12
            add(piano(note(chord[k]), 2.2, v), t0 + i * beat * 0.5 + RNG.uniform(0, 0.012))
    for (b, bt, m, d) in melody:
        add(piano(note(m), d * beat + 1.5, 0.32), (b * 4 + bt) * beat)
    for (b, bt, m) in [(1, 2, 86), (3, 2, 85), (5, 2, 90), (7, 1, 88), (9, 2, 91), (11, 2, 88)]:
        add(mbell(note(m), 3.0, 0.08), (b * 4 + bt) * beat)
    # Repli circulaire de la traîne sur le début : boucle sans couture.
    loop = out[:L].copy()
    tail = out[L:]
    loop[: len(tail)] += tail
    loop = lowpass(loop, 6000.0, MSR)
    loop = reverb(loop, 2.4, 0.28, sr=MSR, circular=True, damp=4000.0)
    return norm(loop, 0.7)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "audio"
    os.makedirs(out, exist_ok=True)
    write_ogg(f"{out}/wind_loop.ogg", wind(), q=0)
    write_ogg(f"{out}/crowd_loop.ogg", crowd(), q=0)
    write_ogg(f"{out}/lift_loop.ogg", lift_clack(), q=1)
    write_ogg(f"{out}/ui_tap.ogg", ui_tap(), q=3)
    write_ogg(f"{out}/ui_build.ogg", ui_build(), q=3)
    write_ogg(f"{out}/ui_coins.ogg", ui_coins(), q=3)
    write_ogg(f"{out}/ui_objective.ogg", ui_objective(), q=3)
    write_ogg(f"{out}/ui_purchase.ogg", ui_purchase(), q=3)
    write_ogg(f"{out}/music_loop.ogg", music(), sr=MSR, q=2)


if __name__ == "__main__":
    main()
