# B2: guesses go on through a long dictation

With "Clean up while I talk" off, a 160 s dictation now takes 17.9 s from Stop to text on the Test iPhone (iPhone 15 Pro),
instead of 26.4 s, with the same text. The cause was in `Guesser.swift`, and the fix is there too. The setting is F18
(`journal/2026-12-28-F18-clean-up-while-talking/journal.md`); F18a timed it and found this bug.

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

The price: after a long passage left out, the guesses start again later than with the old rule, about one written token
for every 12 left out. The old rule needed two. Cleanup seldom drops that much at once.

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

After the fix all 8 tests pass (limits: 60 steps, 3 in a row; 50 steps), and so does `tools/check.sh`.

A third new test, "a long passage left out is found again", passes on the old code too. It guards the new rule. It is
not proof of the bug.

The first version of the long transcript test also passed on the old code. It left out the case change "the second" ->
"The second", which is what starts the slip.

## iPhone

Before the fix: main's `Guesser.swift` in an otherwise equal build, one round. After: two rounds. Same wav, same script.

| about 160 s, setting off | Before (main) | After, round 1 / 2 |
|--------------------------|---------------|--------------------|
| Stop to text             | 26.41 s       | 17.87 / 17.87 s    |
| Steps                    | 418           | 73 / 73            |
| Guesses right            | 126 of 194    | 471 of 549, both   |
| Reply tokens             | 544           | 544 / 544          |
| Time of the reply        | 22.24 s       | 13.61 / 13.84 s    |

F18a's run had 26.23 / 26.71 s and 421 steps. With the setting on, Stop to text is 0.87 s before and 0.85 s after (round 1).

Command: `ROUNDS="1 2" MARKS="160.8" tools/device-test.sh --no-build --then journal/2026-12-28-F18-clean-up-while-talking/iphone.sh`,
after `ios/build.sh --device` with `OWL_TEST_WAV=talk.wav` (`ROUNDS=1` for the before run). The runs passed, which
includes removing the app from the Test iPhone.

What is left of the time: checking a guess still costs per token, so the reply does not get as fast as the step count
falls. This is an inference from the timings (73 steps in 13.6 s), not measured.

## Texts

The text before and after the fix is the same, byte for byte, with the setting off and on. The fix changes only the speed.
It differs from F18a's text in 7 small places ("gets out" / "gets there", "the Dodd" / "the dog"). Main's code gives those
too with this wav, so they come from the sound: this `talk.wav` is most likely not the exact file F18a used.

## Failed on the way

- F18a's times were first taken as the "before". The different words showed that the sound was not the same, so main's
  code was timed again with this wav.
- That run failed twice before any dictation: WebDriverAgent closed the connection, at a different step each time. The
  third try passed.

## Why F18 missed it

F18's check was Linux tests of splitting, joining, fallback and discard, plus the gate. It never ran the Guesser on a
long reply. The timing was left to F18a, which found this. The existing Guesser tests used 40 distinct numbers, where
no pair stands twice.

## Not verified

- A real voice: one synthetic voice only.
- Texts that differ much more from the transcript than this talk does.
- An iPhone 18 Pro: none here.

## Files

- `log-off-160.txt`: the log lines of both rounds after the fix. `log-off-160-before.txt`: those of main's code.
- `text-off-160-1.txt`: the text, the same before and after.
