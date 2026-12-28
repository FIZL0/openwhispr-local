# R4: dictate from the keyboard without opening the app (first session: spike built, nothing measured yet)

The findings page `docs/research/keyboard-recording.md` is not written: the iPhone 15 Pro was locked by other tasks
(B717, then B6) the whole session. The measuring is left to the follow-up part.

## Rebuild the spike (it compiles and links)
In a new scratchpad folder: copy `ios/` (without `build/`), `NOTICE` and `docs/`, `git init` it, then
- put `spike/KeyboardViewController.swift`, `spike/KeyboardWebCapture.swift` in `ios/Sources/Keyboard/`;
- put `spike/SpikeModels.swift`, `spike/SpikeLog.swift` in `ios/Sources/Shared/`, `spike/SpikeApp.swift` in `Sources/App/`;
- move `Sources/App/Session/LlamaEngine.swift` and `Guesser.swift` to `Sources/Shared/`;
- use `spike/build.sh` (links FluidAudio and llama.cpp into the keyboard); run it with `--device`.

`spike/setup.sh` installs it and turns the keyboard on (needs the lock `owl-R4`; it names this session's paths, edit
them). `spike/lockwait.sh SECONDS` waits for the lock.

## What to do on the phone
- App launch options: `-spikeMic` (ask for the microphone), `-spikeModels` (download Ribbon 1, Text Edit 0.8B and 2B
  into the App Group: test phone only), `-spikeClean` (speech, Foundation Models, TE2 and TE0.8B in the app).
- Keyboard buttons (`wda key NAME`): Rec, Cold, Stop, Mem, Speech, SpeechRec, SpeechDL, FM, Ribbon, TE08, TE08small,
  TE08gpu, TE2, Next, Info, Clear.
- Log: `OpenWhisprLocal/spike.log` in the App Group (`ios file pull --app-group=GROUP --remote=... --local=...`);
  syslog lines start `OWLSPIKE`. Recording: `OpenWhisprLocal/spike-rec.wav`.
- Run Rec once before the app has the microphone (permission prompt?), then in Notes, Safari, Messages with the app
  closed. Hide the keyboard, switch apps and ring a Clock timer while recording.

## R4's full text, which R4a must answer
Dictate from the keyboard without opening the app, as Hex on the iPhone does. Prove it on the iPhone 15 Pro and say how
to build it. The person asked for it. Now: with no live session the first Dictate opens our app (DictationRemote.open).
Hex (MIT) does it since https://github.com/anomalyco/hex/pull/1999, iOS 26 and later: iOS lets no keyboard extension
record, so a hidden WKWebView in the keyboard records with getUserMedia under the app's microphone permission, and
Apple's SpeechTranscriber writes it down; a live session still records in the app; iOS 18 to 25 keep opening the app.
Read its ios/HEXKeyboard/KeyboardLocalDictation.swift, and upstream OpenWhispr's WebAudioCapture and
KeyboardParakeetTranscriber.swift. Build a throwaway spike in the scratchpad or on the task's branch, not in the shipped
app, and measure with our app fully closed: does it record in Notes, Safari and Messages, is there a permission prompt,
time from tap to first sound and whether first words are cut, the keyboard's memory. Compare for the text: Ribbon 1
inside the keyboard (does it fit, load time) against Apple's SpeechTranscriber (quality, languages, whether its assets
download without a tap: our hard rule allows only downloads the person asked for). Polished: Text Edit most likely does
not fit in a keyboard; find what can work with the app closed (Apple's on-device Foundation Models, raw text now, or
open the app only for Polished) and recommend one. Never lose a dictation: docs/research/prior-art.md says Wispr lost
words when the keyboard hid during recording; test hiding the keyboard, switching apps and a call, and say how the
audio so far is kept. Outcome: a findings page docs/research/keyboard-recording.md with the measurements, a clear yes or
no, the spec lines that change (its 'Session model' call), and the build tasks queued with plan add; put the Polished
choice to the person as a question if it is a real trade-off. Check: the page holds the measured numbers from the iPhone
15 Pro for each point above, with logs or screenshots in the journal.
The person decided: use as much of Hex's code as possible, with credit, but the text must still be cleaned up. So
Polished with the app closed must give cleaned text, never raw as the normal outcome: find the way that does (test
whether Text Edit 0.8B can run in the keyboard at all, Apple's on-device Foundation Models from the keyboard, a
hand-over to the app). Raw is only the fallback when cleanup fails. Also read Hex's current files, which go further than
PR 1999: KeyboardWebCapture.swift, KeyboardParakeet.swift (Parakeet speech inside the keyboard, so perhaps Ribbon 1
too), KeyboardInterruptedRecording.swift, AppleIntelligenceCleanupSettings.swift, and the cleanup in HEXShared.

Still unread: upstream `WebAudioCapture` and `KeyboardParakeetTranscriber.swift`, Hex's `KeyboardParakeet.swift` and the
cleanup in HEXShared. Hex's Apple Intelligence cleaner is `ios/HEXMobile/TranscriptCleanup.swift`. The hand-over to the
app has no spike button. A real call is unsolved; the Clock timer is only a stand-in.

## Read so far (Hex at commit 0b1583898fa540ce56d1028b6f500183b397801b, upstream OpenWhispr)
- `KeyboardWebCapture.swift`: hidden 2x2 `WKWebView`, getUserMedia + ScriptProcessor, sends Int16 PCM as base64;
  heals a muted or ended track after interruptions; grants WebKit's own capture question.
- `KeyboardLocalDictation.swift`: capture page prepared before the first tap; on `keyboardWillHide` the recording is
  stopped, kept as a file and transcribed by the next keyboard (`KeyboardInterruptedRecording`, 24 h); needs free
  memory before starting, else opens Hex.
- `KeyboardParakeetSettings.swift`: Parakeet V2 in the keyboard, measured by Hex on an iPhone 17 Pro, iOS 27.2: limit
  177 MB, Neural Engine memory not counted, up to 91 MB while recording; needs a limit of 131 MB; 90 s at most.
  These are Hex's numbers, not ours.
- `KeyboardSpeech.swift`: SpeechTranscriber in the keyboard; Hex downloads its assets there without asking, which our
  download rule does not allow.
- Upstream `KeyboardAppleCleanupRunner.swift`: Apple's Foundation Models from the keyboard (runs outside the
  keyboard's memory, per its comment). Hex's keyboard does not use Apple Intelligence cleanup.

## Not verified
- Everything on the iPhone 15 Pro: recording, permission prompt, tap-to-sound, memory, Ribbon 1, SpeechTranscriber,
  Text Edit, Foundation Models, hiding, app switching, interruptions. A real phone call: no way to place one seen yet.
