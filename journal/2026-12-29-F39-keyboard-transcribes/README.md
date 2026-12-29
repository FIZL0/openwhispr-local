# F39: the dictation keyboard turns its take into text, with the app closed

In Raw, the dictation keyboard turns its take into text with Ribbon 1 itself, with the app closed. Checked on the
Test iPhone (iPhone 15 Pro, iOS 27).

## What changed

- `KeyboardTranscriber.swift`: loads Ribbon 1, finds the voice, transcribes, and watches memory.
- `RibbonKillGuard.swift`: Hex's kill guard and memory gate.
- `KeyboardDictation.swift`: take, then text, then the field.
- `RibbonLoader.swift`: the loading that the app and the keyboard share. It moved out of `RibbonTranscriber.swift`,
  so the code is not in both.
- `KeyboardTestCapture.swift` and the launch argument `-testKeyboardInput` are new. `-testKeyboardRecords` and
  `canTranscribe` are removed.
- `build.sh` links FluidAudio into the keyboard. The keyboard's program is 8.6 MB now.

## Decisions

- Polished still opens the app until F40. Otherwise the keyboard would insert raw text where the app cleans it up today.
- A take cut off by the keyboard closing is inserted when the next keyboard comes within 30 s of its end. Later its
  text goes to Recent, because the field may be another one. After 24 h only the kept recording stays.
- Fallback: before a take, Dictate opens the app. After a take, the recording stays in Recent for Try again, and the
  app is not opened.
- No speech: the recording is deleted, as the app does.
- Hex's 90 s cap is not used. A take of 4.5 min fits (measured), and 5 min is the longest.
- Loads and transcriptions are counted apart in the kill guard. Hex's successful load would otherwise forget a
  transcription that ended the keyboard.
- Hidden keyboards are not marked.
- Hex's check that the model really runs on the Neural Engine is left out. Phones before the A14 are excluded instead.
- The keyboard does not use a remote transcription server. The spec says keyboard dictation uses Ribbon 1.

## Checked on the Test iPhone

Run 3 of `iphone.sh`. The log is `speech-log.txt`. The pictures are `getting-ready.png` and `states.png`, left to right:
text after waiting for the first load, back at once after Home, back after a minute, Recent, the real microphone in a
quiet room saying No speech was heard, and Polished recorded by the app.

- First load: 11.5 to 12.1 s in three runs. Later loads: 0.20 to 0.39 s.
- Speech of 12 to 28 s turned into text in 0.35 to 0.42 s.
- A 274.6 s take turned into text in 2.8 s.
- Memory: 50 to 54 MB just after loading in a fresh keyboard process. 96 to 106 MB after several takes. 117 MB after
  the long one. The limit is 177 MB.
- Dictating during the first load: the text comes when the load ends.
- Recording files are gone after insertion.
- `tools/check.sh` passed: 20 KeyboardDictationTests, 7 RibbonKillGuardTests, 16 KeyboardStateTests.

## Tried and failed, and what was learned

- Run 1 failed in the script. Notes reopens the same note, so an old text looked like a late insertion. The script
  counts texts now.
- Run 2 failed because a process of the app existed. It started at 00:51:40, 2 s before the tap on Dictate. It had no
  session in its log, and the keyboard did the transcription. It was probably prewarmed by iOS. This is not proven.
  The script now checks for no session and for Notes in front, and it prints such a process.

## Review fixes

The kill guard could keep a mark after a refused transcription, or set one while the keyboard was hidden. Either would
set Ribbon 1 aside for nothing. Both are fixed. Linux tests cannot reach these two paths, because KeyboardTranscriber
needs FluidAudio.

## Merged with F34 (Cancel)

F34 landed meanwhile. Its Cancel ended the take like Done, which here would have inserted the text. Now Cancel inserts
nothing, and the kept recording stays in Recent. Checked on the Test iPhone during the first load (`ONLY_CANCEL=1`,
`cancel.png`): nothing inserted, the recording kept, the next take inserted.

## Known

- While Getting ready shows, its message hides the language and mode pickers for about 12 s.

## Not verified

- Real speech into the keyboard's microphone turned into text. No one speaks to this phone. Only the wav was used, and
  the real microphone in silence.
- The kill guard with a real kill by iOS.
- A real memory warning.
- iOS 26, the iPhone 18 Pro, and phones with less memory. None was available.
- Languages other than English in the keyboard.
- A phone call or alarm in the middle of a take, followed by transcription. Only a Linux test covers it.
