"""Synthesizes the jar's little sound effects, so they're data, not files
from elsewhere.

    python art/pipeline/build_sounds.py

Writes `assets/sounds/`:

- `mist_<n>.wav` (`MIST_VARIANTS` of them): a spray bottle's soft "psst":
  white noise shaped into a hiss (`band`: mostly 2.5 to 9 kHz, rolling off
  softly either side) under a quick swell and a long gentle tail, with a
  faint breathy puff at its start. Each from its own seed and a little
  longer or shorter, so a run of squeezes never sounds machine-made.
- `mist_shimmer.wav`: a soft glassy sparkle as a plant is misted: three
  high bell notes (C, E, G, two octaves up) a moment apart, quickly fading.

Quiet on purpose (peaks well under full scale): the game plays them under
whatever else is going on. Mono, 16-bit, 44.1 kHz. Rerun after changing
one.
"""

from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/sounds"
RATE = 44100
MIST_VARIANTS = 4


def band(noise: np.ndarray, low: float, high: float, soft: float) -> np.ndarray:
    """[noise] kept between [low] and [high] Hz, rolling off over [soft] Hz."""
    spectrum = np.fft.rfft(noise)
    f = np.fft.rfftfreq(len(noise), 1 / RATE)
    gain = np.clip((f - (low - soft)) / soft, 0, 1) * np.clip(((high + soft) - f) / soft, 0, 1)
    return np.fft.irfft(spectrum * gain, len(noise))


def mist(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    length = 0.30 + 0.06 * rng.random()
    n = int(RATE * length)
    t = np.arange(n) / RATE
    hiss = band(rng.standard_normal(n), 2500, 9000, 2000)
    hiss /= np.abs(hiss).max()
    puff = band(rng.standard_normal(n), 300, 1400, 400)
    puff /= np.abs(puff).max()
    attack = 0.012 + 0.006 * rng.random()
    swell = np.clip(t / attack, 0, 1) ** 1.5
    tail = np.exp(-np.clip(t - attack, 0, None) / (0.07 + 0.02 * rng.random()))
    env = swell * (0.55 * tail + 0.45 * np.exp(-np.clip(t - attack, 0, None) / 0.025))
    out = 0.22 * hiss * env + 0.06 * puff * swell * np.exp(-t / 0.03)
    # A tiny fade at the very end, so it never clicks.
    out[-200:] *= np.linspace(1, 0, 200)
    return out


def shimmer() -> np.ndarray:
    n = int(RATE * 0.7)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    for i, freq in enumerate((2093.0, 2637.0, 3136.0)):
        start = 0.045 * i
        k = np.clip(t - start, 0, None)
        on = t >= start
        ring = np.sin(2 * np.pi * freq * k) + 0.25 * np.sin(2 * np.pi * freq * 2.01 * k)
        out += on * ring * np.exp(-k / 0.16) * np.clip(k / 0.004, 0, 1)
    out *= 0.05
    out[-200:] *= np.linspace(1, 0, 200)
    return out


def write(name: str, samples: np.ndarray) -> None:
    data = (np.clip(samples, -1, 1) * 32767).astype("<i2")
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())
    print(f"{name}: {len(samples) / RATE:.2f}s, peak {np.abs(samples).max():.2f}")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for i in range(MIST_VARIANTS):
        write(f"mist_{i}.wav", mist(100 + i))
    write("mist_shimmer.wav", shimmer())


if __name__ == "__main__":
    main()
