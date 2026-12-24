"""Synthesizes the jar's little sound effects, so they're data, not files
from elsewhere.

    python art/pipeline/build_sounds.py

Writes `assets/sounds/`:

- `mist_<n>.wav` (`MIST_VARIANTS` of them): a spray bottle's soft "psst":
  white noise shaped into a hiss (`band`: mostly 2.5 to 9 kHz, rolling off
  softly either side) under a quick swell and a long gentle tail, with a
  faint breathy puff at its start. Each from its own seed and a little
  longer or shorter, so a run of squeezes never sounds machine-made.
- `mist_drop_<n>.wav` (`DROP_NOTES`): a plant's mist zone filling, a
  watery plink: a sine chirping up an octave in a few milliseconds and
  ringing off quickly, with a soft overtone, each a step up the scale, so
  filling a plant's drops climbs.
- `mist_shimmer.wav`: a soft glassy sparkle as a plant is misted: three
  high bell notes (C, E, G, two octaves up) a moment apart, quickly fading.

- `bounce_boing.wav`: a bug landing on the trampoline's leaf, its beat: a
  soft springy "boing", a low note dipping as the leaf gives and springing
  up past where it started, wobbling as it settles.
- `bounce_hit_<n>.wav` (`HIT_NOTES`): a good press of one of its buttons,
  a bright little bell, each a step up a pentatonic scale over two and a
  bit octaves, one a press in a row, so a streak climbs all the way to
  its finale.
- `bounce_trick.wav`: a trick earned: the chord run up quickly to its
  octave and left ringing.
- `bounce_miss.wav`: a miss: a short dull "bonk" sliding down, soft so it
  never scolds.

- `cd_<id>.wav`, one a CD (`assets/content/cds/<id>.json`): its song,
  synthesized from its `song` (`style`, `bpm`, `beatsPerBar`, `loopBeats`)
  by the style's composer (`STYLES`: `shuffle`, `disco`, `waltz`, `funk`),
  a little chiptune band (`Band`: a square-wave lead, `pulse`; a soft
  triangle bass; sine bells; a warm detuned pad; a kick, a clap and hats
  from shaped noise), `loopBeats` long and seamless: whatever rings past
  its end is folded back onto its start, so it loops. At `SONG_RATE`, to
  keep them small.

- `bounce_song.wav`: the trampoline's song, played while a bug's on it: a
  springy two-step in C by the same band (`bounce`), at `BOUNCE_BPM`, two
  beats to a landing (`Bounce.beat` in `lib/world/bounce.dart` is a second:
  change them together), with its kick on every landing. `BOUNCE_BEATS`
  long and seamless.

Quiet on purpose (peaks well under full scale): the game plays them under
whatever else is going on. Mono, 16-bit, 44.1 kHz. Rerun after changing
one.
"""

from __future__ import annotations

import json
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/sounds"
RATE = 44100
MIST_VARIANTS = 4
SONG_RATE = 22050
CDS = ROOT / "assets/content/cds"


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


DROP_NOTES = (1318.5, 1568.0, 1760.0, 2093.0)  # E6, G6, A6, C7


def drop(freq: float) -> np.ndarray:
    n = int(RATE * 0.22)
    t = np.arange(n) / RATE
    glide = freq * (0.55 + 0.45 * np.clip(t / 0.012, 0, 1))
    phase = 2 * np.pi * np.cumsum(glide) / RATE
    ring = np.sin(phase) + 0.18 * np.sin(2 * phase)
    env = np.clip(t / 0.002, 0, 1) * np.exp(-t / 0.05)
    out = 0.09 * ring * env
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


def boing() -> np.ndarray:
    n = int(RATE * 0.26)
    t = np.arange(n) / RATE
    # Down as the leaf gives, then up past the start, the wobble dying away.
    dip = -0.35 * np.exp(-t / 0.018)
    rise = 0.9 * (1 - np.exp(-t / 0.07))
    wobble = 0.06 * np.sin(2 * np.pi * 24 * t) * np.exp(-t / 0.09)
    freq = 150.0 * (1 + dip + rise + wobble)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sin(phase) + 0.3 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase)
    env = np.clip(t / 0.004, 0, 1) * np.exp(-t / 0.075)
    out = 0.16 * tone * env
    out[-200:] *= np.linspace(1, 0, 200)
    return out


# C5 up the pentatonic scale (C D E G A) to D7: one a press in a row.
HIT_NOTES = tuple(440.0 * 2 ** ((m - 69) / 12) for m in (72, 74, 76, 79, 81, 84, 86, 88, 91, 93, 96, 98))


def bell(freq: float, seconds: float = 0.3, ring: float = 0.07) -> np.ndarray:
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    tone = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 2 * t) + 0.12 * np.sin(2 * np.pi * freq * 3.01 * t)
    out = tone * np.clip(t / 0.002, 0, 1) * np.exp(-t / ring)
    out[-200:] *= np.linspace(1, 0, 200)
    return out


def hit(freq: float) -> np.ndarray:
    return 0.085 * bell(freq)


def trick() -> np.ndarray:
    n = int(RATE * 0.75)
    out = np.zeros(n)
    notes = (1046.5, 1318.5, 1568.0, 2093.0)  # C6, E6, G6, C7
    for i, freq in enumerate(notes):
        last = i == len(notes) - 1
        note = bell(freq, 0.5 if last else 0.3, 0.16 if last else 0.06)
        at = int(RATE * 0.06 * i)
        out[at : at + len(note)] += note[: n - at]
    out *= 0.075
    out[-200:] *= np.linspace(1, 0, 200)
    return out


def miss() -> np.ndarray:
    n = int(RATE * 0.16)
    t = np.arange(n) / RATE
    freq = 230.0 - 90.0 * np.clip(t / 0.12, 0, 1)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    # A triangle-ish tone: dull, with no ring to it.
    tone = np.sin(phase) + 0.11 * np.sin(3 * phase)
    out = 0.1 * tone * np.clip(t / 0.003, 0, 1) * np.exp(-t / 0.045)
    out[-200:] *= np.linspace(1, 0, 200)
    return out


def write(name: str, samples: np.ndarray, rate: int = RATE) -> None:
    data = (np.clip(samples, -1, 1) * 32767).astype("<i2")
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())
    print(f"{name}: {len(samples) / rate:.2f}s, peak {np.abs(samples).max():.2f}")


def hz(midi: float) -> float:
    return 440.0 * 2 ** ((midi - 69) / 12)


# Chords as MIDI roots and their tones above the root.
MAJOR, MINOR, SEVENTH, MINOR7 = (0, 4, 7), (0, 3, 7), (0, 4, 7, 10), (0, 3, 7, 10)


class Band:
    """A little chiptune band writing into one loop of [beats] beats at
    [bpm]: each instrument adds a note at a beat for some beats. Whatever
    rings past the loop's end is folded back onto its start ([mix])."""

    def __init__(self, bpm: float, beats: int, seed: int) -> None:
        self.beat = 60.0 / bpm
        self.n = int(round(beats * self.beat * SONG_RATE))
        self.out = np.zeros(self.n + SONG_RATE * 3)
        self.rng = np.random.default_rng(seed)

    def _add(self, at: float, wave: np.ndarray) -> None:
        i = int(round(at * self.beat * SONG_RATE))
        self.out[i : i + len(wave)] += wave[: len(self.out) - i]

    def _t(self, seconds: float) -> np.ndarray:
        return np.arange(int(seconds * SONG_RATE)) / SONG_RATE

    def pulse(self, at: float, beats: float, midi: float, vol: float = 0.1, duty: float = 0.25, wah: bool = False) -> None:
        """A square-wave lead note, a soft attack and release, a touch of
        vibrato; with [wah] a sweeping filter over it."""
        length = beats * self.beat
        t = self._t(length + 0.08)
        f = hz(midi) * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.25, 0, 1))
        phase = np.cumsum(f) / SONG_RATE % 1
        w = np.where(phase < duty, 1.0, -1.0)
        # Soften the edges: a one-pole lowpass.
        cut = 0.25 if not wah else None
        out = np.empty_like(w)
        y = 0.0
        for k in range(len(w)):
            a = cut if cut is not None else 0.04 + 0.3 * (0.5 + 0.5 * np.sin(2 * np.pi * t[k] / max(length, 0.2)))
            y += a * (w[k] - y)
            out[k] = y
        env = np.clip(t / 0.01, 0, 1) * np.clip((length + 0.08 - t) / 0.08, 0, 1) * (0.8 + 0.2 * np.exp(-t / 0.15))
        self._add(at, vol * out * env)

    def bass(self, at: float, beats: float, midi: float, vol: float = 0.22, slap: bool = False) -> None:
        """A triangle bass, plucky: it decays as it rings; [slap] pops."""
        length = beats * self.beat
        t = self._t(length + 0.05)
        phase = hz(midi) * t % 1
        tri = 4 * np.abs(phase - 0.5) - 1
        env = np.clip(t / 0.005, 0, 1) * np.exp(-t / (0.12 if slap else 0.35)) * np.clip((length + 0.05 - t) / 0.05, 0, 1)
        w = tri
        if slap:
            w = tri + 0.5 * np.sign(np.sin(2 * np.pi * hz(midi + 12) * t)) * np.exp(-t / 0.02)
        self._add(at, vol * w * env)

    def bell(self, at: float, midi: float, vol: float = 0.08, ring: float = 0.6) -> None:
        t = self._t(ring * 3)
        f = hz(midi)
        w = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t / 0.1)
        self._add(at, vol * w * np.exp(-t / ring) * np.clip(t / 0.003, 0, 1))

    def pad(self, at: float, beats: float, chord: list[float], vol: float = 0.05) -> None:
        """A warm pad: two detuned saws a note, swelling in and out."""
        length = beats * self.beat
        t = self._t(length + 0.3)
        w = np.zeros_like(t)
        for m in chord:
            for d in (-0.08, 0.08):
                w += 2 * (hz(m + d) * t % 1) - 1
        spectrum = np.fft.rfft(w)
        f = np.fft.rfftfreq(len(w), 1 / SONG_RATE)
        w = np.fft.irfft(spectrum / (1 + (f / 900) ** 2), len(w))
        env = np.clip(t / 0.25, 0, 1) * np.clip((length + 0.3 - t) / 0.3, 0, 1)
        self._add(at, vol * w / max(1, len(chord)) * env)

    def kick(self, at: float, vol: float = 0.45) -> None:
        t = self._t(0.3)
        f = 50 + 110 * np.exp(-t / 0.03)
        w = np.sin(2 * np.pi * np.cumsum(f) / SONG_RATE)
        self._add(at, vol * w * np.exp(-t / 0.12))

    def _noise(self, seconds: float, low: float, high: float) -> np.ndarray:
        n = self.rng.standard_normal(int(seconds * SONG_RATE))
        spectrum = np.fft.rfft(n)
        f = np.fft.rfftfreq(len(n), 1 / SONG_RATE)
        n = np.fft.irfft(spectrum * ((f > low) & (f < high)), len(n))
        return n / (np.abs(n).max() + 1e-9)

    def clap(self, at: float, vol: float = 0.16) -> None:
        t = self._t(0.25)
        n = self._noise(0.25, 800, 5000)
        env = sum(np.exp(-np.clip(t - d, 0, None) / 0.008) * (t >= d) for d in (0, 0.01, 0.02)) / 3
        env = env + 0.5 * np.exp(-np.clip(t - 0.02, 0, None) / 0.07) * (t >= 0.02)
        self._add(at, vol * n * env)

    def hat(self, at: float, vol: float = 0.05, open_: bool = False) -> None:
        t = self._t(0.3 if open_ else 0.06)
        n = self._noise(len(t) / SONG_RATE, 6000, 10500)
        self._add(at, vol * n * np.exp(-t / (0.09 if open_ else 0.015)))

    def mix(self, peak: float = 0.42) -> np.ndarray:
        loop = self.out[: self.n].copy()
        tail = self.out[self.n :]
        loop[: len(tail)] += tail[: self.n]
        return loop * (peak / (np.abs(loop).max() + 1e-9))


def chord_tones(root: int, kind: tuple[int, ...]) -> list[int]:
    return [root + k for k in kind]


def shuffle(b: Band, bars: int) -> None:
    """Swing in C: a whistled tune over a plucky bass and brushed hats."""
    prog = [(48, MAJOR), (45, MINOR), (41, MAJOR), (43, MAJOR), (48, MAJOR), (45, MINOR), (38, MINOR), (43, SEVENTH)]
    swing = 2 / 3
    tune = [  # (beat in its bar, beats, note) for each bar, two bars a phrase
        [(0, 1, 72), (1, swing, 74), (1 + swing, 1 - swing, 76), (2, 1.5, 79), (3.5, 0.5, 76)],
        [(0, 1, 74), (1, 1, 72), (2, 2, 69)],
        [(0, 1, 69), (1, swing, 72), (1 + swing, 1 - swing, 74), (2, 1, 77), (3, 1, 76)],
        [(0, 1.5, 74), (1.5, 0.5, 71), (2, 2, 67)],
        [(0, 1, 72), (1, swing, 74), (1 + swing, 1 - swing, 76), (2, 1.5, 79), (3.5, 0.5, 81)],
        [(0, 1, 79), (1, 1, 76), (2, 2, 72)],
        [(0, 1, 74), (1, swing, 77), (1 + swing, 1 - swing, 76), (2, 1, 74), (3, 1, 71)],
        [(0, 3, 72)],
    ]
    for bar in range(bars):
        root, kind = prog[bar % len(prog)]
        at = bar * 4
        for k, note in enumerate((root, root + 7, root + 12, root + 7)):
            b.bass(at + k, 0.9, note - 12 if k % 2 == 0 else note - 12)
        for k in range(4):
            b.hat(at + k, 0.04)
            b.hat(at + k + swing, 0.025)
        b.pad(at, 4, chord_tones(root + 12, kind), 0.035)
        for beat, length, note in tune[bar % len(tune)]:
            b.pulse(at + beat, length * 0.92, note, 0.09, 0.25)


def disco(b: Band, bars: int) -> None:
    """Four on the floor in A minor: kick, clap, octave bass, a sparkly
    arpeggio and a hook."""
    prog = [(45, MINOR), (45, MINOR), (41, MAJOR), (41, MAJOR), (48, MAJOR), (48, MAJOR), (43, MAJOR), (43, MAJOR)]
    hook = [(0, 0.5, 76), (0.5, 0.5, 76), (1, 0.5, 79), (1.5, 1, 81), (3, 0.5, 79), (3.5, 0.5, 76)]
    for bar in range(bars):
        root, kind = prog[bar % len(prog)]
        at = bar * 4
        for k in range(4):
            b.kick(at + k)
            b.hat(at + k + 0.5, 0.05, open_=True)
            if k % 2 == 1:
                b.clap(at + k)
        for k in range(8):
            b.bass(at + k / 2, 0.45, root - 12 + (12 if k % 2 else 0), 0.2)
        tones = chord_tones(root + 24, kind)
        for k in range(16):
            b.bell(at + k / 4, tones[k % len(tones)] + (12 if k % 8 >= 4 else 0), 0.025, 0.12)
        if bar % 2 == 0:
            for beat, length, note in hook:
                b.pulse(at + beat, length * 0.85, note - (0 if bar % 4 == 0 else 2), 0.08, 0.5)


def waltz(b: Band, bars: int) -> None:
    """A gentle waltz in F: plucked bass on one, bell chords on two and
    three, a slow bell tune over a warm pad."""
    prog = [(41, MAJOR), (48, MAJOR), (38, MINOR), (46, MAJOR), (41, MAJOR), (48, MAJOR), (46, MAJOR), (41, MAJOR)]
    tune = [[(0, 72), (1, 77), (2, 76)], [(0, 74), (2, 72)], [(0, 69), (1, 72), (2, 74)], [(0, 77)],
            [(0, 81), (1, 79), (2, 77)], [(0, 76), (1, 74), (2, 72)], [(0, 74), (1, 77), (2, 79)], [(0, 77)]]
    for bar in range(bars):
        root, kind = prog[bar % len(prog)]
        at = bar * 3
        b.bass(at, 1.5, root - 12, 0.22)
        b.pad(at, 3, chord_tones(root + 12, kind), 0.05)
        for k in (1, 2):
            for m in chord_tones(root + 12, kind):
                b.bell(at + k, m, 0.018, 0.25)
        for beat, note in tune[bar % len(tune)]:
            b.bell(at + beat, note, 0.09, 0.9)
            b.bell(at + beat + 0.02, note + 12, 0.02, 0.4)


def funk(b: Band, bars: int) -> None:
    """A strutting groove in E: slap bass, sixteenth hats, a backbeat,
    stabs on the offbeat and a wah lead."""
    prog = [(40, MINOR7), (45, SEVENTH)]
    groove = [(0, 0), (0.75, 0), (1.5, 12), (2, 10), (2.5, 7), (3.25, 0), (3.75, 3)]
    lick = [[(0.5, 0.5, 71), (1, 0.5, 74), (1.5, 1, 76), (3, 0.5, 74), (3.5, 0.5, 71)],
            [(0, 1.5, 69), (2, 0.5, 67), (2.5, 1, 64)]]
    for bar in range(bars):
        root, kind = prog[bar % len(prog)]
        at = bar * 4
        b.kick(at, 0.42)
        b.kick(at + 2.5, 0.35)
        b.clap(at + 1, 0.15)
        b.clap(at + 3, 0.15)
        for k in range(16):
            b.hat(at + k / 4, 0.045 if k % 2 == 0 else 0.022)
        for beat, step in groove:
            b.bass(at + beat, 0.35, root - 12 + step, 0.22, slap=step == 12)
        for beat in (0.5, 1.75, 2.75):
            for m in chord_tones(root + 12, kind):
                b.pulse(at + beat, 0.18, m, 0.025, 0.5)
        if bar >= 2:
            for beat, length, note in lick[bar % 2]:
                b.pulse(at + beat, length * 0.9, note, 0.08, 0.35, wah=True)


# The trampoline's song: two beats to a landing (`Bounce.beat`, a second).
BOUNCE_BPM = 120
BOUNCE_BEATS = 32


def bounce(b: Band, bars: int) -> None:
    """A springy two-step in C: a kick on every landing (beats one and
    three), a bass that jumps its octave like a bounce, offbeat hats, a
    soft clap between, a bell arpeggio and a hopping staccato tune."""
    prog = [(48, MAJOR), (41, MAJOR), (43, MAJOR), (48, MAJOR), (45, MINOR), (41, MAJOR), (43, SEVENTH), (48, MAJOR)]
    tune = [
        [(0, 0.5, 76), (0.5, 0.5, 79), (1, 0.5, 84), (2, 0.5, 79), (3, 0.5, 76)],
        [(0, 0.5, 77), (0.5, 0.5, 81), (1, 1, 84), (2.5, 0.5, 81), (3, 0.5, 77)],
        [(0, 0.5, 74), (0.5, 0.5, 79), (1, 0.5, 83), (2, 0.5, 79), (3, 0.5, 74)],
        [(0, 1, 76), (1, 0.5, 72), (2, 1.5, 79)],
        [(0, 0.5, 76), (0.5, 0.5, 81), (1, 0.5, 84), (2, 0.5, 81), (3, 0.5, 76)],
        [(0, 0.5, 77), (0.5, 0.5, 81), (1, 1, 84), (2.5, 0.5, 81), (3, 0.5, 77)],
        [(0, 0.5, 74), (0.5, 0.5, 77), (1, 0.5, 79), (1.5, 0.5, 83), (2, 0.5, 86), (3, 0.5, 83)],
        [(0, 2, 84)],
    ]
    for bar in range(bars):
        root, kind = prog[bar % len(prog)]
        at = bar * 4
        for k in (0, 2):
            b.kick(at + k, 0.4)
            b.bass(at + k, 0.45, root - 12, 0.22)
            b.bass(at + k + 0.5, 0.4, root, 0.18)
            b.bass(at + k + 1, 0.45, root - 5, 0.2)
            b.bass(at + k + 1.5, 0.4, root, 0.16)
            b.clap(at + k + 1, 0.07)
        for k in range(4):
            b.hat(at + k + 0.5, 0.04)
        tones = chord_tones(root + 24, kind)
        for k in range(8):
            b.bell(at + k / 2, tones[k % len(tones)], 0.018, 0.14)
        for beat, length, note in tune[bar % len(tune)]:
            b.pulse(at + beat, length * 0.6, note, 0.075, 0.25)


def bounce_song() -> np.ndarray:
    band = Band(BOUNCE_BPM, BOUNCE_BEATS, seed=7)
    bounce(band, BOUNCE_BEATS // 4)
    return band.mix(0.36)


STYLES = {"shuffle": shuffle, "disco": disco, "waltz": waltz, "funk": funk}


def song(cd: dict) -> np.ndarray:
    s = cd["song"]
    band = Band(s["bpm"], s["loopBeats"], seed=sum(map(ord, cd["id"])))
    STYLES[s["style"]](band, s["loopBeats"] // s["beatsPerBar"])
    return band.mix()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for i in range(MIST_VARIANTS):
        write(f"mist_{i}.wav", mist(100 + i))
    write("mist_shimmer.wav", shimmer())
    for i, freq in enumerate(DROP_NOTES):
        write(f"mist_drop_{i}.wav", drop(freq))
    write("bounce_boing.wav", boing())
    for i, freq in enumerate(HIT_NOTES):
        write(f"bounce_hit_{i}.wav", hit(freq))
    write("bounce_trick.wav", trick())
    write("bounce_miss.wav", miss())
    write("bounce_song.wav", bounce_song(), SONG_RATE)
    for path in sorted(CDS.glob("*.json")):
        cd = json.loads(path.read_text())
        write(f"cd_{cd['id']}.wav", song(cd), SONG_RATE)


if __name__ == "__main__":
    main()
