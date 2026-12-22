"""Create original, small PCM sounds; run with Python 3 (standard library only)."""
from pathlib import Path
from math import sin, pi, exp
import wave
from array import array

RATE = 22050
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio"

def make(name, duration, notes):
    data = [0.0] * round(duration * RATE)
    for start, frequency, length, volume in notes:
        for i in range(min(round(length * RATE), len(data) - round(start * RATE))):
            t = i / RATE
            envelope = min(t / 0.012, 1.0) * (1.0 - t / length) ** 2
            tone = sin(2*pi*frequency*t) + 0.18*sin(2*pi*frequency*2*t)
            data[round(start*RATE)+i] += tone * envelope * volume
    samples = array("h", (round(max(-1, min(1, sample))*32767) for sample in data))
    with wave.open(str(OUT / (name + ".wav")), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(samples.tobytes())

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    make("click", 0.12, [(0, 660, 0.1, 0.18)])
    make("correct", 0.45, [(0, 523.25, 0.25, 0.23), (0.12, 783.99, 0.3, 0.2)])
    make("wrong", 0.32, [(0, 293.66, 0.3, 0.19), (0.08, 261.63, 0.22, 0.15)])
    make("complete", 0.9, [(i*0.13, pitch, 0.45, 0.22) for i,pitch in enumerate([523.25,659.25,783.99,1046.5])])
    melody = [659.25,783.99,880,783.99,659.25,587.33,523.25,587.33,659.25,783.99,1046.5,880,783.99,659.25,587.33,523.25]
    notes = [(i*0.75, pitch, 0.65, 0.22) for i,pitch in enumerate(melody)]
    notes += [(i*3, pitch, 2.6, 0.14) for i,pitch in enumerate([130.81,164.81,146.83,130.81])]
    make("meadow", 12.0, notes)
    print("Generated five original audio assets in", OUT)
