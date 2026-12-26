"""Makes two-speakers.wav (16 kHz mono, 147.5 s) from two-speakers.txt with two Piper voices, for iphone.sh.

Put en_US-ryan-high.onnx and en_US-amy-medium.onnx, each with its .onnx.json, from
https://huggingface.co/rhasspy/piper-voices in an empty folder outside the repo, and run it there:

  uv run --with piper-tts --with numpy python .../make-wav.py
"""
import pathlib
import wave

import numpy as np
from piper import PiperVoice

RATE, GAP = 16000, 0.45
voices = {"R": PiperVoice.load("en_US-ryan-high.onnx"), "A": PiperVoice.load("en_US-amy-medium.onnx")}
parts = [np.zeros(RATE // 2, np.float32)]
for line in pathlib.Path(__file__).with_name("two-speakers.txt").read_text().splitlines():
    who, text = line.split("|")
    sound = np.concatenate([c.audio_float_array for c in voices[who].synthesize(text)])
    rate = voices[who].config.sample_rate
    n = int(len(sound) * RATE / rate)
    sound = np.interp(np.arange(n) * rate / RATE, np.arange(len(sound)), sound).astype(np.float32)
    parts += [sound * 0.7 / max(abs(sound)), np.zeros(int(GAP * RATE), np.float32)]
all_ = np.concatenate(parts)
all_ += np.random.default_rng(1).normal(0, 0.001, len(all_)).astype(np.float32)
with wave.open("two-speakers.wav", "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    out.writeframes((all_ * 32767).astype("<i2").tobytes())
print(f"{len(all_) / RATE:.1f} s")
