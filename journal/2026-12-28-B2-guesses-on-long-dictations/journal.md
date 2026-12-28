# B2: guesses go on through a long dictation

With "Clean up while I talk" off, a 160 s dictation now takes 17.9 s from Stop to text on the Test iPhone (iPhone 15 Pro),
instead of 26 s. The cause was in `Guesser.swift`, and the fix is there too. The setting is F18
(`journal/2026-12-28-F18-clean-up-while-talking/journal.md`). The "before" run is F18a's, from the same day
(`journal/2026-12-28-F18a-clean-up-while-talking-on-iphone/journal.md`).

## Cause

`Guesser.guess` (`ios/Sources/App/Session/Guesser.swift`) took a match of the last two tokens of the reply in the
transcript, however far ahead it was. Its place in the transcript never moved back.

In the F18a talk, at "for some boxes? The second thing is the budget. The tiles", the case change "the second" ->
"The second" made the guesses start to slip by single-token matches. Then ". The" took the place from token 80 to 146.
Pairs like ", because", ". I" and ". One" took it on to 333, 440 and 474 of 549, while the reply was only at token 53 to
84. After that nothing was left to match.

## Fix

Each token of a match may move the place by at most 12 tokens (`reach`). The best score wins: 12 times the matched
length, minus the distance from the expected place. The place can go back. So a short match only counts near the
expected place, and a long one counts anywhere.

12 was picked in a simulation. For the 160 s talk, 8 to 24 all gave 96 steps. After 200 dropped tokens, 24 was a bit
better (36 steps against 45 at 12), and 4 was worse (74 steps).

## Simulation on Linux

Before the fix, a simulation of the old rule ran on Linux, with the real Text Edit 2B tokenizer (llama-server on this
machine). The transcript was F18's `talk.txt`, and the reply was F18a's `text-off-160-1.txt`. The old rule gave 504
steps, with 40 of 98 guesses right. The new rule gives 96 steps, with 449 of 590 right. The steps differ from the
phone's, because `talk.txt` is not exactly what Ribbon 1 heard.

## Tests

New tests in `ios/tests/CleanupEngineTests.swift` run on main's `Guesser.swift` before the fix. Two failed:

- "in a long transcript the guesses go on after each changed word": 272 steps for 289 words, and 218 steps in a row
  without a right guess.
- "the guesses come back from a wrong place": 125 steps.

After the fix all 8 tests pass (limits: 60 steps, 3 in a row; 50 steps).

A third new test, "a long passage left out is found again", passes on the old code too. It guards the new rule. It is
not proof of the bug.

The first version of the long transcript test also passed on the old code. It left out the case change "the second" ->
"The second", which is what starts the slip.

## iPhone

Setting off, about 160 s, two rounds. The "before" is F18a's run from the same day. It was not measured again: nothing
under `ios/` changed between F18a and this task (`git diff` is empty), and the wav and the script were the same.

| about 160 s, setting off   | Before             | After              |
|----------------------------|--------------------|--------------------|
| Stop to text, round 1 / 2  | 26.23 / 26.71 s    | 17.87 / 17.87 s    |
| Steps                      | 421                | 73                 |
| Guesses right              | 124 of 194         | 471 of 549         |
| Reply tokens               | 545                | 544                |
| Time of the reply          | about 22 s         | 13.61 / 13.84 s    |

With the setting on, after the fix, round 1 took 0.85 s from Stop to text (before: 0.89 / 0.83 s).

Command: `ROUNDS="1 2" MARKS="160.8" tools/device-test.sh --no-build --then journal/2026-12-28-F18-clean-up-while-talking/iphone.sh`,
after `ios/build.sh --device` with `OWL_TEST_WAV=talk.wav`. The Test iPhone was cleaned up after.

What is left of the time: checking a guess still costs per token, so the reply does not get as fast as the step count
falls. This is an inference from the timings (73 steps in 13.6 s), not measured.

## Texts

The texts of round 1 and round 2 are identical (`ios/build/device-test/b2-after/text-off-160-1.txt` and
`text-off-160-2.txt`). Compared with F18a's `text-off-160-1.txt`, they differ in 7 places:

- "gets out at 3" -> "gets there at 3"
- "rained the whole week" -> "rained a whole week"
- "the Dodd can stay" -> "the dog can stay"
- "And please do not" -> "Please do not"
- "in this shed, right behind" -> "in the shed right behind"
- "same. One" -> "same, one"
- "to the station we need" -> "to the station, we need"

The guesses should change only the speed, not the text. The cause of these differences was not looked into.

## Why F18 missed it

F18's check was Linux tests of splitting, joining, fallback and discard, plus the gate. It never ran the Guesser on a
long reply. The timing was left to F18a, which found this. The existing Guesser tests used 40 distinct numbers, where
no pair stands twice.

## Not verified

- A real voice: one synthetic voice only.
- Texts that differ much more from the transcript than this talk does.
- An iPhone 18 Pro: none here.

## Files

- `log-off-160.txt`: the log lines of both rounds.
- `text-off-160-1.txt`: the text of round 1.
