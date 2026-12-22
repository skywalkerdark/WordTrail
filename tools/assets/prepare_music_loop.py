"""Prepare a looping music bed from an existing 16-bit PCM WAV.

The tail overlaps the head offline; playback only repeats one imported stream.
Example for the selected 30-second reference:
  python tools/assets/prepare_music_loop.py source.wav --start 0.45 --end 29.15 --crossfade 0.81
"""
from argparse import ArgumentParser
from array import array
from math import cos, pi, sin, sqrt
from pathlib import Path
import sys
import wave

DEFAULT_OUTPUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "meadow.wav"


def write_wav(path, samples, rate, channels):
    path.parent.mkdir(parents=True, exist_ok=True)
    output = array("h", samples)
    if sys.byteorder != "little":
        output.byteswap()
    with wave.open(str(path), "wb") as wav:
        wav.setparams((channels, 2, rate, 0, "NONE", "not compressed"))
        wav.writeframes(output.tobytes())


def prepare(source, output, start, end, crossfade, preview=None):
    with wave.open(str(source), "rb") as wav:
        if wav.getsampwidth() != 2 or wav.getcomptype() != "NONE":
            raise ValueError("Input must be an uncompressed 16-bit PCM WAV.")
        rate, channels = wav.getframerate(), wav.getnchannels()
        if channels not in (1, 2):
            raise ValueError("Input must be mono or stereo.")
        duration = wav.getnframes() / rate
        end = duration if end is None else end
        if not (0 <= start < end <= duration and 0 < crossfade < (end - start) / 2):
            raise ValueError("Invalid trim range or crossfade duration.")
        wav.setpos(round(start * rate))
        samples = array("h", wav.readframes(round(end * rate) - round(start * rate)))
    if sys.byteorder != "little":
        samples.byteswap()
    frames = len(samples) // channels
    fade_frames = round(crossfade * rate)
    if fade_frames < 2 or frames <= 2 * fade_frames:
        raise ValueError("Crossfade must span at least two frames and leave a music body.")
    # Body begins just after the opening overlap. The blend at its end joins
    # back to that same sample, so the file boundary follows the source waveform.
    body = array("h", samples[fade_frames * channels:(frames - fade_frames) * channels])
    blend = array("f")
    for frame in range(fade_frames):
        phase = frame / (fade_frames - 1) * pi / 2
        outgoing, incoming = cos(phase), sin(phase)
        for channel in range(channels):
            tail = samples[(frames - fade_frames + frame) * channels + channel]
            head = samples[frame * channels + channel]
            blend.append(tail * outgoing + head * incoming)
    peak = max(max(abs(value) for value in body), max(abs(value) for value in blend))
    rms = sqrt((sum(value * value for value in body) + sum(value * value for value in blend)) / (len(body) + len(blend)))
    # Leave room for rewards and ambience; keep the original musical dynamics.
    gain = min(0.8 * 32767 / max(peak, 1), 0.11 * 32767 / max(rms, 1))
    result = array("h", (round(value * gain) for value in body))
    result.extend(round(value * gain) for value in blend)
    write_wav(output, result, rate, channels)
    if preview:
        write_wav(preview, result * 2, rate, channels)
    jump = max(abs(result[channel] - result[-channels + channel]) for channel in range(channels)) / 32768
    print("Loop: %.3f seconds, %d Hz, %d channels" % (len(result) / channels / rate, rate, channels))
    print("Gain: %.3f; peak: %.3f; RMS: %.3f; boundary step: %.6f" % (gain, peak * gain / 32768, rms * gain / 32768, jump))
    print("Saved:", output)
    if preview:
        print("Two-repeat preview:", preview)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--start", type=float, default=0.0)
    parser.add_argument("--end", type=float)
    parser.add_argument("--crossfade", type=float, default=1.0)
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    prepare(args.source, args.output, args.start, args.end, args.crossfade, args.preview)
