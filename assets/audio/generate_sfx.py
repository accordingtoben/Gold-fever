"""Generates Gold Fever's placeholder sound effects as 16-bit mono WAV files.

Pure Python (standard library only), deterministic. Run from anywhere:

    python assets/audio/generate_sfx.py

Every file is written next to this script. Replace any .wav with a real
recording of the same name and the game will use it; no code changes needed.
"""

import math
import os
import random
import struct
import wave

RATE = 22050
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
rng = random.Random(1849)


# --- building blocks -------------------------------------------------------

def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tone(freq, seconds, shape="sine"):
    out = []
    for i in range(int(RATE * seconds)):
        phase = 2 * math.pi * freq * i / RATE
        if shape == "sine":
            out.append(math.sin(phase))
        elif shape == "triangle":
            out.append(2 / math.pi * math.asin(math.sin(phase)))
    return out


def noise(seconds):
    return [rng.uniform(-1, 1) for _ in range(int(RATE * seconds))]


def lowpass(samples, amount):
    """One-pole low-pass; amount 0..1, smaller = darker."""
    out, y = [], 0.0
    for s in samples:
        y += amount * (s - y)
        out.append(y)
    return out


def envelope(samples, attack, decay_power=2.0):
    """Quick attack, then a curved fade to silence."""
    n = len(samples)
    a = max(1, int(RATE * attack))
    out = []
    for i, s in enumerate(samples):
        if i < a:
            g = i / a
        else:
            g = (1 - (i - a) / max(1, n - a)) ** decay_power
        out.append(s * g)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def gain(samples, g):
    return [s * g for s in samples]


def concat(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def pitch_sweep(f0, f1, seconds):
    out, phase = [], 0.0
    n = int(RATE * seconds)
    for i in range(n):
        f = f0 + (f1 - f0) * i / n
        phase += 2 * math.pi * f / RATE
        out.append(math.sin(phase))
    return out


def chime(freq, seconds=0.35, level=0.5):
    """Bell-ish: fundamental plus a few inharmonic partials."""
    return gain(envelope(mix(
        tone(freq, seconds),
        gain(tone(freq * 2.76, seconds), 0.4),
        gain(tone(freq * 5.4, seconds), 0.15),
    ), 0.002, 2.5), level)


def write(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.9 / peak if peak > 0.9 else 1.0
    path = os.path.join(OUT_DIR, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767)) for s in samples
        ))
    print("wrote", name, f"{len(samples) / RATE:.2f}s")


# --- the sounds ------------------------------------------------------------

def dig():
    thud = envelope(pitch_sweep(140, 55, 0.22), 0.003, 3)
    grit = envelope(lowpass(noise(0.25), 0.35), 0.002, 2)
    return mix(gain(thud, 0.8), gain(grit, 0.5))


def fail():
    return gain(envelope(mix(tone(110, 0.18, "triangle"), gain(tone(104, 0.18, "triangle"), 0.6)), 0.003, 1.5), 0.6)


def sample():
    return gain(envelope(lowpass(noise(0.16), 0.6), 0.01, 1.5), 0.45)


def splash():
    body = envelope(lowpass(noise(0.6), 0.25), 0.02, 1.6)
    drops = mix(*[
        concat(silence(rng.uniform(0.05, 0.4)), envelope(pitch_sweep(rng.uniform(900, 1400), 500, 0.05), 0.002, 2))
        for _ in range(5)
    ])
    return mix(gain(body, 0.7), gain(drops, 0.25))


def gold():
    return mix(chime(1318.5), concat(silence(0.09), chime(1760.0)), concat(silence(0.18), chime(2637.0, 0.5, 0.4)))


def coins():
    clinks = [concat(silence(t), chime(rng.uniform(2400, 3600), 0.12, 0.45)) for t in (0.0, 0.05, 0.11, 0.14, 0.22, 0.3)]
    return mix(*clinks)


def bell():
    return mix(chime(987.8, 0.6, 0.6), concat(silence(0.16), chime(1318.5, 0.7, 0.5)))


def morning():
    notes = [523.3, 659.3, 784.0, 1046.5]
    return mix(*[concat(silence(0.14 * i), chime(f, 0.6, 0.45)) for i, f in enumerate(notes)])


def collapse():
    wobble = []
    n = int(RATE * 0.9)
    phase = 0.0
    for i in range(n):
        f = 420 - 300 * i / n + 12 * math.sin(2 * math.pi * 6 * i / RATE)
        phase += 2 * math.pi * f / RATE
        wobble.append(math.sin(phase))
    return gain(envelope(wobble, 0.01, 1.2), 0.6)


def bubble(freq, seconds):
    """One water droplet / bubble: a sine whose pitch rises as it fades."""
    out, phase = [], 0.0
    n = int(RATE * seconds)
    for i in range(n):
        t = i / n
        phase += 2 * math.pi * freq * (1 + 1.8 * t) / RATE
        out.append(math.sin(phase) * (1 - t) ** 2)
    return out


def swish():
    """Water sloshing in a metal pan, kept soft: a dark, quiet wash of water,
    a few gentle droplet plinks, and a faint ring from the pan itself."""
    seconds = 0.55
    n = int(RATE * seconds)

    # Watery hiss: band-passed noise (two low-passes subtracted), surging in
    # and draining away, with an uneven slosh on top.
    src = noise(seconds)
    bright = lowpass(lowpass(src, 0.14), 0.3)  # dark: no high hiss
    dull = lowpass(src, 0.02)
    hiss = []
    for i in range(n):
        t = i / n
        surge = min(1.0, t / 0.18) * (1 - t) ** 1.6
        slosh = 0.6 + 0.4 * math.sin(2 * math.pi * 5.5 * i / RATE + 1.3 * math.sin(2 * math.pi * 2 * i / RATE))
        hiss.append((bright[i] - dull[i]) * surge * slosh)

    # Droplets, bunched toward the start of the surge.
    drops = []
    for _ in range(7):
        at = rng.uniform(0.02, 0.45) ** 1.3
        drops.append(concat(silence(at), gain(bubble(rng.uniform(600, 1300), rng.uniform(0.025, 0.05)), rng.uniform(0.06, 0.16))))

    # The pan: a soft, short metallic ring under the water.
    ring = envelope(mix(tone(620, 0.5), gain(tone(620 * 2.92, 0.5), 0.5), gain(tone(620 * 4.6, 0.5), 0.25)), 0.004, 3.5)

    return gain(mix(gain(hiss, 1.6), mix(*drops), gain(ring, 0.04)), 0.6)


def rattle():
    """Gravel shaken through a screen into water: a few soft shakes of
    gritty clatter, settling into a wet slosh."""
    shakes = []
    for k in range(4):
        start = 0.16 * k
        grit = envelope(lowpass(noise(0.14), 0.45), 0.01, 2.2)
        clicks = mix(*[
            concat(silence(rng.uniform(0.0, 0.11)), envelope(tone(rng.uniform(1800, 3200), 0.012), 0.001, 2))
            for _ in range(6)
        ])
        shakes.append(concat(silence(start), gain(mix(gain(grit, 0.6), gain(clicks, 0.25)), 1.0 - 0.15 * k)))
    slosh = concat(silence(0.45), envelope(lowpass(lowpass(noise(0.4), 0.12), 0.3), 0.05, 1.8))
    return gain(mix(mix(*shakes), gain(slosh, 1.2)), 0.5)


def canvas():
    """Tent canvas being shaken out / folded: a couple of soft flaps."""
    flaps = []
    for k, (at, length) in enumerate(((0.0, 0.18), (0.2, 0.22), (0.45, 0.16))):
        body = lowpass(lowpass(noise(length), 0.35), 0.5)
        flutter = [s * (0.6 + 0.4 * math.sin(2 * math.pi * 28 * i / RATE)) for i, s in enumerate(body)]
        flaps.append(concat(silence(at), gain(envelope(flutter, 0.01, 1.8), 1.0 - 0.2 * k)))
    return gain(mix(*flaps), 0.8)


def talk():
    """One soft syllable of the store keeper's murmur: a low, round blip with
    a little wobble. Played with random pitch for a babbling voice."""
    n = int(RATE * 0.075)
    out = []
    phase = 0.0
    for i in range(n):
        f = 170 + 40 * math.sin(math.pi * i / n) + 6 * math.sin(2 * math.pi * 30 * i / RATE)
        phase += 2 * math.pi * f / RATE
        # Triangle plus a quieter second harmonic: a muffled, voice-ish tone.
        out.append(0.7 * (2 / math.pi) * math.asin(math.sin(phase)) + 0.25 * math.sin(2 * phase))
    return gain(envelope(lowpass(out, 0.35), 0.012, 1.5), 0.5)


def ambience_river(seconds=6.0):
    """Seamless loop: soft brown-ish noise, crossfaded end-to-start."""
    n = int(RATE * seconds)
    fade = int(RATE * 0.5)
    raw = lowpass(lowpass(noise(seconds + 0.5), 0.08), 0.3)
    body = raw[:n]
    tail = raw[n:n + fade]
    for i in range(fade):
        t = i / fade
        body[i] = body[i] * t + tail[i] * (1 - t)
    # gentle slow swell so it doesn't sound static
    return [s * (0.8 + 0.2 * math.sin(2 * math.pi * i / n)) for i, s in enumerate(body)]


if __name__ == "__main__":
    write("dig.wav", dig())
    write("fail.wav", fail())
    write("sample.wav", sample())
    write("splash.wav", splash())
    write("gold.wav", gold())
    write("coins.wav", coins())
    write("bell.wav", bell())
    write("morning.wav", morning())
    write("collapse.wav", collapse())
    write("ambience_river.wav", ambience_river())
    write("swish.wav", swish())
    write("rattle.wav", rattle())
    write("canvas.wav", canvas())  # new sounds go last so the others don't change
    write("talk.wav", talk())
