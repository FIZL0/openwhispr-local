# 2026-12-25 F10: cleanup guards

A Polished reply from a cleanup model is checked before it is inserted. When it fails a check, the raw text is
inserted instead. The checks are in `ios/Sources/Core/CleanupGuards.swift`, and `DictationPipeline.swift` uses them
for the phone and for the server.

## What was done

- `ios/Sources/Core/CleanupGuards.swift`: a port of upstream's `cleanupOutput.ts` (commit 41454d8). It has the checks
  for duplicated, empty and runaway replies. The check for lost words is new. It also strips reasoning blocks
  (`think`, `thinking`, `reasoning`), in place of `CleanupPrompt.strippingThinking`. That part was written fresh:
  VoiceInk's code was not read.
- `DictationPipeline.swift`: calls the guards for the phone and the server.
- `ios/tests/CleanupGuardsTests.swift`: 17 tests.
- NOTICE entry for the port.

## The lost words check

- With at least 6 spoken words, a reply that keeps under a third of them is refused.
- Fillers, repeated words and names of marks are not counted. A run of letters said one by one
  counts as one word.
- Digits count one each, so "555-123-4567" is 10 words. List numbers such as "1." count as none.
- Only words that were said count as kept, so a chat answer of the same length is refused too.
- A reply of several lines with nothing but list numbers is refused from 2 spoken words on.
- Exception to the "under a third" rule: a reply of 2 or more words that is exactly the end of what was said is
  accepted. The speaker took the rest back.

## How it was checked

- 42 typed transcripts in English, German, French and Chinese. They went through OpenWhispr Text Edit 2B Q4_K_M on
  llama-server b13714, on the desktop's CPU, at temperature 0. Then they went through the guards.
- After the fix, two "first point new line..." lists were refused. Their replies were "1.\n2.\n3.", which is right.
- One contrived run of mark names was refused: "open bracket see above close bracket dash period period period".
  This does no harm, because the raw text is inserted.
- The tests use typed transcripts. They do not use real speech.

## What failed

- Without the ending exception, two good cleanups were refused:
  - "i want to order the pizza actually no forget that let's just get burgers" gave "Let's just get burgers."
  - "delete that last part scratch that never mind just say thanks" gave "Just say thanks."

  The exception fixed both.
- The first version counted every word of a reply as kept, and accepted "1.\n2." for two points. The review found
  both. The 42 replies gave the same verdicts after the fix.

## Decisions

- A refused phone reply gives the raw text, with the existing hint `cleanupFailed` ("Cleanup failed. Inserted the
  raw text.").
- A refused server reply goes on to the phone, like every other server failure, with `remoteCleanupFailed`. Its
  message changed from "Cleanup server not available." to "Cleanup server gave no usable text.". The server may well
  have answered, so "not available" was wrong.
- One bad part of a long transcript refuses the whole cleanup, as upstream does.
- With the person's own prompt, only the empty check runs. That prompt may ask for a summary or a translation, so
  the other checks would refuse good replies. Upstream does the same.
- Dictus `PolishGuardrail` (MIT) was read. Its length band is covered by runaway and lost words. Its language check
  was left out. It needs Apple's NaturalLanguage, which cannot be tested on Linux. It also refuses speakers who mix
  languages. No translated reply was seen in the 42.
- Upstream's word segmenter is replaced by the fallback upstream has for phones without one. It counts each
  character as a word for Chinese, Japanese, Korean and Thai.

## Not verified

- The 0.8B and 4B models.
- Real speech.
- The iPhone. No app session exists yet (F2).
- Replies from other models on a server.
