# B15a1: what the speech engines write for four sentences (2026-12-29)

Both speech engines keep every cue that was said ("actually", "no wait", "I mean") in the Raw text. The cue goes missing
later, in the cleanup: both Polished texts keep the old plan (Walmart at 2 PM) and drop the cue. Ribbon 1 puts commas around
the cue, and Apple puts a full stop before it. The Maria/Daniel correction comes out right in both. No fix is made in this task.

The table, both Polished texts and the conclusions are in `docs/research/self-corrections.md`, under "What the speech engines
write (B15a1)".

## What was done

- Four sentences (`said.txt`, in the B15a folder) were made into one wav with a computer voice: piper-tts en_US-lessac-medium,
  1.3 s of quiet after each sentence, 16 kHz mono, 22.06 s.
- On the Test iPhone (iPhone 15 Pro), 2026-12-29 18:15-18:23, the dictation keyboard took that wav in Notes with Auto-detect:
  one Raw take and one Polished take per engine, four takes in all. The keyboard's log confirmed the engine of each take.
- The 8 raw texts (Raw from each engine, for the four sentences) were added to `docs/research/self-corrections.tsv` as the rows
  `said-ribbon-actually`, `said-ribbon-plain`, `said-ribbon-no-wait`, `said-ribbon-i-mean`, and the same four with `said-apple-`.
- `journal/2026-12-29-B15a-self-correction-set/speech.sh` now records the keyboard's log and fails when the wrong engine wrote a
  take. It was run with `SPEECH_SECONDS=23`.
- `docs/research/self-corrections.md`: the counts now say 46 transcripts, 36 corrections, 10 kept whole, and a new section
  "What the speech engines write (B15a1)" was added.

## Reproduced

The check FAILED on main before any fix: both Polished takes keep the old plan. The
app's code on this branch is main's. Said "... Walmart at two PM. Actually, let's do Target at three PM.", Polished from Ribbon 1
gave "Pick me up from Walmart at 2 PM. Let's do Target at 3 PM.", as in the report. No fix is made in this task.

## Tried and failed

- The first iPhone run stopped before `speech.sh`. WebDriverAgent closed its connection (RemoteDisconnected) in
  `device-test.sh`. The same command, run again, passed.

## Decisions

- One take of all four sentences, as the task said. Each sentence as a take of its own was not made.
- The 8 new rows are not scored through the cleanup. They are left for B15b's runs. The first scores in the note cover the
  first 38 transcripts only.

## Clean-up run

`tools/device-test.sh --no-build`, without `--keep`, passed at 18:23 the same day: the app, its keyboard and its data are off the
Test iPhone. The rig then said "couldn't tidy the iPhone 15" (closing the app switcher, screen off), so that step was run again.
The notes with the four takes stay in Notes on the Test iPhone.

## Not verified

- A real voice and the microphone. The sentences came from a computer voice fed in as a wav.
- Each sentence as a take of its own. The four sentences were one take.
- A spread of Raw takes. Each engine had one Raw take, so there is no spread.
- The iPhone 18 Pro. All runs were on the Test iPhone (iPhone 15 Pro).
- The raw text of the person's reported take.
- The scores of the 8 new rows in the set.
- Other languages.
- The claim that the "actually" missing from both Polished texts was in the Raw takes. The Polished takes' own raw text was not
  read; this is an inference from the Raw takes of the same wav.
