"""Generate original music and stylized meadow foley (Python standard library)."""
from array import array
from math import exp, pi, sin
from pathlib import Path
from random import Random
import wave

RATE = 22050
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio"


def note(data, start, frequency, length, volume, instrument="bell"):
    offset = round(start * RATE)
    count = min(round(length * RATE), len(data) - offset)
    for i in range(max(0, count)):
        t = i / RATE
        release = min(1.0, max(0.0, (length - t) / 0.12))
        attack = min(t / 0.02, 1.0)
        if instrument == "pad":
            envelope = min(t / 0.35, 1.0) * min((length-t) / 0.5, 1.0)
            tone = sin(2*pi*frequency*t) + 0.16*sin(2*pi*frequency*2*t)
        elif instrument == "flute":
            envelope = attack * release * (0.62 + 0.38*exp(-t*3.0))
            phase = 2*pi*frequency*t + 0.012*sin(t*2*pi*4.2)
            tone = sin(phase) + 0.12*sin(phase*2) + 0.04*sin(phase*3)
        else:
            envelope = attack * release * exp(-t*4.2)
            tone = sin(2*pi*frequency*t) + 0.20*sin(2*pi*frequency*2.01*t)*exp(-t*4)
        data[offset+i] += tone * max(0.0, envelope) * volume


def save(name, data, peak=0.8):
    maximum = max(abs(value) for value in data) or 1.0
    gain = min(1.0, peak / maximum)
    # Short edge fades avoid clicks, including when a track loops.
    edge = min(round(RATE*0.015), len(data)//2)
    for i in range(edge):
        data[i] *= i / edge
        data[-1-i] *= i / edge
    samples = array("h", (round(max(-0.98, min(0.98, value*gain))*32767) for value in data))
    with wave.open(str(OUT / (name + ".wav")), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(samples.tobytes())


def chime(name, duration, notes):
    data = [0.0] * round(duration*RATE)
    for start, frequency, length, volume in notes:
        note(data, start, frequency, length, volume)
    save(name, data)


def movement(name, seed, duration, weight=1.0, airy=False):
    rng = Random(seed)
    data = [0.0] * round(duration*RATE)
    smooth = 0.0
    for i in range(len(data)):
        t = i / RATE
        white = rng.uniform(-1.0, 1.0)
        smooth += 0.16 * (white - smooth)
        attack = min(1.0, t/0.006)
        decay = exp(-t*(20.0 if not airy else 10.0)) * max(0.0, 1.0-t/duration)
        thump = sin(2*pi*(145*t-75*t*t)) * 0.25 * exp(-t*35.0)
        rustle = (white-smooth)*0.14 + smooth*0.6
        if airy:
            thump *= 0.3
        data[i] = attack*decay*(rustle+thump)*weight
    save(name, data)


def music():
    data = [0.0] * (RATE*24)
    melody = [659.25,783.99,880,783.99,659.25,587.33,523.25,587.33,
              659.25,783.99,1046.5,880,783.99,659.25,587.33,523.25,
              880,1046.5,1174.66,1046.5,880,783.99,659.25,783.99,
              659.25,587.33,523.25,587.33,659.25,587.33,523.25,523.25]
    for i, pitch in enumerate(melody):
        note(data, i*0.75, pitch, 0.56 if i%4 != 3 else 0.68, 0.18, "flute")
        if i % 2 == 0:
            note(data, i*0.75+0.18, pitch*2, 0.5, 0.045)
    for index, chord in enumerate([(130.81,196.0,261.63),(110.0,164.81,220.0),
                                  (87.31,130.81,174.61),(98.0,146.83,196.0)]):
        for pitch in chord:
            note(data, index*6.0, pitch, 5.9, 0.065, "pad")
        for beat in range(8):
            note(data, index*6+beat*0.75, chord[beat%3]*2, 0.7, 0.07)
    save("meadow", data, 0.65)


def ambience():
    rng = Random(781)
    data = [0.0] * (RATE*24)
    slow = 0.0
    for i in range(len(data)):
        t = i / RATE
        white = rng.uniform(-1.0, 1.0)
        slow += 0.028*(white-slow)
        breeze = 0.45 + 0.25*sin(2*pi*t/12) + 0.12*sin(2*pi*t/3.0)
        data[i] = slow*breeze*0.45
    for start in [1.5, 5.7, 10.4, 16.2, 20.4]:
        for chirp in range(3):
            begin = round((start+chirp*0.19)*RATE)
            length = 0.13
            pitch = rng.uniform(1600.0, 2300.0)
            for i in range(round(length*RATE)):
                t=i/RATE
                phase=2*pi*(pitch*t + 1500.0*t*t)
                data[begin+i] += sin(phase)*sin(pi*t/length)**2*0.10
    save("ambience", data, 0.35)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    chime("click", 0.12, [(0,660,0.1,0.23)])
    chime("correct", 0.55, [(0,523.25,0.30,0.38),(0.11,783.99,0.4,0.34),(0.2,1046.5,0.3,0.14)])
    chime("wrong", 0.38, [(0,349.23,0.25,0.28),(0.09,293.66,0.26,0.26)])
    chime("complete", 1.15, [(i*0.13,pitch,0.65,0.32) for i,pitch in enumerate([523.25,659.25,783.99,1046.5])])
    chime("timeout", 0.8, [(i*0.15,pitch,0.35,0.27) for i,pitch in enumerate([659.25,523.25,392.0])])
    chime("game_over", 1.25, [(i*0.21,pitch,0.55,0.26) for i,pitch in enumerate([523.25,440,392,261.63])])
    chime("tick", 0.09, [(0,880,0.085,0.16)])
    for variant in range(4):
        movement("step_%d" % (variant+1), 310+variant, 0.14, 0.8+variant*0.06)
    movement("jump", 512, 0.24, 0.9, airy=True)
    movement("land", 711, 0.28, 1.6)
    music()
    ambience()
    print("Generated 15 original music and foley assets in", OUT)
