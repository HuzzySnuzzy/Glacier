"""tools/make_card_sounds.py: the two sounds of a card (docs/CARDS.md), made
from nothing but noise: card_pull (a card drawn off a deck and turned over)
and card_burn (it catches, and is gone). Writes assets/sounds/*.ogg; upload
them and put the ids in SoundKeys' card_pull and card_burn.

    python3 tools/make_card_sounds.py          (needs numpy and ffmpeg)
"""
import os, subprocess, sys
import numpy as np

RATE = 44100
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = np.random.default_rng(7)


def noise(n, lo, hi, tilt=0.0):
    """Noise between two pitches (Hz), `tilt` dB an octave."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    mag = 1 / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6)
    mag *= (np.maximum(f, 20) / 1000.0) ** (tilt / 6.02)
    out = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * mag, n)
    return out / np.abs(out).max()


def env(n, points):
    t = np.arange(n) / RATE
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def at(out, start, sound, gain=1.0):
    i = int(start * RATE)
    j = min(i + len(sound), len(out))
    out[i:j] += sound[: j - i] * gain


def pull():
    out = np.zeros(int(0.55 * RATE))
    # The slide off the deck: a rising hiss of card on card.
    n = int(0.16 * RATE)
    slide = noise(n, 1800, 9000, -2) * env(n, [(0, 0), (0.05, 0.5), (0.13, 1), (0.16, 0)])
    at(out, 0.0, slide, 0.45)
    # The snap as it comes away, and again as it turns over.
    for start, gain, low in ((0.15, 1.0, 900), (0.31, 0.6, 1300)):
        n = int(0.05 * RATE)
        snap = noise(n, low, 7000, -3) * np.exp(-np.arange(n) / RATE * 95)
        at(out, start, snap, gain)
        thump = np.sin(2 * np.pi * 170 * np.arange(n) / RATE) * np.exp(-np.arange(n) / RATE * 80)
        at(out, start, thump, 0.35 * gain)
    # The air it moves.
    n = int(0.2 * RATE)
    at(out, 0.2, noise(n, 300, 1600, -4) * env(n, [(0, 0), (0.08, 1), (0.2, 0)]), 0.25)
    return out


def burn():
    n = int(1.5 * RATE)
    out = np.zeros(n)
    # It catches: a soft whoomp, low, with air over it.
    m = int(0.35 * RATE)
    t = np.arange(m) / RATE
    at(out, 0, np.sin(2 * np.pi * (70 * t + 60 * t ** 2)) * env(m, [(0, 0), (0.03, 1), (0.35, 0)]), 0.5)
    at(out, 0, noise(m, 200, 2600, -5) * env(m, [(0, 0), (0.04, 1), (0.35, 0.1)]), 0.6)
    # The fire: breathy, wavering, dying away.
    waver = 0.7 + 0.3 * np.interp(np.arange(n) / RATE, np.linspace(0, 1.5, 28), rng.random(28))
    out += noise(n, 350, 4200, -4) * waver * env(n, [(0, 0), (0.12, 0.6), (0.8, 0.45), (1.3, 0.08), (1.5, 0)]) * 0.5
    # Paper crackling in it.
    for _ in range(46):
        start = 0.05 + rng.random() ** 1.3 * 1.15
        k = int((0.004 + 0.012 * rng.random()) * RATE)
        tick = noise(max(k, 64), 1500, 11000, -1) * np.exp(-np.arange(max(k, 64)) / RATE * 420)
        at(out, start, tick, (0.12 + 0.5 * rng.random() ** 2) * (1 - start / 1.6))
    return out


def save(name, sound):
    sound = sound / np.abs(sound).max() * 0.85
    fade = min(200, len(sound))
    sound[-fade:] *= np.linspace(1, 0, fade)
    path = os.path.join(HERE, "assets", "sounds", name + ".ogg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (sound * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-q:a", "5", path], input=data, check=True)
    print(path, "%.2f s" % (len(sound) / RATE), os.path.getsize(path), "bytes")


if __name__ == "__main__":
    save("card_pull", pull())
    save("card_burn", burn())
    sys.exit(0)
