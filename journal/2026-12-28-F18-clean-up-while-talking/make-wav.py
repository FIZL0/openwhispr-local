"""Makes talk.wav (16 kHz mono) from talk.txt with one Piper voice, for iphone.sh, and prints when each of its long
silences starts: there a recording is stopped. Each line of talk.txt is a sentence and the silence after it.

Put en_US-ryan-high.onnx and its .onnx.json (https://huggingface.co/rhasspy/piper-voices) in an empty folder outside the
repo, and run it there:   uv run --with piper-tts --with numpy python .../make-wav.py
"""
import pathlib
import wave

import numpy as np
from piper import PiperVoice, SynthesisConfig

RATE = 16000
voice = PiperVoice.load("en_US-ryan-high.onnx")
parts, at = [np.zeros(RATE // 2, np.float32)], RATE // 2
for line in pathlib.Path(__file__).with_name("talk.txt").read_text().splitlines():
    text, gap = line.split("|")
    sound = np.concatenate([c.audio_float_array for c in voice.synthesize(text, SynthesisConfig(length_scale=1.2))])
    rate = voice.config.sample_rate
    n = int(len(sound) * RATE / rate)
    sound = np.interp(np.arange(n) * rate / RATE, np.arange(len(sound)), sound).astype(np.float32)
    parts += [sound * 0.5 / max(abs(sound)), np.zeros(int(float(gap) * RATE), np.float32)]
    at += n
    if float(gap) > 2:
        print(f"silence from {at / RATE:.1f} s")
    at += len(parts[-1])
all_ = np.concatenate(parts)
all_ += np.random.default_rng(1).normal(0, 0.001, len(all_)).astype(np.float32)
with wave.open("talk.wav", "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    out.writeframes((all_ * 32767).astype("<i2").tobytes())
print(f"{len(all_) / RATE:.1f} s")
