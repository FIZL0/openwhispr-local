# Text Edit inside the keyboard (R5a, 2026-12-30)

Measured on the Test iPhone (iPhone 15 Pro, iOS 27), inside the real dictation keyboard with Ribbon 1 loaded. The limit is 176 MB.

## Answer

Yes, build it, as F46. Run Text Edit in the dictation keyboard, with llama.cpp built without Metal there. It fits, but only just: F46 ships only if the peak keyboard memory stays at 160 MB or less with Full keyboard on.

Use Text Edit 0.8B Q8_0, the 36/38 file that the app already downloads. The mapped weights do not count against the limit, so Q4 does not save memory: without Metal, Q4 peaked at 142, 172, 172 and 147 MB (F, J, K, L) and Q8 at 172 MB (E), so the spread between runs is larger than any difference between the two. Q4 is a little faster (median about 0.7 s against 0.8 s) but gets one sentence more wrong and would be a second download. Q8 was measured in one run only, and that run (172 MB) is above F46's 160 MB gate, as two of the four Q4 runs are: F46 cannot ship until the jump below is gone.

Nothing smaller than Q4_K_M was tried: a smaller file only makes the mapped weights smaller, which the limit does not count. A context of 512 was tried only with Metal (C, D). Without Metal it would save about 6 MB of KV cache, but leaves less room for a long take (a 5 minute one needed 742 prompt tokens).

Core ML is not the way for now. See Core ML below.

## Scores

The set is `docs/research/self-corrections.tsv` (38 transcripts), scored with `tools/cleanup_score.py`, the scorer behind `tools/cleanup-score.sh`. That script runs the set in the app, so here a test build ran it inside the keyboard instead. Peak memory is the highest value logged during the try.

For comparison, from `docs/research/self-corrections.md`: Apple's model in the keyboard scored 19/38, at 1.33 s average per transcript. Text Edit 2B in the app scored 35/38, at 1.46 s average.

## The tries

| try | settings | fits or killed | peak keyboard memory | time per sentence | score |
|---|---|---|---|---|---|
| R4 | 0.8B Q8, llama.cpp with Metal, context 1024, batch 64 | killed | 169-174 MB | - | - |
| A | Q8, Metal, ctx 1024, batch 64 | killed while loading | 162 MB | - | - |
| B | as A, one output | killed at the KV cache | 161 MB | - | - |
| C | Q8, Metal, ctx 512, batch 16, one output | killed at first decode | 176 MB | - | - |
| D | Q4_K_M, Metal, ctx 512, batch 16, one output | fits, barely | 175 MB (151 running) | 1.26, 0.79, 0.62 s | 3 sentences only, 2 right |
| E | Q8, no Metal, ctx 1024, batch 16, one output | fits | 172 MB | median 0.78, mean 1.04, max 7.84 s | 36/38 |
| F | Q4, same as E | fits | 142 MB | median 0.71, mean 0.80, max 1.24 s | 35/38 |
| J | F again, then long takes | fits | 172 MB | median 0.70, mean 0.94, max 7.53 s | 35/38 |
| K | F again | fits | 172 MB | median 0.72, mean 0.99, max 7.61 s | 35/38 |
| L | F again, model loaded 30 s later | fits | 147 MB (during the load; 126 after) | median 0.68, mean 0.71, max 1.13 s | 35/38 |
| I | Q4, no Metal, ctx 2048 | killed on the 2nd sentence | 181 MB | - | - |
| G | 0.8B converted to Core ML (int8), Neural Engine, Core ML's own state | does not run: the Neural Engine refused the parts ("IOSurface smaller than the model expects"), all 38 inserted raw | 142 MB | - | 0 run |
| H | same, state passed in and out | fits | 158 MB | median 1.95, mean 2.00, max 2.93 s; first 20.7 s | 27/38 |

In E, J, K and L, Ribbon 1 transcribed again afterwards with both models loaded: 0.3-0.45 s for a 17 s sample.

## What took the memory

llama.cpp with Metal, of 176 MB:

- The empty keyboard: 16 MB.
- Ribbon 1 loaded: usually 33-34 MB in total (19 to 61 MB seen).
- Registering Metal (compiling its shaders): +88 MB the first time (A), +56-57 MB after that (B, C, D).
- Loading the model: +73 MB. Mapped weights are not counted. Most of it is the vocabulary and tokenizer, inferred from a vocabulary-only load of about the same size.
- KV cache: 6 MB at context 512, 12 MB at 1024, 24 MB at 2048.
- Recurrent state: 19.3 MB.
- Compute buffer: 2.2 MB at batch 16.
- Output buffer: 0.95 MB with one output.

## The jump

In E, J and K, and in I (which it killed), memory rose by 30-36 MB about 1-2 s after the load, roughly 18-20 s after the keyboard started. In E, J and K it fell back a few sentences later. F (+20 MB) and L (model loaded 30 s later) did not show it. The cause is unknown.

## Longer takes

J, with the sample repeated:

- A 67 s take was cleaned in 2.5 s.
- A 118 s take: cleanup ran past its time limit after 10.9 s, and the raw text was kept.
- A 304 s take was cleaned in 11.9 s, from 3125 to 1029 characters.

The sample was one passage repeated, so the model probably merged the repeats. Whether a real long take loses words was not checked.

## Core ML

The converted model on the Neural Engine ran a part at about 4 ms a step only with its state passed in and out (H). H scored 27/38. The reason for the lower score is unknown. On the desktop, 8-bit rounding and 16-bit math each still cleaned 3 sentences correctly.

The tokenizer alone still cost about 58 MB. It takes six model files to convert and compile. Not recommended.

## Not verified

- The iPhone 18 Pro, other iPhones, and other iOS versions.
- Full keyboard on (about 4 MB more). The 160 MB limit is for that setting, and it is not measured here.
- Takes recorded through the microphone with the model loaded. The spike transcribed a sound file.
- Q8 without Metal, more than once.
- The cause of the memory jump.
- Heat, Low Power Mode, memory warnings, and use in apps other than the test screen.
- Whether real long takes lose words.
