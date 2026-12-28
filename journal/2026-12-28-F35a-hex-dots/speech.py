#!/usr/bin/env python3
"""speech.py SAMPLE.wav OUT.wav: the bundled real speech (16 kHz, mono) with a pause of 1.3 s after each phrase, and
faint room noise (-60 dB) under all of it. SAMPLE is FluidAudio's 03-diff-explanation-16.9s.wav."""
import array
import random
import sys
import wave

RATE = 16000
PHRASES = [(1.05, 2.55), (2.8, 5.0), (5.15, 7.55), (8.05, 10.3), (10.35, 12.15), (12.3, 15.75)]  # seconds

with wave.open(sys.argv[1]) as f:
    assert f.getframerate() == RATE and f.getnchannels() == 1
    speech = array.array("h", f.readframes(f.getnframes()))
out = array.array("h", [0] * RATE)
for start, end in PHRASES:
    out += speech[int(start * RATE):int(end * RATE)] + array.array("h", [0] * int(1.3 * RATE))
random.seed(1)
out = array.array("h", (max(-32768, min(32767, round(s + random.gauss(0, 32)))) for s in out))
with wave.open(sys.argv[2], "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(RATE)
    f.writeframes(out.tobytes())
print(len(out) / RATE, "s")
