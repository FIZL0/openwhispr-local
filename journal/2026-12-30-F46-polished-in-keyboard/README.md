# F46: Polished in the keyboard, cleaned up by Text Edit 0.8B

Outcome: Text Edit 0.8B now cleans up Polished takes inside the dictation keyboard, with the app closed. On the Test
iPhone (iPhone 15 Pro, iOS 27), five fresh keyboards peaked at 127.5 to 130.1 MB with Full keyboard on, under the 160 MB
gate. The highest seen was 141 MB, in a first keyboard after an install. Scores: 36 of the first 38 (the gate was 34), 42 of
all 46. Apple's model scores 37 and 45 on the same set, but its prompt was tuned on it.

## What I did

- Text Edit 0.8B runs in the keyboard's own process, in a llama.cpp without Metal (`ios/llama.sh` makes a second set:
  `llama_keyboard.framework` and `ggml_cpu_keyboard_*`).
- Before Text Edit loads, Ribbon 1 is let go of (34 MB, reloads in 0.15 s) and Metal is let go of (29 MB). While Text Edit
  works, the dots are drawn without Metal.
- Text Edit loads only once the words are there, is freed after each take, and its context waits up to 3 s for the memory
  that Metal and Ribbon 1 give back.
- The raw text is written to the kept recording before the cleanup starts. A cleanup that a killed keyboard leaves
  behind is inserted raw by the next keyboard. A hidden keyboard's take is cleaned again by the next one.
- A Text Edit cleanup has its own kill guard count (`.cleanup`). Two in a row set Text Edit aside for a day, and Ribbon 1
  goes on.
- Test side: the microphone's web page runs beside the test wav (`KeyboardTestCapture`), so the memory is that of a real
  take. `MemoryPeak.swift` logs `memory peak N MB`. The test option `-testKeyboardCleanup dies` kills the keyboard in the
  middle of the cleanup. `tools/cleanup-score.sh --small` runs the set with 0.8B.
- Skips: too little free memory, a take too long for context 1024 (roughly over 2 minutes of speech), Text Edit set aside.
  The first two insert the raw text with a note. The last lets Apple's model clean the take, or opens the app where there
  is none. While Ribbon 1 loads, a take waits: 1 s where Apple's model can do it, else 30 s.
- Used only when Text Edit 0.8B is downloaded and the keyboard's memory limit on this iPhone is high enough
  (`owl.keyboard.memoryLimit`). With no pick, an iPhone without Apple Intelligence uses "In the keyboard" when that holds.

## What failed

- The first runs loaded Text Edit beside Ribbon 1 and Metal: 103 to 106 MB were in use when the words were ready, so there
  was no room and the raw text went in.
- An earlier version had no wait for Metal's memory. In one fresh keyboard it reached 161 MB: the model loaded in 0.19 s,
  before Metal's memory was back. iOS sent a memory warning, cleanup stopped and the raw text was inserted. That is why
  the wait (up to 3 s) exists.
- In a first keyboard after an install, iOS sent a memory warning at 141 MB with 36 MB free. The cleanup stopped and Ribbon 1
  stayed out for 5 minutes. A warning now stops Text Edit only below 16 MB free, and leaves Ribbon 1 alone meanwhile.
- The spec review found that without Apple Intelligence a take got the raw text while Ribbon 1 loaded, or with Text Edit
  set aside. Both are fixed, and so is a raw text that could not be written first.
- A WebDriverAgent connection dropped during a run. It is a known gotcha (`docs/device-testing.md`, section 6).
- My script took Apple's own keyboard for ours. Apple's keyboard has a key named Dictate too, and after a killed keyboard
  iOS shows it. The script now picks ours again before the take (`iphone.sh`, the `kill` part).

## Decisions

- Wait for the memory instead of loading early. The 161 MB run showed why.
- Free Ribbon 1 and Metal instead of shrinking Text Edit. Q4 weights did not change the peak, because mapped weights do not
  count against the limit (see `docs/research/text-edit-in-keyboard.md`).
- Keep context 1024. A take over about 2 minutes gets the raw text, with a note, instead of a longer context.
- A killed cleanup inserts the raw text. It does not retry, since a retry could kill the keyboard again.
- Text Edit has its own kill guard count, so that one bad cleanup does not turn off Ribbon 1.
- With no pick, an iPhone without Apple Intelligence now uses "In the keyboard" when Text Edit 0.8B fits, not "Open the app".

## Long take

104 s of made speech that repeats nothing (`said-long.txt`, made with piper-tts at `--length-scale 1.35`). Text Edit cleaned it in 11.6 s.
Everything said up to Done was kept (checked by reading it against `said-long.txt`). One slip remains ("in in February"), and "like" is kept once. The text is in `long.txt`.

## Peaks

| fresh keyboard | process ID | highest memory |
|---|---|---|
| 1 | 30797 | 130.1 MB |
| 2 | 30808 | 127.5 MB |
| 3 | 30818 | 128.1 MB |
| 4 | 30828 | 128.3 MB |
| 5 | 30840 | 129.7 MB |

The first keyboard after an install: 131.6 MB. Full keyboard off: 126.2 MB. The keyboards' own log is in `memory-log.txt` (30170 is the one that did the scores). The table is
also in `docs/research/text-edit-in-keyboard.md`.

## Files

- `docs/research/text-edit-in-keyboard.md`: a "Built (F46)" section, the peaks table, the corrected Answer and jump
  paragraphs, and the Not verified list.
- `ios/README.md`: the Sources entries (new and changed), the two framework sets, and the Polished section.
- `docs/device-testing.md`: the `dies` option, the test page beside the wav, the `memory peak` log, `--small`, and the
  Dictate gotcha.
- `GLOSSARY.md`: the meaning of "With the app closed".
- `journal/2026-12-30-F46-polished-in-keyboard/iphone.sh`: the test script.
- `journal/2026-12-30-F46-polished-in-keyboard/said-long.txt`, `said-short.txt`: the spoken text of the two test takes.
- `journal/2026-12-30-F46-polished-in-keyboard/long.txt`: the cleaned long take.

## Not verified

- The iPhone 18 Pro, other iPhones, and other iOS versions.
- Takes spoken into the microphone. The microphone's page ran beside the wav, but the words came from the wav.
- Heat and Low Power Mode.
- Apps other than Notes, and other languages.
- A real memory warning on the final code: none came. A made one, in the middle of a 65 s take's cleanup, did not stop it.
- On the iPhone: a take that waits for Ribbon 1's slow load (it was done before the take ended), and Text Edit set aside.
- After merging main (B13b), three fresh starts (128.5 to 137.2 MB), the kill and the made memory warning ran again and
  passed; the score set, the long take and Full keyboard off did not run again.
- The long take and Full keyboard off ran just before the last small change (what a memory warning does), which
  they do not touch. The five starts and the score set ran on the code as it was before the merge, the score set twice with the same result.
- That R5a's tries with the jump were first keyboards after an install: inferred from the order of its logs.
- Whether long takes lose words in general. One 104 s take was checked.
- Whether Text Edit 0.8B or Apple's model is better on dictations outside the score set.
