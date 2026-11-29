#!/usr/bin/env python3
"""Synthesize the original IRON FRONT cue pack and encode it as Ogg Vorbis."""

import argparse
from array import array
from dataclasses import dataclass
from io import BytesIO
from math import exp, log10, pi, sin, tau
from pathlib import Path
from random import Random
import subprocess
import sys
import wave


RATE = 32_000
REPO_ROOT = Path(__file__).resolve().parents[2]


@dataclass(frozen=True)
class Partial:
    frequency: float
    gain: float
    falloff: float
    end_frequency: float | None = None


@dataclass(frozen=True)
class Note:
    start: float
    duration: float
    partials: tuple[Partial, ...]
    attack: float = 0.008
    release: float = 0.035


def smooth_ramp(progress):
    return sin(pi * min(1.0, progress) / 2) ** 2


def add_note(samples, note):
    first = round(note.start * RATE)
    for frame in range(round(note.duration * RATE)):
        t = frame / RATE
        envelope = smooth_ramp(t / note.attack)
        envelope *= smooth_ramp((note.duration - t) / note.release)
        value = 0.0
        for partial in note.partials:
            end = partial.frequency if partial.end_frequency is None else partial.end_frequency
            sweep = (end - partial.frequency) / (2 * note.duration)
            phase = tau * (partial.frequency * t + sweep * t * t)
            value += partial.gain * sin(phase) * exp(-partial.falloff * t)
        samples[first + frame] += value * envelope


def add_texture(samples, seed, start, duration, gain, color, falloff):
    noise = Random(seed)
    low = 0.0
    first = round(start * RATE)
    for frame in range(round(duration * RATE)):
        t = frame / RATE
        white = noise.uniform(-1, 1)
        low += color * (white - low)
        attack = smooth_ramp(t / 0.003)
        release = smooth_ramp((duration - t) / 0.045)
        samples[first + frame] += gain * low * exp(-falloff * t) * attack * release


def bell(start, duration, frequency, gain=1.0):
    return Note(start, duration, (
        Partial(frequency, gain, 7.5),
        Partial(frequency * 2.0, gain * 0.26, 18.0),
        Partial(frequency * 2.97, gain * 0.12, 27.0),
    ))


def one_shot(duration, notes, texture=None):
    samples = [0.0] * round(duration * RATE)
    for note in notes:
        add_note(samples, note)
    if texture is not None:
        add_texture(samples, *texture)
    return [samples]


def periodic_noise(frames, seed, cutoff):
    random = Random(seed)
    raw = [random.uniform(-1.0, 1.0) for _ in range(frames)]
    decay = exp(-tau * cutoff / RATE)
    level = 0.0
    for value in raw:
        level = decay * level + (1 - decay) * value

    # Seed the second pass with the filter's exact periodic state.
    level /= 1 - decay ** frames
    for index, value in enumerate(raw):
        level = decay * level + (1 - decay) * value
        raw[index] = level
    return raw


def ambience(duration, seed, frequencies, air_cutoff, sway_cycles):
    frames = round(duration * RATE)
    air = periodic_noise(frames, seed, air_cutoff)
    channels = []
    for side in (-1, 1):
        wind = periodic_noise(frames, seed + side, air_cutoff / 3)
        samples = []
        for frame in range(frames):
            position = frame / frames
            sway = 0.75 + 0.25 * sin(tau * (sway_cycles * position + 0.13 * side))
            voltage = 0.0
            for i, frequency in enumerate(frequencies):
                angle = tau * (round(frequency * duration) * position + side * (0.03 + 0.01 * i))
                modulation = 0.7 + 0.3 * sin(tau * ((i + 1) * position + 0.16 * i))
                voltage += (0.024 / (1 + i)) * sin(angle) * modulation
            samples.append(sway * (0.72 * air[frame] + 0.48 * wind[frame]) + voltage)
        channels.append(samples)
    return channels


def cue_pack():
    yield "ui_confirm", -11.0, one_shot(0.20, [
        bell(0.0, 0.13, 587.33),
        bell(0.055, 0.145, 783.99, 0.68),
    ])
    yield "ui_cancel", -13.0, one_shot(0.19, [
        Note(0.0, 0.19, (Partial(464, 0.8, 11, 233), Partial(902, 0.18, 24, 470))),
    ])
    yield "ui_alert", -10.0, one_shot(0.44, [
        Note(0.0, 0.23, (Partial(349.23, 0.75, 8), Partial(736, 0.32, 14))),
        Note(0.20, 0.24, (Partial(369.99, 0.68, 7), Partial(767, 0.30, 12))),
    ])
    yield "flux_delivered", -12.0, one_shot(0.41, [
        bell(0.0, 0.17, 293.66, 0.85),
        bell(0.085, 0.20, 440.00, 0.73),
        bell(0.165, 0.245, 587.33, 0.62),
    ], (824, 0.0, 0.15, 0.25, 0.12, 16.0))
    yield "construction_complete", -11.0, one_shot(0.56, [
        Note(0.0, 0.33, (Partial(196, 0.55, 6, 147), Partial(437, 0.25, 11, 332))),
        bell(0.18, 0.38, 392.00, 0.8),
        bell(0.27, 0.29, 587.33, 0.55),
    ], (1437, 0.0, 0.20, 0.80, 0.30, 13.0))
    yield "unit_ready", -11.0, one_shot(0.38, [
        bell(0.0, 0.16, 440.00, 0.78),
        bell(0.10, 0.28, 659.25, 0.68),
        bell(0.12, 0.26, 880.00, 0.31),
    ])
    yield "combat_pulse", -13.0, one_shot(0.21, [
        Note(0.0, 0.21, (Partial(226, 0.48, 18, 95), Partial(1529, 0.22, 27, 540)),
             attack=0.003),
    ], (4201, 0.0, 0.21, 0.62, 0.28, 18.0))
    yield "combat_impact", -12.0, one_shot(0.35, [
        Note(0.0, 0.35, (Partial(150, 0.76, 15, 53), Partial(311, 0.24, 17, 110)),
             attack=0.003),
    ], (8352, 0.0, 0.31, 1.02, 0.16, 16.0))
    yield "dustline_ambience", -17.0, ambience(16, 6509, (52, 104, 156, 247), 135, 2)
    yield "frozen_relay_ambience", -17.0, ambience(16, 1673, (46, 121, 182, 349), 320, 3)


def ogg_encode(output, channels, peak_dbfs):
    peak = max(abs(sample) for channel in channels for sample in channel)
    gain = 32767 * 10 ** (peak_dbfs / 20) / peak
    data = array("h")
    for frame in zip(*channels, strict=True):
        data.extend(round(sample * gain) for sample in frame)
    if sys.byteorder != "little":
        data.byteswap()

    pcm = BytesIO()
    with wave.open(pcm, "wb") as stream:
        stream.setnchannels(len(channels))
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(data.tobytes())

    subprocess.run([
        "ffmpeg", "-v", "error", "-nostdin", "-y",
        "-f", "wav", "-i", "pipe:0", "-map_metadata", "-1", "-fflags", "+bitexact",
        "-c:a", "libvorbis", "-q:a", "3", str(output),
    ], input=pcm.getvalue(), check=True)
    return 20 * log10(gain * peak / 32767)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=REPO_ROOT / "assets" / "audio")
    options = parser.parse_args()
    options.out.mkdir(parents=True, exist_ok=True)
    for name, peak, channels in cue_pack():
        output = options.out / f"{name}.ogg"
        result_db = ogg_encode(output, channels, peak)
        print(f"{output.name:28} {len(channels[0]) / RATE:5.2f}s "
              f"{len(channels)}ch {result_db:5.1f} dBFS {output.stat().st_size:7,d} bytes")


if __name__ == "__main__":
    main()
