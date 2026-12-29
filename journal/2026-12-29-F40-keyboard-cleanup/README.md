# F40: the dictation keyboard cleans up Polished text, with the app closed

Polished with the app closed is now cleaned up in the dictation keyboard by Apple's Foundation Models. The take is
transcribed, cleaned, and inserted without opening the app. Checked on the Test iPhone (iPhone 15 Pro, iOS 27).

## What changed

- `KeyboardCleanup.swift`: `KeyboardCleaner` holds the prompt, the parts, the guards and the notes. `AppleCleanupModel`
  makes the call, after upstream's `KeyboardAppleCleanupRunner.swift`.
- `KeyboardDictation.swift`: at the start of a Polished take it warms the model, then cleans the text, then inserts it.
  Cancel and hiding the keyboard stop it.
- `KeyboardOutcomeNote.swift`, `TryItStep.swift`, `SetupStep.swift`: the setup's try-it step.
- Three new notes in `DictationNote`.
- `TestInput` has the launch argument `-testKeyboardCleanup fails`.
- `build.sh` links FoundationModels weakly. Checked: the keyboard has `LC_LOAD_WEAK_DYLIB`.

## Decisions

- Own cleanup server set: Polished still opens the app when the person has one, since only the app asks that server.
  Ignoring the server would be a step back.
- No Apple Intelligence: the raw text is inserted with a hint, as the task says. So on an iPhone without it, every
  Polished take with the app closed comes raw until F41's setting (noted on F41).
- The setup ends when cleanup cannot work on the phone (no Apple Intelligence, unsupported language), because trying
  again would not help. It does not end on a failed or timed-out cleanup, nor while iOS is still getting Apple's model.
- Parts of 150 words, not the app's 600.
- Apple's `permissiveContentTransformations` guardrails. Upstream uses the default ones.
- Upstream refuses transcripts over 720 tokens. This is not copied: long takes are cut into parts instead.

## Measured on the Test iPhone

Log: `speech-log.txt`. Spoken text: `said.txt`. Cleaned long take: `long-cleaned.txt`.

- Short takes of 130 to 240 characters were cleaned in 0.5 to 1.3 s, with the model warmed.
- A 3.4-minute take of 766 words was transcribed in about 2 s, cleaned in 6 parts in about 19 s, and 731 words were
  inserted.
- Memory in the keyboard after takes: 100 to 117 MB of the 177 MB limit. F39 had 96 to 106 MB for Raw.

## Found on the phone and fixed

- Apple's model sometimes gave its reply back inside `<transcript>` tags, which landed in the note. The tags are
  stripped now.
- With parts of up to 600 words, the model left out a fifth of a 3,000-character part. With 150 words it keeps nearly
  all of it.

## Review fixes

- While iOS is still getting Apple's model, the keyboard said there is no Apple Intelligence, and the setup ended. That
  has a hint of its own now, and the setup goes on.
- In the try-it step a Polished take with no note about its cleanup counted as cleaned up. It does not any more.

## Checked on the Test iPhone

The pictures are `states.jpg`, left to right: being cleaned up; cleaned; after Undo; a failed cleanup (raw text and
hint); a language Apple's model does not support (Bulgarian, although the speech was English, hence the nonsense words
from Ribbon 1); the setup after a failed cleanup; the setup after one that worked.

- Cancel inserts nothing and keeps the take in Recent.
- Runs used `iphone.sh` in this folder, in parts (`ONLY=...`). The last run, `setup short language`, is on the final
  build. All of it was seen to work, but the script ended with exit 1: the iPhone's log connection had dropped early
  in the run, so its last line, a search in that log, found nothing. That run has no times. The script says so now.
- Linux tests: KeyboardCleanupTests (7), and new cases in KeyboardDictationTests and OnboardingTests.

## Tried and failed, and what was learned

- A tap on Cancel during a short take's cleanup came too late (under 1 s). Cancel was checked on a 1.7-minute take.
- A very long own prompt, meant to force a failure, still got cleaned text. Why is not looked into. The test option
  `-testKeyboardCleanup fails` was added instead.
- Script mistakes: the script read an empty note as "Note". The test script's own input check is too short for a long
  wav, so `test-input.wav` is named in `iphone.sh`. iOS starts a process of the app by itself (F39 saw it too), and
  the script ends that process before the take.

## Known

- Apple's model changes short sentences more than Text Edit does. "so I think we should meet on Wednesday" became
  "Meet on Wednesday" in some runs, and once "Can you meet on Wednesday at 3?". This is the trade-off the person was
  told of (`docs/research/keyboard-recording.md`). F41 brings the other choice.
- After several takes in one keyboard, a take of 3.5 minutes was refused for lack of memory by F39's gate (49 MB
  free, about 51 needed). It stayed in Recent, and the keyboard said so.
- In another run, long after a first load, iOS sent memory warnings at 143 MB, and the text still came.

## Not verified

- Cancel, Undo, the long take and the failed cleanup on the final build: they were checked on the builds just before it.
- An iPhone without Apple Intelligence, with it off, or still getting its model. The Test iPhone has it on. Only Linux tests cover it.
- iOS 26. None is here; the phone runs iOS 27. The keyboard's weak link was checked only in the load command, so
  that it still opens on iOS 17 to 25 is not verified.
- Languages other than English cleaned up on the phone.
- A cleanup that really hangs. Only a Linux test covers it.
- The word list and an own prompt on the phone. Only Linux tests cover them.
- Real speech into the microphone. Only the wav was used.
- The iPhone 18 Pro.
