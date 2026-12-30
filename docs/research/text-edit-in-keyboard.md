# Text Edit inside the keyboard (R5a, 2026-12-30)

Measured on the Test iPhone (iPhone 15 Pro, iOS 27), inside the real dictation keyboard with Ribbon 1 loaded. The limit is 176 MB.

## Built (F46)

Text Edit 0.8B now cleans up Polished takes inside the dictation keyboard. Measured on the Test iPhone only (iPhone 15 Pro, iOS 27, 2026-12-30), in Notes, with Full keyboard on, real takes from a test wav and the microphone's page open beside it.

What the build does:

- Before Text Edit loads, Ribbon 1 is let go of (34 MB; it reloads in 0.15 s after). Metal is let go of too (29 MB; iOS gives it back about 2 s after the last frame). While Text Edit works, the dots are drawn without Metal.
- Text Edit is loaded only once the words are there, and freed after each take. The model loads first (61 to about 80 MB). Its context (about 40 MB) waits up to 3 s for the memory that Metal and Ribbon 1 give back: 0.24 to 0.33 s in fresh keyboards, 0 in later takes.
- The raw text is written to the kept recording (`KeptRecording.heard`, and `isCleaning`) before the cleanup starts.

The wait exists for one failure. An earlier version without it reached 161 MB in one fresh keyboard: the model loaded in 0.19 s, before Metal's memory was back. iOS sent a memory warning, cleanup stopped and the raw text was inserted.

Peaks, five fresh keyboards with Full keyboard on, final code. The table is the highest memory each keyboard logged (`journal/2026-12-30-F46-polished-in-keyboard/memory-log.txt`).

| fresh keyboard | process ID | highest memory |
|---|---|---|
| 1 | 30797 | 130.1 MB |
| 2 | 30808 | 127.5 MB |
| 3 | 30818 | 128.1 MB |
| 4 | 30828 | 128.3 MB |
| 5 | 30840 | 129.7 MB |

The first keyboard after an install, whose Ribbon 1 took 15 s to load: 131.6 MB. In the run before, one such keyboard reached 141 MB: iOS sent a memory warning with 36 MB still free, which stopped the cleanup (raw text) and kept Ribbon 1 out for 5 minutes. Now a warning stops Text Edit only below 16 MB free, and one that comes while Text Edit works leaves Ribbon 1 alone. No real warning came after that change; a made one in the middle of a cleanup did not stop it. After merging main, a first keyboard peaked at 137.2 MB. 

Full keyboard off: 126.2 MB. The keyboard that cleaned the 46 transcripts of the score set one after the other: 136.0 MB, no warning. The highest of all, 141 MB, is 19 MB under the 160 MB gate.

Speed: for an 8 to 12 s take, from words ready to text, about 2.2 s in a fresh keyboard and 1.6 to 1.9 s for later takes.

Long take: 104 s of made speech that repeats nothing (`journal/2026-12-30-F46-polished-in-keyboard/said-long.txt`). The transcriber gave Text Edit 1518 characters, and the cleaned text is 1423. It was cleaned in 11.6 s, every sentence was kept, with one slip ("in in February") and "like" kept once.

Killed during the cleanup (`-testKeyboardCleanup dies`): iOS shows its own keyboard. When ours is picked again, the raw text goes in. A take later than 30 s old goes to Recent, as before. A keyboard hidden during the cleanup leaves the take behind, and the next keyboard cleans it again without transcribing it again.

Skips, all in the keyboard:

- Too little free memory: "Not enough free memory to clean up. Inserted the raw text."
- A take that does not fit the context of 1024 tokens with its cleaned copy (roughly over 2 minutes of speech): "Too long to clean up in the keyboard. Inserted the raw text."
- Ribbon 1 still loading (0.4 s, 12 to 26 s after an install): the take waits for it, 1 s where Apple's model can do it instead, else 30 s.
- Text Edit set aside for a day after ending the keyboard twice in a row: Apple's model cleans the take. Without Apple Intelligence and with no pick, the app opens again, as before F46.
- The raw text could not be written down first: no model is loaded and the raw text goes in.

Use: Text Edit 0.8B is used only when it is downloaded and the keyboard's memory limit on this iPhone is high enough. The keyboard notes that limit in the App Group (`owl.keyboard.memoryLimit`). Without a pick, an iPhone without Apple Intelligence now uses "In the keyboard" when that holds, else "Open the app". A pick already made stays.

Build: `ios/llama.sh` makes a second framework set without Metal for the keyboard: `llama_keyboard.framework` and `ggml_cpu_keyboard_{base,dotprod,i8mm}.framework`. The app keeps its own set.

Scores (`tools/cleanup-score.sh --small`, all outputs in the journal's `scores.md`): 36 of the first 38 transcripts (the gate was 34), 42 of all 46, 10 of 10 kept whole. Text Edit 0.8B in the app gave the same results. Average cleanup 0.93 s, 1.95 s at most.

Apple's model in the keyboard scores a little higher on the same set since B15b: 37 of 38 and 45 of 46 (`self-corrections.md`). Its prompt was tuned on these transcripts, so the set favors it. Which is better on other dictations is not known. Where Text Edit 0.8B is downloaded, the keyboard now uses it even with Apple Intelligence on, as F46 asked.

## Answer

Yes, build it, as F46. Run Text Edit in the dictation keyboard, with llama.cpp built without Metal there. It fits: with Full keyboard on, five fresh keyboards peaked at 127.5 to 130.1 MB, under the 160 MB gate (see "Built (F46)").

Use Text Edit 0.8B Q8_0, the 36/38 file that the app already downloads. The mapped weights do not count against the limit, so Q4 does not save memory: without Metal, Q4 peaked at 142, 172, 172 and 147 MB (F, J, K, L) and Q8 at 172 MB (E), so the spread between runs is larger than any difference between the two. Q4 is a little faster (median about 0.7 s against 0.8 s) but gets one sentence more wrong and would be a second download. Q8 was measured in one run only, at 172 MB, which is above F46's 160 MB gate. The 172 MB runs of the jump (E, J, K) were first keyboards after an install; F46 lets go of Ribbon 1 and Metal before Text Edit loads, so the final build stays under the gate (see "Built (F46)").

Nothing smaller than Q4_K_M was tried: a smaller file only makes the mapped weights smaller, which the limit does not count. A context of 512 was tried only with Metal (C, D). Without Metal it would save about 6 MB of KV cache, but leaves less room for a long take (a 5 minute one needed 742 prompt tokens).

Core ML is not the way for now. See Core ML below.

## Scores

The set is `docs/research/self-corrections.tsv` (38 transcripts), scored with `tools/cleanup_score.py`, the scorer behind `tools/cleanup-score.sh`. That script runs the set in the app, so here a test build ran it inside the keyboard instead. Peak memory is the highest value logged during the try.

For comparison, from `docs/research/self-corrections.md`, before B15b: Apple's model in the keyboard scored 19/38 (37/38 since), at 1.33 s average per transcript. Text Edit 2B in the app scored 35/38, at 1.46 s average.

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

In E, J and K, and in I (which it killed), memory rose by 30-36 MB about 1-2 s after the load, roughly 18-20 s after the keyboard started. In E, J and K it fell back a few sentences later. F (+20 MB) and L (model loaded 30 s later) did not show it.

The cause is now known. It is Ribbon 1 finishing its first load after an install: that load takes 12 s, and then Core ML holds about 29 MB of IOSurface buffers (memory tag 88), plus some more while it loads (`journal/2026-12-30-F46-polished-in-keyboard/first-load.txt`: +29 MB at the end of the load, and none in the next keyboard). By the order of R5a's logs, E, I, J and K were each the first keyboard after an install, and F and L the second; that is an inference, as those logs do not show the load. In R5a, the "Ribbon" text at 15 s most likely came from Apple's speech recognition standing in (inference, not checked).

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
- Takes spoken into the microphone. In F46 the microphone's page ran beside the test wav, but the words came from the wav.
- Heat, Low Power Mode, memory warnings, and apps other than Notes.
- Other languages.
- Whether long takes lose words in general. One 104 s take was checked (see "Built (F46)").
