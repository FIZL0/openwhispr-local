# B13a: Apple's speech while Ribbon 1 loads (2026-12-29)

The dictation keyboard no longer makes a take wait for Ribbon 1's first load after each build. A take that ends before
the load is done is transcribed by Apple's SpeechTranscriber, when its files for the language are on the iPhone, and
Ribbon 1 goes on loading for the next take. The check FAILED on main before the fix: on the Test iPhone the text came
6.4 s after Done, 6.28 s of it waiting for Ribbon 1's load, with "Getting ready for the first time…" on screen. After the
fix the text was in the field about 2 s after Done, and Ribbon 1 loaded 6.5 s after Done. Apple's transcripts go through
the same Text pass, Word list and cleanup. Real speech through the microphone is not verified.

## What changed
- `ios/Sources/Keyboard/KeyboardAppleSpeech.swift` (new): picks the installed locale for the language and transcribes a
  take with SpeechTranscriber, with the average confidence. It never downloads.
- `ios/Sources/Keyboard/KeyboardTranscriber.swift`: a take waits up to 1 s for a load other than the first, then goes to
  Apple. An empty result, or one below 0.6 sure, is dropped and the take waits for Ribbon 1 as before.
  "Getting ready for the first time…" shows only when Apple cannot stand in.
- `ios/Sources/Shared/TestInput.swift`: the test-build launch argument `-testKeyboardSpeech apple`.
- `ios/tests/KeyboardAppleSpeechTests.swift` (new): tests the language pick on Linux.
- `docs/research/keyboard-recording.md`, `docs/device-testing.md`, `ios/README.md`, `NOTICE`: the notes for the above.

## Reproduced
The check FAILED on main before the fix (`before.txt`). Test iPhone (iPhone 15 Pro, iOS 27), app closed, fresh install,
Notes, Raw, Auto-detect, English iPhone, speech by piper-tts (`said.txt`):
- Done at 11:32:14.99.
- Ribbon 1 loaded at 11:32:21.06, an 11.16 s load.
- Text at 11:32:21.37: 6.4 s after Done, 6.28 s of it waiting for the load.
- Field empty 1.9 s after Done, with "Getting ready for the first time…" on screen.

`iphone.sh` repeats it. Build with the speech first: make `said.wav` (16 kHz) from `said.txt` with piper-tts
(en_US-lessac-medium, 1.3 s of quiet after each line), then `OWL_TEST_WAV=said.wav ios/build.sh --device`. Run it with
`tools/device-test.sh --no-build --then journal/2026-12-29-B13a-apple-speech-while-loading/iphone.sh`. The script
leaves Ribbon 1 out before its first take. Set `TRANSCRIPTS` to the length of the speech to add Apple's Raw and Polished
takes with Ribbon 1 held back. `said.wav` is not kept in this folder.

## After the fix
`after.txt`, same iPhone and steps:
- Apple transcribed 3.9 s of speech in 0.34 s while the load ran, sure 0.97. Keyboard memory 101 MB, 76 MB free.
- The text was in the field at the first look after Done, about 2 s after Done (Done at 12:18:02.44).
- Ribbon 1 loaded at 12:18:08.91, an 11.49 s load, 6.5 s after Done. Memory 62 MB, 115 MB free.
- The next take went to Ribbon 1: 11.8 s of speech in 0.39 s, after 0.00 s for the load.
- `before-after-polished.png`: before, after, and Polished from Apple.

## Transcripts
Apple's transcripts with Ribbon 1 held back (`-testKeyboardSpeech apple`), one 29 s take, 0.43 s, sure 0.84. The said
text is `said.txt` with its lines joined. The Polished from Ribbon 1 is its transcript of the same speech, from the run in
"Tried and failed" 3 (`polished-ribbon.txt`).

| | Text |
|---|---|
| Said | The train leaves at seven forty five from platform twelve. I talked to Maria about the garden project, and it costs three thousand dollars. Um, so I think we should, uh, meet on Tuesday, no wait, on Wednesday at three. And, um, please bring the, the final report with you. |
| Raw (Apple) | The train leaves at 745 from platform 12. I talk to Maria about them. Garden project, and it costs $3000. Um, so I think we should. Ah, meet on Tuesday, no wait, on Wednesday at 3. And, um, please bring the the final report with you. |
| Polished (Apple) | The train leaves at 7:45 from platform 12. I talk to Maria about the garden project, and it costs $3,000. I think we should meet on Tuesday, no, on Wednesday at 3. Please bring the final report with you. |
| Polished (Ribbon 1) | The train leaves at 7:45 from platform twelve. I talked to Maria about the Garden project, and it costs three thousand dollars. I think we should meet on Tuesday, on Wednesday at 3. Please bring the final report with you. |

Cleanup fixed "745", joined the sentence a stray full stop had cut, and dropped the fillers and the doubled "the". The
self-correction is only half resolved in both Polished texts, and one wrong word ("talk" for "talked") stays. Raw keeps the
stray full stops and digits, as expected.

Wrong language: German speech, Auto-detect, English iPhone. Apple heard English, sure 0.45 on the 3.8 s take
(`after-german.txt`) and 0.39 on a longer one (its log is not kept), against 0.97 and 0.84 for English. With the 0.6 limit
the German take waited 6.22 s for Ribbon 1 and came out right.

## Decisions
- Language: the one set. Auto-detect means the iPhone's first language, never another. Any installed region of the
  language will do, and the iPhone's own region comes first (`KeyboardAppleSpeech.pick`).
- Files: `SpeechTranscriber.installedLocales` decides, not `AssetInventory.status` (see "Tried and failed").
- The keyboard never downloads. Files missing, or Apple failing: the take waits for Ribbon 1 as before.
- Loads other than the first take 0.4 s, so a take waits up to 1 s for one before Apple gets it.
- Sure enough means an average confidence by character of at least 0.6. Below that, or an empty result, Apple's text is
  dropped. The limit is strict on purpose: too strict only means the old wait.
- `-testKeyboardSpeech apple` delays Ribbon 1 by 10 minutes in the keyboard, so that Apple gets the takes. It lasts until
  `-testReset` or another word.

## Tried and failed
1. The first "before" run missed the load: Notes opened with our keyboard already up, so the load was over before Done.
   `iphone.sh` now leaves on the English keyboard first.
2. The first fix also required `AssetInventory.status == .installed`. It says `supported` for English although the files
   are there and work (another app or iOS got them; R4's log-5 shows the same), so Apple was never used. Now
   `SpeechTranscriber.installedLocales` decides. Task B13c (a row in Settings > Models to download the files) should know
   this.
3. With Ribbon 1 held back for only 2 minutes it was back before the Polished take, so that take was Ribbon 1's. Now 10
   minutes.

## Not verified
- Real speech through the microphone: every take was played from a file.
- An iPhone without Apple's files for the language. The path is the old wait; the failed fix (2) took exactly that path
  and waited.
- The 0.6 limit on noisy or accented speech, and other language pairs.
- Other iPhones, and iOS 26.
- Apple failing in the middle of a take. The take then waits for Ribbon 1 and "Getting ready…" shows. That line, and the
  rule that one Chinese region never stands in for another, came with the review, after the last run on the iPhone: compiled
  and tested on Linux only.
- More than one voice and one text in Raw and in Polished.
- The person's iPhone 18 Pro, including whether Apple's English files are on it.
