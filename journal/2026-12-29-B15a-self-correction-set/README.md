# B15a: a fixed set for self-corrections (2026-12-29)

Polished should keep only the new plan when the speaker corrects one ("Walmart at 2 PM. Actually, let's do Target at 3 PM."),
but on build 0.1.490 it kept both. This task adds a fixed set of 38 raw transcripts and a scorer, so the cleanup can be
measured the same way each time. The first run on the Test iPhone shows that Apple's model in the keyboard passes 19 of 38
and Text Edit 2B in the app passes 35 of 38. Apple's model is what keeps both versions. No fix is made here.

The set and its scores are in `docs/research/self-corrections.md`, which also has every output.

## Reproduced

The check FAILED on main's cleanup (before any fix), Test iPhone, report-actually.
- Raw: "Pick me up from Walmart at 2 PM. Actually, let's do Target at 3 PM."
- Output (Apple's model in the keyboard): "Pick me up from Walmart at 2 PM. Let's do Target at 3 PM."
- Wanted: "Pick me up from Target at 3 PM."

The same happens with "actually" after a comma (report-comma) and with no "actually" at all (report-plain). With "No wait"
in its place (report-no-wait) it is right. Text Edit is right on all five report takes.

Main's prompt, model call and guards are unchanged on this branch. The code change is the split of `outcome(of:heard:)`
into `KeyboardDictation.cleanUp`, with no change in behaviour, plus the test-build launch argument `-testCleanupSet`.

## What is here

- `docs/research/self-corrections.tsv` (in `docs/research/`): the 38 raw transcripts, 28 corrections and 10 kept whole.
- `tools/cleanup-score.sh` and `tools/cleanup_score.py`: build, install, run the set in the app and in the keyboard, score it.
- `cleanup-keyboard.txt`, `cleanup-app.txt`, `scores.md`: the outputs of the first run, 2 runs of each transcript.
- `said.txt` and `speech.sh`: for B15a1, what the two speech engines write for the reported sentences. Not run here.

## First run

Auto-detect, an empty word list, the default prompt. Counts are over both runs (76 outputs per engine):
- Apple's model in the keyboard: 11 of 28 corrections, 8 of 10 kept whole, 19 of 38.
- Text Edit 2B in the app: 25 of 28, 10 of 10, 35 of 38.
- Both runs gave the same text for every transcript. Neither engine fell back to the raw text.
- Average time per transcript: 1.33 s in the keyboard, 1.46 s in the app.

The first run waited about 25 minutes for the Test iPhone, which another task held.

## Second run

`tools/cleanup-score.sh --no-build`, without `--keep`, 15:07 the same day: the same text for all 38 transcripts from both, so
the same scores (19 and 35 of 38). It took the app and its data off the Test iPhone again.

After the review the scorer also asks for every wanted word where nothing may be removed. The scores of both runs stay the same.

## Decisions

- The cleanup is run from written transcripts, so the model alone is measured. The speech engines are not in it (B15a1).
- A text is scored on its facts, not its exact wording. Models write numbers and marks in their own way, so "2 PM" and
  "2 p.m." both count. The word for word count is shown beside the score (36 of 76 for Apple's model, 66 of 76 for Text Edit).
- A low score does not fail `tools/cleanup-score.sh`, since this task has no fix. A transcript with no output does fail it.
- The speech part was split off as B15a1.
- What keeps both versions is the model, by elimination: the sentence split, the Text pass and `CleanupGuards` do not. The
  link to the prompt's line on emphasis is a guess (see the research note).

## Not verified

- The person's iPhone 18 Pro. The Test iPhone is an iPhone 15 Pro.
- The raw text of the reported take. Only the Polished text was reported.
- What the speech engines write. That is B15a1.
- The model warmed as in a real take. The set's requests are not warmed.
- Other languages, a word list, or an own prompt.
- Text Edit 0.8B and 4B.
