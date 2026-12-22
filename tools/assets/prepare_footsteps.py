"""Prepare grass-rustle footsteps, takeoff and landing with Python and FFmpeg.

Source MP3s are archived outside Godot's importer. Nothing is synthesized or
filtered during gameplay. Match the approved B preview before runtime mixing.
"""
from argparse import ArgumentParser
from array import array
from math import cos, pi
from pathlib import Path
import shutil
import subprocess
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
RATE = 22050
CLIPS = [
    ("single-paw-30.mp3", 0.135, 0.449),
    ("single-paw-28.mp3", 0.145, 0.399),
    ("single-paw-14.mp3", 0.145, 0.459),
]
FILTER = "highpass=f=650:p=2,lowpass=f=4800,volume=0.36"
LENGTH = 0.19


def pcm(data):
    samples = array("h", data)
    if sys.byteorder != "little":
        samples.byteswap()
    return samples


def raw(samples):
    data = array("h", samples)
    if sys.byteorder != "little":
        data.byteswap()
    return data.tobytes()


def save(path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(raw(samples))


def blend_paws(prepared, layers, duration, peak_limit):
    """Layer short recorded contacts; cap peaks without raising quiet material."""
    result = [0.0] * round(duration * RATE)
    for source, delay, gain, pitch in layers:
        samples = prepared[source]
        offset = round(delay * RATE)
        count = min(len(result) - offset, int((len(samples) - 1) / pitch))
        for i in range(count):
            position = i * pitch
            lower = int(position)
            fraction = position - lower
            value = samples[lower] * (1 - fraction) + samples[lower + 1] * fraction
            result[offset + i] += value * gain
    attack, release = round(0.004 * RATE), round(0.03 * RATE)
    for i in range(attack):
        result[i] *= 0.5 - 0.5 * cos(pi * i / attack)
    for i in range(release):
        result[-1-i] *= 0.5 - 0.5 * cos(pi * i / release)
    ceiling = min(1.0, peak_limit * 32767 / max(1.0, max(abs(v) for v in result)))
    return array("h", (round(value * ceiling) for value in result))


def prepare_motion(prepared, output_dir):
    # A light rear-paw push, then a soft front/rear settling on the same grass.
    jump = blend_paws(prepared, [(1, 0.0, 0.70, 1.10), (2, 0.012, 0.45, 1.16)], 0.16, 0.045)
    land = blend_paws(prepared, [
        (0, 0.0, 1.10, 0.96), (2, 0.014, 0.90, 0.98),
        (1, 0.032, 0.85, 0.99), (2, 0.048, 0.60, 0.96),
    ], 0.25, 0.075)
    for name, samples in [("jump", jump), ("land", land)]:
        save(output_dir / (name + ".wav"), samples)
        print("%s.wav: %.3fs; peak %.4f" % (name, len(samples) / RATE, max(abs(v) for v in samples) / 32768))


def prepare(source_dir, output_dir, ffmpeg, preview=None):
    if not shutil.which(str(ffmpeg)):
        raise ValueError("FFmpeg not found. Add it to PATH or pass --ffmpeg path/to/ffmpeg.")
    prepared = []
    for index, (name, start, end) in enumerate(CLIPS, 1):
        decoded = pcm(subprocess.check_output([
            str(ffmpeg), "-v", "error", "-i", str(source_dir / name),
            "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"
        ]))
        samples = decoded[round(start * RATE):round(end * RATE)]
        if not samples or max(abs(value) for value in samples) == 0:
            raise ValueError("Empty or silent paw source: " + name)
        # This is the pre-filter level used in the approved audition.
        gain = 0.28 * 32767 / max(abs(value) for value in samples)
        samples = array("h", (round(value * gain) for value in samples))
        edge = 66
        for i in range(edge):
            samples[i] = round(samples[i] * i / edge)
            samples[-1-i] = round(samples[-1-i] * i / edge)
        filtered = pcm(subprocess.check_output([
            str(ffmpeg), "-v", "error", "-f", "s16le", "-ar", str(RATE),
            "-ac", "1", "-i", "pipe:0", "-af", FILTER, "-f", "s16le", "-"
        ], input=raw(samples)))
        filtered = filtered[:round(LENGTH * RATE)]
        # Soften the attack and end instead of boosting the filtered signal.
        for i in range(round(0.008 * RATE)):
            filtered[i] = round(filtered[i] * (0.5 - 0.5 * cos(pi * i / round(0.008 * RATE))))
        for i in range(round(0.035 * RATE)):
            filtered[-1-i] = round(filtered[-1-i] * (0.5 - 0.5 * cos(pi * i / round(0.035 * RATE))))
        save(output_dir / ("step_%d.wav" % index), filtered)
        prepared.append(filtered)
        print("step_%d.wav: %.3fs; peak %.4f" % (index, len(filtered) / RATE, max(abs(v) for v in filtered) / 32768))
    prepare_motion(prepared, output_dir)
    if preview:
        sequence = array("h", [0] * (RATE * 7))
        for n in range(12):
            offset = round((0.3 + n * 0.52) * RATE)
            gain = [1, 0.82, 0.91, 1.04, 0.88][n % 5]
            for i, value in enumerate(prepared[n % len(prepared)]):
                sequence[offset+i] += round(value * gain)
        save(preview, sequence)
        print("Approved B audition:", preview)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", type=Path, default=ROOT / "archive" / "audio" / "footsteps")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "assets" / "audio")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    prepare(args.source_dir, args.output_dir, args.ffmpeg, args.preview)
