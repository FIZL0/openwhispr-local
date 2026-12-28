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

## Read so far (Hex at its current main, upstream OpenWhispr)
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
