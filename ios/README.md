# iOS app and keyboard

The iOS app and keyboard extension of OpenWhispr Local. iOS 17+, arm64. Bundle ids `com.ryha.openwhisprlocal`
(the app) and `com.ryha.openwhisprlocal.keyboard` (the keyboard), App Group `group.com.ryha.openwhisprlocal`.
It is built on Linux with no Mac or Xcode, the same way `~/repos/comeover/ios` and `~/repos/iFizBox` build
their native apps (see iFizBox's `docs/native.md`, "Building on Linux").
The app opens on the home screen (`Sources/App/Home`): what is still missing, whether the microphone is on, and how
to dictate. It began as a feasibility check that the build links FluidAudio and llama.cpp and that both run on the
phone. The spec is `docs/superpowers/specs/2026-12-25-openwhispr-local-design.md`, section "First task". OpenWhispr
Local is unofficial and not affiliated with OpenWhispr or Gizmo Labs.

## What the build needs

- `SWIFT_TOOLCHAIN`: a swift.org Linux toolchain 6.4.x, matching the SDK. On this machine it is
  `~/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04`.
- `IOS_SDK`: an `iPhoneOS27.1.sdk` extracted from an Xcode `.xip`. On this machine it is
  `~/.local/share/ios-sdk/iPhoneOS27.1.sdk`. `~/repos/iFizBox/tools/ios-sdk.sh` makes one.
- `LD64_LLD`: an `ld64.lld`. The default is rustup's `gcc-ld/ld64.lld`, else `ld64.lld` on PATH.
- `RCODESIGN`: `rcodesign`, on PATH or at `~/.cargo/bin/rcodesign` (`cargo install apple-codesign`).
- clang, clang++, curl, patch, unzip, zip, sha256sum.

## Dependencies

The versions are pinned in `build.sh` and checked by sha256. Each one is downloaded once into `OWL_DEPS_CACHE`
(default `~/.cache/openwhispr-local`).

- FluidAudio 0.18.5, commit `84f3724aa6fd7b53cb90360270acdf0276665fb4`, the revision upstream OpenWhispr pins.
  The source is the GitHub tarball, Apache-2.0. It is patched with `ios/patches/fluidaudio-ribbon-blank-id.patch`:
  Ribbon 1 has an 8,198-token vocabulary, so the caller's blank ID 8198 is kept. It is the same change as
  upstream's `ensure-patched-fluidaudio.js`.
  - `build.sh` compiles its Swift sources with `-swift-version 6 -D Diarizer -package-name FluidAudio`. TTS is left
    off. Every TTS file is `#if TTS`, so it compiles to nothing. The two C helpers, `FastClusterWrapper.cpp` and
    `MachTaskSelf.c`, are compiled too.
  - The compiled module is cached in the deps cache as `fluidaudio-<key>`. The key is the revision, the patches,
    the swiftc version, the SDK name and the flags. Worktrees share it. The first build takes about 3 minutes;
    later builds reuse the cache.
  - NemoTextProcessing, a prebuilt binary target in FluidAudio's `Package.swift`, is not linked. FluidAudio uses
    it only under `canImport`.
- llama.cpp b13714 (2026-12-25), built from source. `build.sh` downloads the source tarball of tag `b13714` and checks
  its sha256. `ios/llama.sh` compiles it, which takes about 50 s, once; the result is cached as `llama-<key>` in the
  deps cache. It makes `llama.framework`, with the Metal backend and Accelerate but no CPU backend, and three
  frameworks with llama.cpp's CPU code: `ggml_cpu_base` (A12), `ggml_cpu_dotprod` (A13) and `ggml_cpu_i8mm` (A15 and
  later). The release's CPU code uses none of the dot-product or matrix instructions. iOS refuses GPU work from the
  background, and a dictation is cleaned up in the background, so cleanup runs on the CPU and needs the chip's own
  instructions. The Metal kernels are embedded as source, and it has the qwen35 architecture. The build makes a second
  set for the dictation keyboard, without Metal: `llama_keyboard.framework` and `ggml_cpu_keyboard_{base,dotprod,i8mm}.framework`,
  for Text Edit 0.8B in the keyboard (see "Recording in the keyboard"). The app keeps its own set. The app embeds all eight
  in `OpenWhisprLocal.app/Frameworks/` (rpath `@executable_path/Frameworks`; the keyboard's is `@executable_path/../../Frameworks`).
  Headers and Modules are removed from the copy of `llama.framework`. `ios/llama.sh` says why in its header comment.
- Hex for iPhone, commit `d4d2827` (`hex_rev` in `build.sh`), MIT License, for the full keyboard only. The source is the
  GitHub tarball, checked by sha256 (`hex_sha`), about 97 MB. `build.sh` extracts the files that `ios/hex-files.txt`
  lists and the word lists of the eight languages, then patches them with `ios/patches/hex-*.patch`. The section "The full
  keyboard's framework" under "The dictation keyboard" says how they are compiled.

## Build, check

- `ios/build.sh --unsigned` (also the default with no argument) writes `ios/build/OpenWhisprLocal-unsigned.ipa`.
  It holds `Payload/OpenWhisprLocal.app` with `Frameworks/llama.framework`, `Frameworks/ggml_cpu_base.framework`,
  `Frameworks/ggml_cpu_dotprod.framework`, `Frameworks/ggml_cpu_i8mm.framework`, and the keyboard's set
  `Frameworks/llama_keyboard.framework` with `Frameworks/ggml_cpu_keyboard_{base,dotprod,i8mm}.framework`,
  `PlugIns/OpenWhisprLocalKeyboard.appex` and `PlugIns/OpenWhisprLocalActivity.appex`.
  - rcodesign ad hoc signs each bundle with its entitlements embedded (the App Group from
    `ios/Bundle/*.entitlements`). AltStore or SideStore reads them to register the App Group for the user's
    Apple ID when they sign on the phone.
- `ios/build.sh --device` signs for the test iPhone with iFizBox's ad hoc profile, and writes
  `ios/build/OpenWhisprLocal-device.ipa`. `ios/device_sign.py` writes the entitlements and sets `OWLTestBuild` in
  both Info.plists. The person's phone gets the unsigned IPA. See `docs/device-testing.md`.
- `ios/build.sh --compile` compiles and links only.
- `ios/build.sh --probe` says what is missing and exits 3.
- `ios/VERSION` holds major.minor (`0.1`). `build.sh` appends the commit count.
- `tools/check.sh` runs `tools/no-telemetry.sh` first. It fails when the app's source names an analytics, telemetry
  or crash-reporting SDK or host, or OpenWhispr's own servers.
- `ios/check.sh` (run by `tools/check.sh`) runs `python3 -I tests/bundle_check.py` first. That checks the
  Info.plists and entitlements in `ios/Bundle` against the spec: the keyboard-service extension point,
  `RequestsOpenAccess` true, the keyboard id as the app id plus `.keyboard`, and the App Group in both. Then it
  builds each `tests/*Tests.swift` on Linux with `Sources/Core` and `tests/Harness.swift`, each into its own
  program, and runs it. The tests run with HOME, XDG_CONFIG_HOME and TMPDIR in a folder under `/dev/shm` (memory)
  when there is one, else in the usual temporary folder, and it is removed afterwards, since the settings they write
  (UserDefaults) stalled on a busy disk. A test over its 300 s limit is stopped and named. A test of a file outside
  Core names it in a line of its own:
  `// sources: Sources/Keyboard/Some.swift` (paths from `ios/`, split by spaces). Without swiftc these are skipped
  with a note. Then it runs `build.sh --compile`. When `build.sh --probe` finds the toolchain missing, the compile
  is skipped with a note.

Layout:

- `Sources/App`: the app.
- `Sources/App/Look`: the look of Hex's iPhone app, for the app's screens. `SettingsComponents.swift` has the
  cards, rows, dividers, page scaffold, switches and segments, copied with changes from Hex (MIT, commit 609addc).
  `AppColors.swift` has our colours: Hex's in dark, and in light the text colours of Hex's light keyboard.
  `CardPieces.swift` has the pieces that go in and around a card: the filled button, the small button, small print, a
  problem, a progress line and an empty card.
- `Sources/Keyboard`: the dictation keyboard.
  - `KeyboardViewController.swift`: the keyboard's controller. It hosts the SwiftUI surface. Its letter keys come from
    the full keyboard's framework, and only when the person turns "Full keyboard" on (see "The full keyboard's
    framework" below).
  - `KeyboardInputView.swift`: the keyboard's root view, which adopts `UIInputViewAudioFeedback` so that iOS can play
    the full keyboard's key clicks (see "The full keyboard's framework" below). After Hex's file of the same name.
  - `KeyboardSurface.swift`: the keyboard's screen: the top row, the strip with the dots and the buttons, and the keys.
    Copied with changes from Hex (MIT, commit 00ff25e). `KeyboardSurface+ViewModel.swift` beside it is its model, after
    Hex's, over `DictationStateMachine`.
  - `HexTheme.swift`: Hex's colours and motion, copied from Hex, without its mark or its Live Activity badge.
  - `HexKeyGesture.swift` and `ReturnKeyStyle.swift`: from Hex's `FullKeyboard/`, unchanged below their headers. The
    first is the press and hold of Dictate; the second is the return key.
  - `TrackpadCursor.swift` and `TrackpadHaptics.swift`: Hex's (MIT, commit d4d2827), where the cursor goes and when it
    ticks. `build.sh` compiles them into both keyboards, so they are not in `hex-files.txt`.
    Ours in them, marked "Ours":
    - ticks that got lost: with a slow finger, or on a line the field shows only once the cursor is in it;
    - the stop at a line's edge: on the iPhone iOS says nil, not empty text, at the start or end of a line, so the stop
      never came; it comes now;
    - blank lines: iOS shows only the line break before one, or nothing, so the cursor stuck there.
  - `SpaceTrackpad.swift`: the dictation keyboard's space bar: tap, hold, move, cancel. After Hex's
    `FullKeyboardEngine+Trackpad.swift`, without its engine. `tests/SpaceTrackpadTests.swift` runs all three on Linux.
  - `SpaceTouches.swift`: the space bar's touches, straight from UIKit, because a SwiftUI drag does not report a finger
    that lies still.
  - `SpaceTrackpadFeedback.swift`: the haptics of both keyboards, silent without Full Access; a test build logs each one
    ("trackpad haptic: latch", category `trackpad`).
  - `AppGlyph.swift`: our icon as a one-colour glyph for the top row. It has no Hex logo.
  - `KeyboardLanguages.swift`: the languages the picker offers, and the recent and removed ones. After the idea of Hex's
    `DictationLanguageSwitch.swift`, rewritten. It holds no UIKit, so `tests/KeyboardLanguagesTests.swift` runs it on
    Linux.
  - `DictationRemote.swift`: the keyboard's side of a dictation. It asks the app to start and stop, follows what the
    app says, and hands over the text to insert.
  - `DictationStateMachine.swift`: what the keyboard shows: the state, its words and its buttons. It holds no UIKit,
    so `tests/KeyboardStateTests.swift` runs it on Linux.
  - `InsertionFormatter.swift`: how a dictation joins the text already in the field. It adds a space in front or behind
    when one is needed, and capitals as the field asks for them (sentences, words, all or none). It never makes a
    capital small. An address (URL or email field) gets the text as it is. Undo's raw words go through it too.
  - `DotScope.swift` and `DotScopeShader.metal`: Hex's dots, copied from Hex (MIT, commit 00ff25e) and kept nearly
    unchanged, so newer versions can be taken over. It is a simulation at 240 steps a second, drawn with Metal. There
    is no Metal compiler on Linux: `build.sh` puts the shader in the keyboard as source, and the phone compiles it with
    `makeLibrary(source:)`. A mistake in the shader shows only on the phone: the test app's log says "shader FAILED"
    and no dots show.
  - `DictationDots.swift`: the loudness the dots draw, and their log in test builds.
  - `KeyboardDictation.swift`: the keyboard's own recording. It starts and ends a take and says what became of it. It
    holds no UIKit or WebKit, so `tests/KeyboardDictationTests.swift` runs it on Linux.
  - `KeyboardTake.swift`: the wav of a running recording, written to the App Group as it comes.
  - `KeyboardTranscriber.swift`: Ribbon 1 in the keyboard's own process. It is loaded when the keyboard appears, and it
    transcribes the takes. Follows Hex's `KeyboardParakeet.swift`, rewritten.
  - `KeyboardAppleSpeech.swift`: Apple's speech recognition for a take that ends before Ribbon 1 is loaded, with the
    files for its language on the phone. It never downloads. Its call follows Hex's `ios/HEXKeyboard/KeyboardSpeech.swift`,
    with changes (`NOTICE`). Without its Speech part it holds nothing of Apple's, so `tests/KeyboardAppleSpeechTests.swift`
    runs it on Linux.
  - `KeyboardCleanup.swift`: Apple's Foundation Models in the keyboard, with the app's prompt and guards. It is the cleaner
    that `TextEditCleaner` falls back to when Text Edit 0.8B is not downloaded, does not fit, is set aside, or waits too
    long for Ribbon 1's load. Follows upstream OpenWhispr's `KeyboardAppleCleanupRunner.swift` (MIT, commit 2de8469), with
    changes (`NOTICE`). Without its model part it holds nothing of Apple's, so `tests/KeyboardCleanupTests.swift` runs
    it on Linux.
  - `TextEditCleaner.swift`: Polished in the keyboard by Text Edit 0.8B where it is usable (downloaded, fits this iPhone's
    keyboard limit, not set aside), else by `KeyboardCleanup`. Whatever goes wrong, the raw text comes
    back with a note that says why. It holds no llama.cpp, so `tests/KeyboardCleanupTests.swift` runs it on Linux.
  - `KeyboardTextEdit.swift`: Text Edit 0.8B in the keyboard's own process, in `llama_keyboard.framework` (no Metal). It is
    loaded only once the take's words are there, after Ribbon 1 and Metal let go of their memory (`makeRoom` waits up to
    3 s for the room), and freed after each take. Its cleanups are counted by its own `RibbonKillGuard` (`.cleanup`).
    `MemoryPeak.swift` runs beside it in a test build.
  - `KeyboardPrompt.swift`: the prompt for Apple's model in the keyboard: a short system prompt and 31 solved examples,
    given as earlier turns of the session (Transcript). Corrections and "nothing goes" texts are mixed. The person's own
    prompt does not use it.
  - `LostWords.swift`: compares the raw text and the reply word by word, and puts back words the model left out where
    nothing was said for them (a cue as emphasis, "instead of ...", "..., then ...", an opening "No ..." or "Sorry ...",
    a lost last sentence, a whole sentence). Not used with the person's own prompt, nor when the reply has line breaks. Checked on Linux.
  - `RibbonKillGuard.swift`: the record of loads, transcriptions and Text Edit cleanups that ended the keyboard, and the
    memory budget for Ribbon 1 there. A cleanup is counted apart, so that only Text Edit is set aside by it. Copied with
    changes from Hex (MIT, commit 0b15838).
  - `KeyboardWebCapture.swift`: the hidden web view that records with `getUserMedia`. Copied with changes from Hex
    (MIT, commit 0b15838). It only records.
  - `HeardLoudness.swift`: the loudness at any moment, from the app's messages. It holds no UIKit, so
    `tests/HeardLoudnessTests.swift` runs it on Linux.
  - `HostFinder.swift`: finds out which app the keyboard is in, for the way back.
  - `HostMemory.swift`: the apps the keyboards have been in, by process ID.
  - `HostArbiter.c`: switches UIKit's keyboard arbiter on while the keyboard is loaded.
    `build.sh` compiles it with clang.
  - `MemoryPeak.swift`: the most memory the keyboard has used since its process started, looked at every 20 ms. A test
    build logs each new peak of 2 MB or more as `memory peak N MB` in the speech category. Nothing else.
- `Sources/FullKeyboard`: our files for the full keyboard's framework, beside Hex's. `FullKeyboardView+Swipe.swift`
  switches swipe typing on and off (see "The full keyboard's framework" below). `FullKeyboardView+Emoji.swift` is the
  emoji panel, after Hex's file of the same name (see "Emoji" there). `FullKeyboardView+Languages.swift` switches the
  keys to the language in use (see "Languages" there), and `KeysLanguages.swift` holds no UIKit and says which
  languages there are.
- `Sources/LiveActivity`: the Live Activity of a meeting. Its top files are compiled into the app and the extension,
  and `Widget/` only into the extension.
- `Sources/Shared`: compiled into both targets. `TestInput.swift` plays a test wav in place of the microphone, in
  test builds only. `AppleModel.swift` asks whether Apple's model is on, for the app and the keyboard alike, and gives
  `AppSettings.polishedCleanup`, the person's pick of "With the app closed".
- `Sources/Core`: compiled into both targets. It is the shared core, tested on Linux. It imports only Foundation,
  with no UIKit or SwiftUI.
  - `AppSettings.swift`: the settings the app and keyboard share, kept in the App Group's defaults.
  - `CleanupGuards.swift`: refuses a cleanup reply that is empty, doubled, far longer or far shorter than what was
    said, and strips reasoning blocks.
  - `CleanupModel.swift`: the OpenWhispr Text Edit models, with their URLs, sizes, sha256s and memory needs. 0.8B is
    recommended on every iPhone, because the dictation keyboard can run only it (`TextEditInKeyboard`).
  - `CleanupPrompt.swift`: the cleanup request for the phone and for a server, and the parts a long transcript is
    cut into.
  - `CleanupPromptDefault.swift`: upstream's default cleanup prompt, word for word.
  - `DarwinNotifier.swift`: Darwin notifications between the app and the keyboard.
  - `Deadline.swift`: `withDeadline`, which gives up on work after a set time.
  - `DictationAudio.swift`: the 16 kHz samples of a dictation, and their WAV bytes for a server.
  - `DictationLanguage.swift`: the languages from upstream's registry, and the line each adds to the prompt.
  - `DictationPipeline.swift`: one dictation from audio to inserted text, falling back to the raw transcript.
  - `IPC.swift`: the messages between the keyboard and the app.
  - `KeyboardOutcomeNote.swift`: what became of the newest Polished take that the keyboard recorded itself, cleaned up in
    the keyboard or by the app (`owl.keyboard.outcome` in the App Group), for the setup's try-it step. It never holds the text.
  - `PendingResult.swift`: the dictations kept until the keyboard confirms inserting them, one file each.
  - `PolishedCleanup.swift`: where a Polished take that the keyboard recorded with the app closed is cleaned up, in the
    keyboard (Text Edit 0.8B where it is downloaded and fits, else Apple's model) or in the app (Text Edit). `standard`
    says which until the person picks. It also holds `TextEditInKeyboard`: the model, the memory it takes and the limit it needs.
  - `ReadyUntil.swift`: until when the app is ready for "Stay ready for", in the App Group (`owl.ready_until_ms`).
  - `RemoteClient.swift`: the client for an OpenAI-compatible cleanup or transcription server.
  - `SessionLink.swift`: the link the keyboard opens when no session is live. Only the app, in front, may turn the
    microphone on, so the first dictation of a session goes through it.
  - `SpeechGate.swift`: decides before transcription whether a recording is dropped, holds no speech, or is
    transcribed, and cuts its long pauses.
  - `SummaryModel.swift`: the on-device models for meeting summaries (Summary model): Qwen 3.5 0.8B, 2B and 4B
    instruct GGUFs from unsloth. Recommended: 2B from 7.2 GiB, else 0.8B (not the cleanup recommendation).
  - `TextChunks.swift`: cuts a transcript at sentence ends, and joins the cleaned parts again.
- `Bundle`: Info.plists with `@VERSION@`, `@BUILD@` and `@MIN@` placeholders, and entitlements with `@APP_GROUP@`.
- `patches`, `tests`.
- `icon`: `icon.svg` is the source of the app's icon, `AppIcon1024.png` a large copy. `AppIcon60x60@2x.png` (120 px)
  and `AppIcon60x60@3x.png` (180 px) are rendered from it. `build.sh` copies them into the app, and `CFBundleIcons`
  in `Bundle/App-Info.plist` names them. After changing the svg, render both again: `rsvg-convert -w 120 -h 120
  icon.svg`, then ImageMagick `-alpha off` (icons with no transparency), same with 180.

## Settings and model downloads

The settings and the model downloads are in `Sources/App/Settings`.

- `SettingsRow`: the row on the home screen that opens Settings. It starts `ModelDownloads.shared` at launch, which
  picks up downloads iOS kept going.
- `SettingsView`: one page of cards. The first card has Keyboard (setup), Full keyboard and Models. Then "Dictation"
  (Language, Mode Raw/Polished, Clean up while I talk, Word list), "Microphone" (Stop listening after, Go back by
  itself), "Cleanup" (With the app closed, Stay ready for, Cleanup prompt, Free memory after), "Your own servers"
  (Cleanup server, Transcription server), and a last card with Go through setup again and About. "With the app closed"
  picks "In the keyboard" (the default) or "Open the app", and is shown on iOS 26 and later only. "Stay ready for" is
  shown under it only with "Open the app" (below).
- `LanguageView`, `WordListView` and `PromptView`: the pages behind Language, Word list and Cleanup prompt, each in a
  file of its own. A word is removed with the x beside it.
- `SettingsRows.swift`: the rows that only Settings needs, beside those in `../Look`: a link with its value, a menu, an
  action, small print, a numbered step, and the small round-ended button.
- `ModelsView`: each model with its status and its Download, Pause, Resume, Use and Delete buttons. Each
  cleanup model also has a note on how it compares (`journal/2026-12-27-F28-which-cleanup-model`).
- `AppleSpeechRow`: the row under Ribbon 1, "Apple's speech files": whether Apple's files for the dictation language
  are on the iPhone, and a Download button that gets them on a tap. The line under it says the keyboard uses them while
  Ribbon 1 gets ready. Hidden before iOS 26, where the iPhone has no SpeechTranscriber (nor has the Simulator), and for
  languages Apple does not support. "There" means `SpeechTranscriber.installedLocales` through `KeyboardAppleSpeech.locale(for:)`,
  the question the keyboard asks (that file is compiled into the app as well, by `build.sh`), not
  `AssetInventory.status`. The download goes on when the page is left, not guaranteed when the app is closed. iOS lets
  an app hold only some languages, so one of the others is released when the limit is reached.
- `ServerView` and `ServerTest`: a server's address, key and model name, and a Test button. `ServerTest` sends a small
  real request, so a wrong key shows here and not in the middle of a dictation.
- `KeyboardSetupView`: how far the person is with adding the Dictation keyboard.
- `AboutView`: shows NOTICE and Apache-2.0.txt, the credits (Hex), and that the app is not affiliated with OpenWhispr.
  `build.sh` copies both into the app.
- `ModelItem`: what can be downloaded: Ribbon 1, the cleanup models, the Summary models and Speaker labels (about 21 MB,
  21 files from FluidInference/speaker-diarization-coreml, in `Models/speaker-diarization/`). Each file has its URL,
  size and sha256 pinned. Ribbon 1 brings the Silero voice detector on the same tap.
- `PartStore`: the unfinished download on disk, in `Models/.partial/<id>/`. Files come in 16 MB parts, joined in
  order as they land. The disk is the whole state. A pause or a failure leaves a file `stopped` in that folder.
  Without it, an unfinished download goes on by itself at the next launch. iOS cancels all the app's downloads when
  it closes the app because one of its switches changed in Settings (the microphone, Full Access). When the person
  closes the app in the app switcher, a download closed there went on by itself at the next launch (tested in the Simulator, T16).
- `ModelDownloads`: a background URLSession. While the app is open it runs 4 parts at a time. When the app goes to
  the background, all its parts are handed to iOS, because a suspended app cannot start the next one. On a pause iOS
  holds the parts under way (`suspend`), also over a restart. If it drops one, Resume fetches that part again. Each
  file is checked against its sha256 before it goes in place. At launch iOS lists the parts that came in while the
  app was closed as `.completed`, and hands them over just after. They count as under way until then. Otherwise
  they would be fetched twice.

## Recent

The Recent list shows the dictations the keyboard never confirmed inserting, once they are over 30 s old
(`PendingResultStore.recent` in `Sources/Core/PendingResult.swift`). It is not a history of all dictations. Above them
it lists the kept recordings, the ones that gave no text (below, in "The dictation session").

- `RecentRow`: the row on the home screen, always there, with the count when there are any. A new home screen must keep it.
- `RecentCard`, in `RecentView.swift`: one card for each dictation or recording, with its time. At the largest text sizes
  its two buttons go one below the other. The cards are built from the pieces in `Sources/App/Look` (`CardPieces.swift`).
- `KeptRecordingsSection.swift`: the kept recordings, each a `RecentCard` with its time and length, Try again and Delete. Try again
  turns the recording into text, which then shows below; it is never inserted by itself. Delete asks first.
- `RecentView`: each dictation as a `RecentCard`, with its text, the raw transcript ("As it was heard") when it differs, Copy, and Delete. Delete asks first and calls `PendingResultStore.confirm`. An empty state when there is none. It reads the store again every 2 s while on screen, because the keyboard changes it too.
- `RecentFixture.swift`: `-testRecent NAME` (a launch argument, test builds only), for pictures: `empty`, `dictations`, `recordings` or `working`.
- `RecentDictations.swift`: what is listed, with no iOS calls, so `tests/RecentTests.swift` runs it on Linux. It leaves out the dictation being cleaned up now, whose id it reads from the session's last `SessionState` message. An entry with an empty text shows and copies its raw transcript.

## The home screen

`Sources/App/Home/HomeView.swift` is the first screen. The entry point is still `Sources/App/SpikeApp.swift` (`@main`);
only its name is old. Its header, status and link cards follow Hex's `ios/HEXMobile/ContentView.swift`, with changes,
and its look comes from `Sources/App/Look`. From the top:

- Header: our glyph, "OpenWhispr Local", and the status at the right: Not set up, Ready, Microphone on, Listening,
  Writing, a meeting's running time, or Paused (`HomeState.status`).
- Finish setting up: "Continue setup" until the first-run setup is done, then a row for each thing that is missing, and
  nothing when all is set up. Add the keyboard, or finish it (Full Access not yet seen), download Ribbon 1, or download
  a cleanup model when Polished is on and there is no cleanup server. Each row opens `KeyboardSetupView` or
  `ModelsView`, and a download's row shows its progress.
- The microphone: one row with what it is doing (off, ready, listening, writing the text, or a meeting being recorded),
  and a note under it.
- A card with Meetings and Recent (`RecentRow`), and a card with Settings (`SettingsRow`) and Debug.
- How to dictate, in 3 steps.

At the largest text sizes the icons go, so that no word breaks.

`HomeState.swift` says what the screen shows, from facts alone. `HomePrompt.swift` says which prompts are
missing. Neither makes an iOS call, so `tests/HomeTests.swift` runs them on Linux.

`TestPage.swift` is the test page for `tools/device-test.sh`. It takes the place of everything above the link cards, and
hides How to dictate, only in a test build started with `-testPage`: the field `tryField`, the App Group the app found,
and when the keyboard last opened. Without `-testPage` a test build shows the home screen as the person sees it.

`HomeFixture.swift` is `-testHome NAME` (test builds only): the home screen in one state, for pictures: nothing,
downloading, ready, failed, microphone-on, recording, writing, meeting or meeting-paused. It also skips the first-run
setup. `docs/device-testing.md`, section 5, has the simulator command.

`TestMemory.swift` is the test launch argument `-testFreeMemory MB` (test builds only). It fills the app's memory until iOS
allows only that much more (`docs/device-testing.md`, section 5).

The app has one log: `Documents/app-log.txt` (`AppLog`). The Debug screen shows it, and the Files app can read the file.

## The first-run setup

`Sources/App/Onboarding` is the setup ("Setup" in `GLOSSARY.md`): four steps, one full screen each. Its look is Hex's,
with changes, and its parts come from `Sources/App/Look`.

- `SetupStep.swift`: which step is next (`SetupStep.next`) and the try-it logic (`TryItStage`). They are tested on
  Linux in `tests/OnboardingTests.swift`.
- `SetupDownload.swift`: both downloads as one, with their sizes and progress.
- `Setup.swift`: what is on the screen, and when the setup is done or left ("Set up later").
- `SetupView.swift` and `TryItStep.swift`: the pages.
- `SetupPieces.swift`: the parts of the pages, from Hex's `ios/HEXMobile/OnboardingPieces.swift` (`NOTICE`).
- `SetupFixture.swift` is `-testSetup NAME` (test builds only): one step in one state, for pictures.
  `docs/device-testing.md`, section 5, has the list.

In the try-it step, a dictation the keyboard makes without the app is not sent to the app, which sees only the kept
recording (`KeptRecordings`, `waitsForKeyboard`). So the step polls for that recording. Before it inserts the text of a
Polished take that it cleaned up, the keyboard notes what became of it in the App Group (`KeyboardOutcomeNote`), since
the text alone does not say. The app writes that note too, for a take it cleaned up with Text Edit. A cleanup that failed or timed out, or one while iOS is still getting Apple's model, does not end the setup: the step offers "Try once
more". No Apple Intelligence, or a language Apple's model does not support, does end it, since trying again would not
help.

## The dictation session

The test app runs the dictation session (F2). It answers the dictation keyboard: it records in the background,
transcribes with Ribbon 1, cleans up with OpenWhispr Text Edit, and hands the text back. The code is in
`ios/Sources/App/Session/`. The link and the state it reads are in `Sources/Core/SessionLink.swift` and
`SessionPolicy.swift`.

- `SessionController.swift`: the session. It answers the start and stop messages, runs each recording through the
  speech gate and the pipeline, and ends the session when it is idle. It holds no iOS calls, so the Linux tests run it.
  It also ends work that hangs (`endWorkThatHangs`, the once-a-second tick).
- `Sources/Core/SpeechLimits.swift`: how long each step of a dictation may take (below).
- `Sources/Core/KeptRecordings.swift`: the recordings that gave no text, in `Recordings/` in the App Group folder, excluded
  from backup (below).
- `LiveChunks.swift`: "Clean up while I talk" (below): the stretches of speech worked on during the recording, and what
  is left after Done.
- `DictationSession.swift`: the app's one session, with the real microphone and models. It is made at launch, and it
  runs the heartbeat timer while a session is on.
- `ReturnToHost.swift`: sends the person back to the app they were dictating in (below).
- `ReturnTarget.swift`: the apps it can go back to, with the link that opens each (`HostAppCatalog`).
- `HostAppObserver.swift`: the second way to learn the app, from UIKit in this app.
- `SwipeBackView.swift`: the Swipe screen.
- `SwipeBackPicture.swift`: the drawn iPhone on the Swipe screen, on a 4 s loop, still with Reduce Motion.
- `Microphone.swift`: the microphone. It is on from `open` to `close`, which keeps the app alive in the background, and
  keeps sound only from `begin` to `finish`. A test build with the test input option plays a wav instead.
- `WarmMic.swift`: where the microphone is during an interruption: here, away, or back. The session reads it to start again
  by itself.
- `StayReady.swift`: the logic of "Stay ready for": when the silence runs, ends and starts again (tested on Linux by
  `ios/tests/StayReadyTests.swift`).
- `SilentSound.swift`: the silent player that keeps the app running for "Stay ready for" (audio background mode, mixed
  with other sound).
- `RibbonLoader.swift`: loads Ribbon 1 from the files on the phone, for the app and the dictation keyboard.
- `RibbonTranscriber.swift`: Ribbon 1 through FluidAudio, and the Silero voice detector for the speech gate. Both load only
  from files on the phone. Ribbon 1 loads when a session opens, and the voice detector beside it, also when
  a transcription server is set, since the speech gate needs it. Ribbon 1 loads again after a memory warning has
  dropped it. A long recording is transcribed one stretch at a time.
- `RibbonReadiness.swift`: gets Ribbon 1 ready. It loads Ribbon 1 once as soon as its download is checked, or at
  the next opening of the app when that did not get done, then lets it go. A dictation started meanwhile waits for
  the same load. Settings > Models shows "Getting ready…". `isReady` and `isGettingReady` are published, for the
  onboarding to use.
- `RibbonFirstLoad.swift`: the note, in the app's Caches, that Ribbon 1's slow first load has been done. It
  counts for one download, one iOS version and one build of the app. Tested on Linux.
- `RibbonFiles.swift`: checks Ribbon 1's files before it loads (`RibbonFiles.missing`). A missing file removes the
  `.unpacked` mark, so Settings > Models offers the download again.
- `ModelResidency.swift`: when the cleanup model and Ribbon 1 leave memory, and when they may load again (below).
- `LlamaCleaner.swift`: runs the Text Edit models on the CPU, one job at a time. It also has `LlamaBackend`, which opens
  the best llama.cpp CPU build for the phone's chip.
- `LlamaEngine.swift`: one model loaded in llama.cpp, with its context. It keeps the start of the prompt, and guesses
  the next words of the reply from the transcript.
- `Guesser.swift`: the guesses for `LlamaEngine`: the transcript's next words, checked in one step. A short match only counts near the expected place, so common pairs don't take it away in a long transcript.
- `MemoryBudget.swift`: whether a cleanup model fits beside Ribbon 1, and whether Ribbon 1 may load early.
- `ModelFiles.swift`: where the models are.
- `AppLog.swift`: the log, on the Debug screen and in `Documents/app-log.txt`.
- `DebugView.swift`: the Debug screen. It shows the session's state, with Start and End session buttons, the last
  dictations' times, and the log.
- `DictationTimings.swift`: how long each step of a dictation took.

Core ML fits Ribbon 1 to the phone's chip at its first load, which takes about 11 s on the iPhone 15 Pro; later
loads take under 0.5 s. The early load stays within `MemoryBudget`: with too little memory, or within 60 s of a
memory warning, it is not loaded then, and the next opening of the app tries again. A warning during that load lets
the load end, then drops the model.

The flow of one dictation:

1. The dictation keyboard sends `StartDictation`. If `SessionHeartbeat.route` says the app has no session, it then
   opens `SessionLink.url` (`openwhisprlocal://dictate`).
2. The app opens the microphone, and the session is ready. A link alone records nothing: only a fresh start message
   from the keyboard begins a recording.
3. The microphone records. `StopDictation` ends the recording. A recording also stops by itself after 5 minutes. A stop
   with `isDiscarded` (Discard) throws the recording away: it is not transcribed, and it is not kept in Recent. A stop
   with `isCancelled` (Cancel, while processing) is covered under Cancel, below.
4. The speech gate drops a recording that holds no speech, and cuts its long pauses. Then Ribbon 1 transcribes it.
5. The text pass applies the fixed rules to the transcript. Raw inserts that text. Polished runs cleanup with the Text
   Edit model. When cleanup fails, it inserts that same text.
6. The result goes through `PendingResultStore` (`PendingResult.swift`). It stays on disk until the dictation keyboard
   confirms it inserted the text.
7. The session ends after the idle timeout (`AppSettings.idleTimeout`, 5 minutes by default), or with End session on
   the Debug screen.

Each step has a limit (`SpeechLimits.swift`), so a model that hangs in Core ML cannot keep the keyboard waiting. The
voice detector gets 10 s plus a tenth of the recording; then the speech gate goes by loudness. Ribbon 1 gets 20 s plus
half the recording, and 60 s more when it is not loaded yet. A model that does not return is let go of
(`LocalTranscriber.giveUp`, `RibbonTranscriber.giveUp`), and the next dictation loads a fresh one. The next session waits
at most 5 s for the last one's models to be dropped. A cancelled Ribbon 1 transcription that has not returned 5 s
after it began (30 s when it was not loaded yet) is let go of too. The next dictation records at once, and its
transcription waits for that, so that it does not hang with it. The voice
detector is let go of at once when a dictation is cancelled. Behind all of them, a whole dictation ends at 240 s plus 3
times the recording's length (`SessionController.endWorkThatHangs`), and inserts the raw transcript if there is one.

When a recording gives no text (a limit reached, or transcription failed), it is kept: a wav and a json in `Recordings/`
(`KeptRecordings.swift`). The keyboard then says "Turning speech into text took too long. The recording is in Recent."
(or the failure, with the same ending), and Recent lists it with Try again and Delete. A discarded recording is never
kept. Try again gives the recording another go; its text goes to Recent, dated when it was said, so it is never inserted
by itself. The recording is deleted once its text is saved.

A transcription that takes over 4 s (`SessionController.saveAfter`) already has its recording written to `Recordings/`,
before it has text. So the recording survives the app being closed while it waits. When "Clean up while I talk" already
had the whole transcript, and the run of the whole recording then fails, that transcript is inserted.

With "Clean up while I talk" on (Settings > Dictation, `AppSettings.cleansWhileTalking`, off by default), each stretch
of speech that ends in a pause goes through the speech gate and the pipeline during the recording. A stretch is at least
8 s long, and it is cut in the middle of a pause: 0.5 s of quiet, or 0.3 s from 12 s on, found by loudness.
With no clear pause it is never cut. After Done only the last stretch is left. The texts are joined in order and
delivered once. The whole recording is kept. When no pause was found, a stretch fails or gives no words, or the rest
is late (5 to 15 s after Done, by how fast the earlier stretches were), the whole recording is run as when the setting
is off. Discard stops the work; a memory warning while recording stops it, and the whole is run after Done. It applies
only when the dictation uses none of the person's own servers. The timings line in the log ends with how it went
("clean up while talking: ..."), see `DictationTimings.swift`. On an iPhone 15 Pro the text came about 1 s after Done
with it on, at any length; with it off it took 2, 6.5 and 26 s for 15, 60 and 160 s of speech.

An interruption (a call, Siri, a ringing timer, a restart of iOS's audio service) ends the recording and delivers its
text, then the session goes off. When iOS says the interruption is over, the app is opened, or the audio service
restarts, the session starts again by itself, within the idle time: up to 3 tries, 1 s apart. If iOS refuses, no error
is shown.

The models are looked for only in `Models/` in the App Group container, or in Application Support when there is no
App Group (`ModelFiles.swift`). A model that is missing or incomplete is not used. They are excluded from backup.

Models leave memory when they are idle or after a memory warning (`ModelResidency.swift`). When there is no dictation,
the cleanup model is dropped after `AppSettings.cleanupIdleTimeout` (2, 5 or 15 minutes, 5 by default; Settings >
Cleanup > "Free memory after"), and it loads again when the next recording starts. Ending the session still drops
everything, so with the default 5 minute session timeout the setting only shows for 2 minutes or for longer sessions.
On a memory warning, a dictation being transcribed or cleaned up finishes with its model; then the cleanup model is
dropped and steps down one size for the session. Otherwise (idle or still recording) it is dropped at once. Ribbon 1
is likewise kept until its running transcription ends, else dropped at once. For 60 s after a warning
(`ModelResidency.coolDown`), the size that was dropped and the larger ones do not load; a smaller one may, and with
none, Polished inserts the raw text. Ribbon 1 is not loaded ahead of use in that time. A dictation or meeting that
needs Ribbon 1 always loads it, so no dictation is lost. Chips before the A14 (iPhone 11 and older) run Ribbon 1 on
the CPU only (`RibbonUnits`). A memory warning also stops the Summary model during a
meeting summary, see Meeting mode, below.

The Debug screen and `Documents/app-log.txt` show times and steps, never the dictated text.

## The dictation keyboard

The dictation keyboard is a remote control for the app, except where it records itself (see "Recording in the keyboard"
below). It starts and stops a dictation in the app, and it inserts the text the app sends back. From the top:

- the top row, 40 pt: the app's glyph (tap it to open the app), then the status (Starting…, a red dot with the running
  time once the microphone is heard, or a message of up to two small lines), and at the right the language and the mode,
  as grey words with a chevron. A tap on one shows a tray of chips in the same row: Raw or Polished, or the languages
  (Auto-detect, then up to five: the one set, the recent ones and the iPhone's own, and More languages… for the rest).
  Undo is in this row for 10 s after a changed insertion;
- the strip: a 44 pt capsule with the dots and the large button (see the states below). Dictate is 104 pt wide, and the
  whole strip takes its tap. Done is there from the tap on; the X (Discard) only once the app records, and the same X
  is Cancel, in the same place at 44 pt, while the app processes;
- the keys, 42 pt: Comma, Period, Question mark, Exclamation mark, Apostrophe, Quotation mark, Space, Delete and Return,
  and the globe key when iOS asks for one. @ and # show where there is room, and narrow iPhones show fewer marks.
  Space held still is a trackpad for the cursor. Return is blue for Send, Go, Search and the like, as Apple's.

Ribbon 1 knows only some languages. The other languages show in the language picker only when a transcription server
is set, or when one is the language set now.

iOS makes a new keyboard after each trip to the app. So the keyboard reads which dictation is running from the app's
`SessionState` when it appears. It does not rely on what it held before.

Every text is inserted once. The keyboard keeps the IDs of the texts it has inserted in the shared list
`owl.keyboard.inserted`. Only the keyboard on screen inserts, and it inserts nothing older than 30 s.

The strip shows one state at a time, and the top row's status follows the same state. The large button is as wide as
what it says (Dictate 104 pt, Retry 88 pt, Open Settings 144 pt), and the dots have the rest of the strip. Changes are
springs of 0.28 s with fades. With Reduce Motion they are fades only.

| State | When | Large button | Top row, and beside it |
|---|---|---|---|
| Ready | Nothing else applies. | Dictate | none |
| Starting… | From the tap until the first levels arrive from the app. Not merely when the app says it records. | Done, from the tap on. A tap on it before the app records takes the request back; after that, what was said is still inserted. | "Starting…"; the X once the app records |
| Listening… | The microphone is really recording. A haptic tap comes. | Done | a red dot with the running time; the X (Discard) |
| Processing… | From the stop until the text is ready, counted over transcribing and cleaning. | none; the dots, and the round X as Cancel | after 3 s, "Taking longer than usual…" |
| Undo | For 10 s after a text is inserted that differs from what was heard. | Dictate | the Undo pill |
| Microphone not allowed | The app's message. | Open Settings | the message, with a red dot |
| Microphone busy | Another app has the microphone, or it gave no sound. | Retry | the message, with a red dot |
| No Full Access | The keyboard cannot dictate without it. | Open Settings | the message, with an orange dot |
| Other errors | A hint for 4 s, then the state goes back. | Dictate | the hint |

Starting… and the running time are in the top row. VoiceOver also reads Starting… or Listening… as the Done button's
value, and announces Processing…. On iOS 27, `accessibilityHidden` on a single button or text does not keep VoiceOver
off it, so a control that does not show is taken out of the view instead.

The dots are Hex's. At rest they are Hex's dots standing still, drawn on the CPU by a UIKit view
(`KeyboardRestingDotBar`), with no Metal, so an idle keyboard uses no GPU. Hex's live dots (`DotScopeView`, drawn with Metal) run only during a dictation, and only on a
keyboard that is on screen. They lie across the strip, 44 pt high, in 11 rows, under the buttons, and fade out before
they reach the buttons. When a button changes width, the dots glide to the new edge by themselves. Starting… keeps them
dim until sound comes in, so the microphone never looks on too early. Listening… has two traces that follow the voice.
Processing… has a cooler light running through the dots. The colours are Hex's own: warm white on dark, brown-grey on
light, cooler while processing. The keyboard sets no look of its own: iOS gives it, since a look set there stayed when the
iPhone turned dark with the keyboard open.

The app sends `AudioLevels` ten times a second, with the two or three new levels: the average power over 0.05 s each, in
decibels as Hex feeds its dots, with 0 the loudest. The keyboard gives them out one after the other, so the dots see every
syllable. Silence is -62. After 0.4 s without a message the keyboard counts it as quiet. The dots level themselves to the room
and to the voice, so the traces swell and fall with the loudness.

With Reduce Motion the traces do not travel along, and a change only fades. The loudness still moves them.

A test app logs in subsystem OpenWhisprLocal, category dots: "heard … dB, … ms after it was sent" for each batch of
levels, and when each phase ends, "<phase> ends: shader ready, N frames, …, memory … MB, free … MB" (or "shader FAILED"
in place of "shader ready"). The finished app logs nothing.

During a dictation the language and mode pickers look the same but take no taps. VoiceOver says they are dimmed.

Discard ends the recording and throws it away. It is not transcribed, and nothing of it is kept, not in Recent either.
Its ID goes in `owl.keyboard.inserted`, so a text that comes all the same is dropped.

Cancel is for a dictation that is being processed, and throws nothing away. A tap returns the keyboard to rest at once, also when the
app hangs or does not answer. The app stops or abandons the work (`StopDictation.isCancelled`,
`SessionController.endCancelledWork`), and the next dictation can start straight away. The text of that dictation is
never inserted: `DictationRemote.cancel` puts its ID in `owl.keyboard.inserted`, and in `owl.keyboard.cancelled`, so a
text that comes late is left in Recent instead of deleted. Nothing said is lost: the words already heard (the raw
transcript, tidied by the text pass) go to Recent, and when there are no words yet, the recording is kept in Recent
with Try again. When the keyboard records by itself, Cancel after Done stops waiting for the last samples and keeps
the recording in Recent.

Undo puts back the exact raw transcript, and only while the text before the cursor still ends with what was inserted. When iOS gives only a part of
that text, the part must be at least 20 characters.
Typing on the keyboard, Delete or a new dictation ends it.

Without Full Access the large button is Open Settings, and the keyboard does not dictate.

Open Settings opens `App-prefs:<the app's bundle ID>`, the app's own page in Settings, with the Microphone and Keyboards
rows. It works without Full Access too. iOS's own `openSettingsURLString`, called from a keyboard, stops at the Apps
list (seen on iOS 27), so it is only the second try. A hint is the last. `App-prefs:` is not a documented link.

The message that the microphone is not allowed is kept in the App Group: a keyboard that appears within 30 s of the app
saying it shows it again, until the person taps Open Settings or Dictate. Someone who allows the microphone another way
within those 30 s still sees it, and Open Settings clears it. Other errors are said once,
except when the app was just being opened over the keyboard: then the next keyboard says them again. When the message
with the error got lost, the keyboard reads it as soon as it sees the session is ready (`DictationRemote.follow`).

When it opens, it stamps the time in the App Group defaults. The test page shows that time, and the device test checks
it (`docs/device-testing.md`, section 1).

### Recording in the keyboard

Dictate opens the app, instead of the keyboard recording, only when:
- before iOS 26, without Full Access, or with the microphone not allowed;
- Polished with the person's own cleanup server;
- under 32 MB free;
- the microphone does not open within 3 s, or fails;
- neither Ribbon 1 nor Apple's speech files can do the take. A Ribbon 1 problem alone (not downloaded, an older chip
  than A14, did not load or hung, set aside by the kill guard, no room) does not open it while Apple's speech files for
  the language are on the iPhone: Apple's speech recognition does the takes then.

Otherwise, on iOS 26 and later, the keyboard records by itself with the app closed. A hidden web view with
`getUserMedia` records (Hex's method). The sound goes to the App Group as it comes, among the kept recordings, so it is
in Recent whatever happens. A lost microphone (muted, track ended, audio context not running, or 2 s without samples)
ends the take, and what was said until then is transcribed and inserted at once. Hiding the keyboard ends it too. The next
keyboard transcribes it: within 30 s of the take's end the text is inserted; later, up to 24 h, it goes to Recent, since
the field may be another one; after 24 h the recording just stays in Recent.

If the microphone does not open within 3 s, or fails, the app is opened as before. A live session still records in
the app. A take lasts 5 min at most; one under 0.3 s is dropped. Discard deletes it. Cancel after Done, also while
Ribbon 1 is at work, inserts nothing and keeps the take in Recent. The take is deleted once its text is in the field. If
transcribing fails, it stays in Recent to try again, and the keyboard says so.

Ribbon 1 turns a take into text inside the keyboard, with the app closed. The keyboard links FluidAudio, and for Text
Edit 0.8B a llama.cpp without Metal (`llama_keyboard.framework`). The speech gate is the app's, with the voice detector.

In Polished, the keyboard cleans the text up with Text Edit 0.8B where it is downloaded and fits this iPhone's keyboard
limit (`TextEditInKeyboard`, `TextEditCleaner.swift`). Otherwise it uses Apple's on-device model (Foundation Models, Apple
Intelligence). Apple's model gets a prompt made for it (`KeyboardPrompt.swift`), or the person's own prompt alone, with no examples.
The language line and the word list are added to either, at temperature 0. `LostWords.swift` then puts back words the
model dropped, except with the person's own prompt or when the reply has line breaks. The text pass goes first. A long take is cut into parts of at most 150 words: of 600 words
Apple's model left out a fifth. A 460-word take needs about 15 s. The model is warmed with the system prompt and the examples when the take starts, and that session answers the first
part. The replies pass the app's cleanup guards, and the guardrails are Apple's `permissiveContentTransformations`,
meant for changing a given text. If cleanup fails, reaches a time limit (`CleanupPrompt.timeout`, 12 s or more), Apple
Intelligence is not available, or the language is one Apple's model does not support, the raw text after the text pass
is inserted, with a hint that says why (`DictationNote`: `noAppleIntelligence`, `appleModelNotReady`, `languageNotCleanedUp`). Cancel, or
hiding the keyboard while it is being cleaned up, stops the cleanup: Cancel leaves the take in Recent, and after a hide
the next keyboard cleans it again. In a test build the keyboard also logs how long each part's cleanup took (characters,
never the text).

Text Edit runs in the keyboard's own process (`KeyboardTextEdit.swift`), in a llama.cpp without Metal. Its model is
loaded only once the take's words are there, and freed after each take. Before the load, Ribbon 1 and Metal let go of
their memory, and the load waits up to 3 s for the room they give back; the context waits for more. While Text Edit
works, the dots are drawn without Metal. The raw text is written to the kept recording (`heard`, and `isCleaning`) before
the cleanup starts. If the keyboard is hidden during the cleanup, the next keyboard cleans the take again, without
transcribing it again. If iOS kills the keyboard during the cleanup, the next keyboard inserts the raw text (within 30 s
of the take's end; later the take goes to Recent). Raw text is also inserted, with a note, when there is too little free
memory ("Not enough free memory to clean up") or the take does not fit the context of 1024 tokens with its cleaned copy,
roughly over 2 minutes of speech ("Too long to clean up in the keyboard"). Text Edit is set aside for a day after two
keyboards in a row end in its cleanup. Apple's model then
cleans the take, or the app opens where there is none and the person has not picked. While Ribbon 1 loads, a take waits
1 s for Text Edit where Apple's model can do it instead, else 30 s. A memory warning stops Text Edit only below 16 MB free. Text Edit is used only when the keyboard's memory limit is high enough, which the keyboard notes in
the App Group (`owl.keyboard.memoryLimit`).

With "Open the app" under Settings > Cleanup > "With the app closed", the keyboard records and transcribes as above,
saves the raw transcript (`PendingResultStore.saveRaw`), and sends the start message with the transcript in its `heard`
field. It then opens `openwhisprlocal://dictate?...&for=cleanup`. The app cleans the text with Text Edit without turning
the microphone on, shows "Cleaning up your text…", and puts the text back through the results store. It goes back to the
person's app by itself when "Go back by itself" is on; otherwise it says "Your text is ready" and how to go back. If the
app cannot be asked or opened, does not answer within 10 s, or its cleanup fails, the raw text is inserted with a hint.
The app comes up only for a take the person just ended with Done (or the 5 minute limit). A take that an earlier closed
keyboard left, or one a lost microphone ended, is cleaned in the keyboard. Until the person picks, Polished uses "In the
keyboard" (Text Edit 0.8B where it fits, else Apple's model). An iPhone without Apple Intelligence (or with it off) uses
"Open the app" when a Text Edit model is downloaded but Text Edit 0.8B does not fit the keyboard (`PolishedCleanup.standard`).
The row is shown on iOS 26 and later only; before that every dictation opens the app.

"Stay ready for" (Settings > Cleanup, shown with "Open the app": Off, 15 minutes, 1 hour by default, or 8 hours;
`AppSettings.staysReadyFor`, in seconds) keeps the app running after the keyboard opened it once for a cleanup. The app
plays silence in the background (audio background mode, mixed with other sound; no microphone or window), so later takes
are recorded by the keyboard and cleaned up by the app without opening it. Each cleanup starts the time anew. The app
writes until when it is ready in the App Group (`ReadyUntil`, `owl.ready_until_ms`), and `DictationRemote.handOver`
sends the transcript without opening the app. No answer in 2.4 s: it opens the app after all; no answer in 10 s: the raw
text is inserted. The silence ends when the time passes, when a session starts, when a meeting takes the audio, when the
person closes the app in the app switcher, or when the setting is turned off or changed to "In the keyboard". After an
interruption (the keyboard's own recording, a call, Siri) it starts again. While it runs the session counts as off, so
the keyboard records by itself (`StayReady`, `SilentSound`, wired in `SessionController` and `DictationSession`).
On the Test iPhone only the keyboard's own recording was tried as an interruption, not a call or Siri.

When the person has set their own cleanup server, Polished opens the app for the whole dictation, whatever the setting.
A live session still records and cleans up in the app, with Text Edit.

Ribbon 1 is loaded when the keyboard appears, or when the person picks Raw or Polished, if the keyboard can record: iOS
26 and later, Full Access, microphone allowed, Ribbon 1 downloaded and whole, an A14 chip or later, enough free memory
(`KeyboardRibbonBudget`), and not set aside by the kill guard. If one of these is missing, Ribbon 1 is not loaded ahead,
and a take goes to Apple's speech files or waits for Ribbon 1 as below. It stays loaded for the life of the keyboard's
process, or until a memory warning. After one it is not loaded early for 5 min, but Dictate stays in the keyboard:
Apple's speech recognition does the take, or, without Apple's speech files, Ribbon 1 is loaded when the take ends, if
there is room.

The first load takes about 12 s, once per build, iOS version and download, since the keyboard has a Core ML cache of its
own. A take that ends before the load is done is transcribed by Apple's speech recognition, if the files for its language
are on the phone (`KeyboardAppleSpeech.swift`), and the load goes on for the next take. Only when Apple cannot stand in
does the take wait: the top row says "Getting ready for the first time…" meanwhile, and the text comes when the load ends.

Apple's text that is not sure enough (below `KeyboardAppleSpeech.sureEnough`), or an Apple error, is a miss. After
two misses in a row Apple does not count until the keyboard opens again or the language changes. Until it is known whether Apple's speech files are there, Apple
counts. If neither Ribbon 1 nor Apple gives text, the take stays in Recent; if Apple gives none and nobody spoke, the
keyboard says No speech was heard.

The kill guard (`RibbonKillGuard.swift`) counts the loads and transcriptions that ended the keyboard's process. When two
in a row of one kind did, Ribbon 1 is left alone in the keyboard for a day, or until a new build. The takes then go to
Apple's speech files if they are on the phone, and otherwise Dictate opens the app.
The two are counted apart: unlike Hex, a load that works does not forget a transcription that ended the keyboard. A
hidden keyboard takes its mark away, as iOS ends hidden keyboards for other reasons. Text Edit's cleanups are counted
apart too (`.cleanup`): two in a row set only Text Edit aside for a day, and Ribbon 1 goes on.

In a test build the keyboard logs its load and transcription times and the memory, never the text, under the subsystem
`OpenWhisprLocal`, category `speech`. When Dictate opens the app, it logs `Dictate opens the app: <reason>` there too.

A test app opened once with `-testKeyboardInput NAME` (a launch argument, test builds only) makes the keyboard record
that wav from the app bundle in place of its microphone, until the next `-testReset` or an empty NAME
(`docs/device-testing.md`, section 5).

### The full keyboard's framework

The full keyboard is Hex's letter keys, autocorrect and suggestions, with our Dictate key. They are in
`FullKeyboard.framework`, which `build.sh` compiles and copies into `OpenWhisprLocal.app/Frameworks/`. The keyboard
loads it only when the person turns on "Full keyboard" in Settings, which is off by default. With it off, none of its
code or word lists load. The app's own code for the setting is in `Sources/Core/AppSettings.swift`.

- Getting it: `build.sh` downloads Hex at `hex_rev` once, into the deps cache, and checks the tarball's sha256. It
  extracts into `ios/build/deps/` the files that `hex-files.txt` lists, and the word lists of the eight languages
  (the `hex_words` array, which names each file, with `never-suggest.tsv`). The extraction is redone when the patch,
  `hex-files.txt` or the list of words changes; the key is written to `.owl-patched`.
- Languages: the keys follow the dictation language. `KeysLanguages.swift` says which of the eight there are
  (`withWords`, the same order a slide goes in) and which one types now. With Auto-detect, or a dictation language
  without word lists here, the keys stay on the language typed last, else the iPhone's first language that has word
  lists, else English. A quick slide on the space bar goes to the next language, or the one before, when there are two
  or more: the dictation language, the ones offered beside it, and the iPhone's own. The space bar then shows the
  language's name. The slide changes the dictation language too, unless that is Auto-detect or a language the keys do
  not have. Held without sliding, the space bar becomes a trackpad for the cursor. The last language is kept in the
  keyboard's settings (`owl.keyboard.keysLanguage`). `FullKeyboardView+Languages.swift` reports the language to the app being typed in
  (`primaryLanguage`), so that app's spell check follows. German uses Hex's German typing model always; in Hex it
  waits for an experiment. The seven languages beside English add about 34 MB to the installed app and 15 MB to the IPA.
  Autocorrect in two languages at once is left out. `tests/KeysLanguagesTests.swift` runs
  `KeysLanguages` on Linux.
- Swipe typing: Hex's `SwipeTyping`, in English and Spanish (Hex's default), not in the others.
  `Sources/FullKeyboard/FullKeyboardView+Swipe.swift` switches it on with `syncSwipeTyping()`, each time the keyboard
  appears, and off with VoiceOver. Its `en.hxkg` (608 bytes, where a swiping finger passes each key) is in the
  `hex_words` list and bundled in `FullKeyboard.framework`.
- Key clicks: `FullKeyboardView.keyFeedback()` calls `UIDevice.current.playInputClick()` on every key, beside the
  haptic tick. UIKit plays the click only when the keyboard's root view adopts `UIInputViewAudioFeedback`, so
  `Sources/Keyboard/KeyboardInputView.swift` is that root view, put in place by `KeyboardViewController.loadView`
  (the dictate bar's keys never ask, so it stays silent). iOS decides whether it is heard: Keyboard Feedback > Sound,
  and silent mode.
- VoiceOver: Hex draws all keys in one view (KeyboardKeyPlaneView) with nothing for VoiceOver to find, so
  `Sources/FullKeyboard/KeyElements.swift`, ours, gives each key an accessibility element with its name, frame and
  the keyboard-key trait; Hex's file is unchanged. An element reads its name and state from the engine when
  VoiceOver asks; the list is only rebuilt when the keys change (page, language, size), and a key that stays keeps
  its element. A double tap presses the middle of the key through Hex's own touch path, so it clicks, autocorrects
  and so on as a finger does. After a page change the cursor goes to the key in the same place (Letters where
  Numbers was). `KeyNames.swift` spells out the punctuation marks ("Comma"); `tests/KeyNamesTests.swift` runs it on
  Linux. Dictate and the globe are controls of their own.
- Emoji: the emoji key beside 123 shows where a field takes any text, not a web address, email or ASCII-only field. It
  opens the panel in `FullKeyboardView+Emoji.swift`, ours, after Hex's file of the same name, which uses Hex's
  `EmojiPanelView`, `EmojiLibrary`, `EmojiSuggester` and `EmojiUsageStore`. Hex's experiments are left out: shortcodes
  such as `:pizza`, and ABC under the emoji key. The index `emoji-index-en.txt` (360 KB: Unicode emoji-test.txt 18.0 and
  CLDR 49, under Unicode License v3, and Hex's chat words) is in the `hex_words` array, with `-de`, `-es` and `-nb` for
  German, Spanish and Norwegian. In the other languages the search is in English. It is memory-mapped on first use
  and given back on a memory warning. The search lifts the keyboard by one strip height (`searchLift`).
  While a dictation runs, its strip closes the panel, and the emoji key does nothing. The emoji and skin tones the
  person picks are counted in the keyboard's own settings on the phone (counts only, no words), never in the App Group,
  never sent.
- `hex-files.txt`: one path per line, from the root of Hex's repository, with `#` lines as comments. Left out on purpose:
  typing logs, clipboard history, learning how a person types, the downloaded typing model, Hex's own top view, logo and
  recording bar.
- `patches/hex-names-and-kept-words.patch`: Hex's messages name this app instead of Hex, and a word kept over
  autocorrect lives in the keyboard's memory only, never in its settings.
- `patches/hex-word-lists.patch`: five of Hex's files look for their word lists with `Bundle.main`, and in the app that
  is not where they are. The patch changes each lookup to `Bundle.fullKeyboard`, which is the framework's own bundle
  (`FullKeyboardPrincipal.swift`). That is all it changes.
- `patches/hex-one-language.patch`: the keys map only the word lists of the language in use. The patch adds `keepOnly`
  and `forget` to three of Hex's files, so that a switch gives the others back. It is why autocorrect runs in one
  language at a time.
- `patches/hex-turned-emoji.patch`: when the iPhone is turned with the emoji panel open, the grid is drawn again in the
  new emoji size, and the same emoji stays at its left edge. Without it iOS scrolled the first column out of view and
  emoji of two sizes were mixed.
- `patches/hex-suggestion-names.patch`: a suggestion of a single letter ("I") or emoji is named "I, suggestion"; with
  one letter as its name, VoiceOver described the button as a picture ("Night Sky").
- Compiling: `build.sh` compiles Hex's listed files with `Sources/FullKeyboard/*.swift` into one module, with Swift 6,
  `-application-extension`, and links it as a dynamic library with the install name
  `@rpath/FullKeyboard.framework/FullKeyboard`. `Bundle/FullKeyboard-Info.plist` is its `Info.plist`. Where Hex's files
  name a type that this build leaves out, `NotIncluded.swift` has a stand-in with the same shape that is never made, and
  `HexNames.swift` has the few names that Hex takes from the rest of Hex. Four files from `Sources/Keyboard` are
  compiled in too (`fk_from_kb` in `build.sh`): `FullKeyboardDoor.swift`, `SpaceTrackpadFeedback.swift`,
  `TrackpadCursor.swift` and `TrackpadHaptics.swift`. The end of Hex's `TrackpadCursor.swift`, two extensions about the
  text field, is in `HexNames.swift`.
- The door: `Sources/Keyboard/FullKeyboardDoor.swift` is compiled into both the keyboard and the framework. It holds the
  two protocols, `FullKeyboardPart` (what the keyboard asks of the keys) and `FullKeyboardHost` (what the keys ask of the
  keyboard: Dictate, its hold and its slide, typing, and the languages: `fullKeyboardDictationLanguage`,
  `fullKeyboardLanguageChoices` and `fullKeyboardPicked`), and the names `FullKeyboard` and `OWLFullKeyboard`.
  The keyboard
  (`Sources/Keyboard/FullKeyboard.swift`) `dlopen`s `App.app/Frameworks/FullKeyboard.framework/FullKeyboard` only when
  the setting is on, then takes the class `OWLFullKeyboard` by name. Its principal class is `FullKeyboardPrincipal`,
  marked `@objc(OWLFullKeyboard)`. Each image has its own copy of the protocol, and Swift counts the two as different
  types, so the keyboard turns the object with `unsafeBitCast` to its own `FullKeyboardPart`, rather than with `as?`.
- Adding a Hex file: add its path to `hex-files.txt`, in the group it belongs to. If the build then names a type that
  Hex's file uses from the rest of Hex, add a stand-in in `NotIncluded.swift` (or the name in `HexNames.swift`). If the
  file finds a bundle resource with `Bundle.main`, add a hunk to `patches/hex-word-lists.patch` that uses
  `Bundle.fullKeyboard`. If it is a word list for another language, add it to `hex_words`, and credit it in `NOTICE`.
  The languages with word lists are named in `KeysLanguages.withWords`. Then run `ios/build.sh --compile`.
  `tests/bundle_check.py` checks that the framework's `Info.plist` is there and is a framework.

## Going back to the app

- When no session is live, the keyboard opens `openwhisprlocal://dictate?from=<bundle ID of the app it is in>`.
  Once the session is ready or recording, `ReturnToHost` opens that app again, with its link from `HostAppCatalog`.
- The Swipe screen shows instead when:
  - the app is unknown or not in the catalog;
  - iOS refuses the link, or does not answer within 3 s;
  - "Go back by itself" is off in Settings (`AppSettings.returnsToHost`, on by default).

  It has a "Back to <app>" button when the app is known. When the dictation could not start, the screen says why and
  does not go back.
- No screen is shown when the keyboard is used in this app's own text field.
- Private API, and why that is acceptable: the app is sideloaded, never in the App Store.
  - (a) `_UIKeyboardArbiterClient` in the keyboard. It is off in a third-party keyboard, so `HostArbiter.c` makes its
    `+enabled` say yes, at load time. It names an app by process ID, and it can still name the app from before. So a
    name counts only when its process ID equals the controller's `_hostProcessIdentifier`. A late answer means the
    Swipe screen, never the wrong app. When the person comes straight from this app to one whose text field is still
    open, it names none at all. So `HostMemory` keeps each name with its process ID in the App Group, for a day at most
    and only until the iPhone starts again, and that name counts then.
  - (b) `_UIRemoteKeyboards.currentState` in the app, watched by KVO (upstream's way). On the test iPhone (iOS 27) it
    never named the app. It is asked only when the keyboard could not tell.
  - Every step of both is looked up by name and checked. When iOS changes, the Swipe screen shows.
- Adding an app: its link must bring the app back as it was. `sms://` starts a new message, `ichat://` does not. Every
  link known for Safari opens an empty page, so Safari is left out on purpose.

## Meeting mode

Meeting mode records a long meeting in the background and transcribes it as it goes. The code is in
`ios/Sources/App/Meetings/` (`Recording/`, `Speakers/`, `Summary/` and `Views/`) and `ios/Sources/LiveActivity/`.

- `MeetingRecorder.swift`: the meeting being recorded. It starts and ends one, shows the Live Activity, and
  runs the transcription of each meeting.
- `Views/MeetingsView.swift`: the Meetings screen, with Start meeting and End meeting, and the list of meetings. It is a
  List, not `SettingsPageScaffold`, because only a List's rows can be swiped to delete. Its rows draw the cards.
- `Views/MeetingView.swift`: one meeting: its title to edit, its summary, the speakers to name, the transcript, export
  through the share sheet, and delete. The transcript is lazy, as a long meeting has hundreds of paragraphs.
- `Views/MeetingPage.swift`: what the Meetings screen and a meeting show, as plain values.
- `Views/SpeakerColors.swift`: each speaker's colour, at least 4.5:1 on a card, in light and dark.
- `Views/MeetingsFixture.swift`: `-testMeetings NAME` (a launch argument, test builds only), for pictures: `empty`,
  `problem`, `recording`, `paused` or `list`. The list has one meeting in each state, with the accessibility ids
  `meeting 1` to `meeting 8`.
- `Speakers/MeetingSpeakers.swift`: the turns (who spoke when) and the names the person gives.
- `Speakers/MeetingTranscript.swift`: joins the chunks and the turns into paragraphs. A sentence that is nearly all one
  speaker's is given to them whole. A server's chunks have no word times, so their words are spread over the time
  somebody speaks.
- `Speakers/MeetingDetails.swift`: `speakers.json`, `summary.json` and `tries.json` in the meeting's folder.
- `Speakers/SpeakerFinder.swift`: finds the Speakers with FluidAudio's offline diarization. It loads its models only
  from files on the phone, on the CPU and the Neural Engine, since iOS refuses the GPU to an app in the background.
- `Summary/SummaryPrompt.swift`: the requests for a summary, in parts for a long meeting.
- `Summary/MeetingSummary.swift`: the summary (key points, decisions, action items), and reading it from a reply.
- `Summary/MeetingSummarizer.swift`: the server first, unless its model is a Text Edit one; else the Summary model on
  the phone.
- `Summary/SummaryWriter.swift`: runs the Summary model with `LlamaEngine` on the CPU.
- `Summary/SummaryResidency.swift`: when the Summary model may load again after a memory warning. Tested on Linux.
- `Summary/MeetingFinishWork.swift`: what is done for one meeting: the speakers, then the summary, each with a limit
  (`FinishLimits`). It holds no iOS calls, so `tests/MeetingSummaryTests.swift` runs it on Linux.
- `Summary/MeetingFinisher.swift`: the queue: the speakers, then the summary, one meeting at a time.
- `Summary/MeetingExport.swift`: a meeting as Markdown or plain text.
- `MeetingCapture.swift`: the microphone. It writes the sound as it comes, and goes on in the same file after an
  interruption.
- `CaptureHealthPolicy.swift`: when the audio engine has stopped (a call, Siri, an alarm), and when to restart it.
- `InterruptionWait.swift`: when to try for the microphone in an interruption that iOS announced. In the background,
  only once iOS says it is over.
- `MeetingRecordingWriter.swift`: writes the 16 kHz mono WAV file and keeps its header up to date.
- `WavHeader.swift`: the 44-byte WAV header.
- `MeetingAudio.swift`: reads the file while it is still written, and `MeetingChunker`, which cuts it into chunks.
- `MeetingTranscriber.swift`: transcribes the chunks in order, with the server first when set, else Ribbon 1. Each
  chunk has a limit (below).
- `MeetingStore.swift`: the meetings on the phone, their index and their files.
- `Meeting.swift`: one meeting, its title, length and status.
- `MeetingRecovery.swift`: puts right the meetings that the last run of the app left unfinished.
- `MeetingActivity.swift`: shows, changes and ends the Live Activity.
- `Sources/LiveActivity/MeetingActivityAttributes.swift`: what the Live Activity shows, and the signal the End button
  sends.
- `Sources/LiveActivity/EndMeetingIntent.swift`: the End button. It only posts that signal, in whichever process
  iOS runs it.
- `Sources/LiveActivity/Widget/MeetingActivityWidget.swift`: the layout on the Lock Screen and in the Dynamic Island.

The flow of one meeting:

1. Start meeting opens the microphone and a new meeting. The microphone keeps the app alive in the background.
2. The sound is written to `audio.wav` as it comes.
3. The transcriber cuts the sound into chunks of at most 15 s, each cut in a pause, and transcribes each one.
4. Each chunk adds one line to `transcript.jsonl`, so the transcript shows how far it got.
5. End meeting, in the app or on the Live Activity, stops the microphone. The rest is transcribed in background
   time, and the meeting is done when the last chunk is.

Ribbon 1 and the voice detector get the same limits for a chunk as for a dictation (`SpeechLimits.swift`), counted only
while the app runs: a chunk that iOS suspended with the app has not failed. One that does not return is let go of. The
chunk has then failed, and the next one loads a fresh Ribbon 1; without the voice detector the speech gate goes by
loudness. What hangs can keep its memory. So after 2 hangs of the voice detector the run goes on without it, and 3 hangs of
Ribbon 1 with nothing heard in between end the run, also the retry. After two runs that hung during a recording, the
next one waits for its end.

The files are in the app's container, under `Application Support/Meetings/`: `index.json` lists the meetings, and each
meeting has a folder `<id>/` with `audio.wav` and `transcript.jsonl`. The audio is left out of backups.

After a kill, `MeetingRecovery` runs at the next launch. It repairs the WAV header from the file's size, and it
starts the transcription again. After 3 launches in a row that get no further, the meeting is `failed`, and its
screen offers "Transcribe again". The recording is kept.

iOS announces an interruption (a call, Siri, a timer) and its end. In the background the app waits for the end, then
goes on in the same `audio.wav`. Measured on the iPhone 15 Pro: 0.3 s after a timer that rang for 47 s was stopped.
On screen it also tries by itself after 10 s, in case iOS never sends the end. If the end never comes in the
background, the meeting stays paused until the app is opened, and the Live Activity says "Recording paused", after 2 minutes with "Open the app to go on". The time
lost is not in the meeting's length.

Ribbon 1 is shared with the dictation. A meeting holds `RibbonTranscriber.shared` while it transcribes, and releases
it when it is done, so the model stays loaded for both. A server that did not answer is left alone for 2 minutes.
A chunk from a server has no word times, so its words are spread over the time somebody speaks.

After the transcript: `MeetingFinisher` finds the Speakers and writes the summary. It runs at the end of a
transcription, at launch, when the app comes to the front and when a model has been downloaded. It waits for a
dictation or a recording, and stops the Summary model for them. If iOS suspends the app, it goes on when the app is
opened. After 3 starts that never ended, speakers and summary only run on the person's tap ("Write the summary again"
tries both). The old summary stays until the new one is there. A summary always says "Speaker 1". The names are put in when it is shown or exported, so
a rename changes the summary too. A memory warning while the Summary model writes stops it and frees it. The request
that was cut off is asked again 60 s after the last warning (`ModelResidency.coolDown`), and that wait is not a failed
try in `tries.json`. After 3 warnings during one request the summary stops with "Not enough free memory for the
summary. The app tries again when you open it.", also not counted. A summary from a cleanup server is not affected.

Finding the Speakers has 120 s plus a quarter of the meeting's length, and each request to the Summary model 600 s
(`FinishLimits`), counted only while the app runs. What takes longer is let go of. Without speakers the summary still
follows. Without a summary the meeting says "The summary could not be written.", and the person can try again. The next
meeting goes on. A hang counts as a failed try in `tries.json`. While 2 speaker searches that were let go of
still run, no more are started, because each may keep one of the few threads that all of the app's Swift tasks share.
After real hangs that is until the app is started again.

## Gotchas

- Never write `@State`. The iOS 27 SDK declares it as a macro too, and the macro's plugin ships only in Xcode. Use
  `@ViewState` (`Sources/Shared/ViewState.swift`), as comeover does.
- llama.cpp's first call starts the Metal backend. That includes any call that touches the backend registry, even
  `llama_print_system_info`. The backend compiles the embedded Metal source on the phone. On a fresh install that
  took over 10 s, and on the main thread the launch watchdog killed the app (0x8BADF00D, scene-create). Later
  launches took 0.05 s, because the compiled shaders are cached. So start llama.cpp off the main thread, early
  (prewarm), and expect the first run after an install to be slow.
- The Metal backend decodes asynchronously. Time a prompt only after `llama_synchronize(ctx)`, or its time shows up
  in the first generated token.
- `llama_model_params` has no `use_mmap` at b13714. `load_mode` replaces it, and the default mmaps.
- FluidAudio needs `-package-name`, because it uses `package` access. Do not leave out its TTS files. Without
  `-D TTS` they compile to nothing, but `ModelNames.swift` refers to PocketTts types, so excluding the folder
  breaks the build.
- The keyboard appex links with `-e _NSExtensionMain` and `-fapplication-extension`. lld points LC_MAIN at the stub
  for Foundation's NSExtensionMain, as ld64 does, and iOS registers the keyboard.
- AltStore or SideStore may rename the App Group when they sign (adding the team ID) and list the real names in
  Info.plist `ALTAppGroups`. `Sources/Shared/AppGroup.swift` tries `ALTAppGroups`, then the groups in the
  embedded profile, then `group.com.ryha.openwhisprlocal`, then `group.<bundle id>`. It uses the first one iOS
  gives a container for. Not yet seen on a phone signed by AltStore. See `docs/device-testing.md`, section 4.
- A wildcard profile (`com.ryha.*`) carries no App Group, so a build signed with one runs with "App Group: none"
  and keeps its models in Application Support. `--device` uses iFizBox's `com.ryha.sideload` profile instead,
  which has App Groups (see `docs/device-testing.md`, section 3).
- The test iPhone's lock vanished twice in the middle of a test. See `docs/device-testing.md`, section 6, for
  the likely cause and how the script takes the lock.
- On Linux, URLSession ignores `URLRequest.timeoutInterval`: a 1 s limit took 60 s. So `RemoteClient` puts its own
  hard deadline (`withDeadline`) around each request.
- URLSession resume data is not used. Each part is already a Range request. If iOS resumed with a Range of its own,
  it could fetch the wrong bytes.
- `httpMaximumConnectionsPerHost` does not limit a background session over HTTP/2. On the Test iPhone all parts ran
  at once, so a pause at 158 MB kept 6.5 MB.
- iOS delivers parts that landed while the app was suspended or closed only after `getAllTasks` answers. So a part
  whose task is unknown still has to count.
- iOS leaves secure text fields blank in screenshots.
- `llama.framework` has no CPU backend. Touch `LlamaBackend.isReady` before any llama.cpp call that loads a model. It
  opens the CPU build for the phone's chip, and `LlamaCleaner.load` throws `Failure.backend` when none opened.
- GPU work from the background fails with `Insufficient Permission (to submit GPU work from background)`. The app was
  not killed on iOS 27, but `llama_decode` returned -3, and the GPU backend stays broken after it. So cleanup stays on
  the CPU (`LlamaEngine.Settings.gpu` is false).
- A SwiftUI `Canvas` needs the GPU too. In the dictation keyboard, just after a switch from another app to Safari, the
  Canvas stayed empty (iOS's log: RenderBox may not draw, as the keyboard process counted as in the background). Draw
  with a plain view or an image there.
- `VadManager()` without a model downloads one by itself. Use only `VadManager(vadModel:)`, as `RibbonTranscriber` does.
- The first time the dictation keyboard opens the app from another app, iOS asks "Open in OpenWhispr Local?". A start
  message is good for 10 s (`DarwinStartRequest.maxAgeMs`). A slower answer opens the session without starting the
  recording, so the person taps the key again.
- In a test build with the test input option, the microphone is not used. The app plays silence through the speaker,
  which keeps it alive in the background.
- The Live Activity extension links with `-e _NSExtensionMain`, like the keyboard. Started in its own `main`, it
  crashes at once in ExtensionFoundation (`_EXRunningExtension`). iOS then shows no Live Activity, although
  `Activity.request` succeeds.
- iOS finds an App Intent only through `Metadata.appintents`, which Xcode writes. `ios/intent_metadata.py` writes it
  for `EndMeetingIntent`, in the app and in the extension. Without a match the End button does nothing.
- iOS starts a Live Activity only while the app is on screen, and ends it after 8 hours.
- After an interruption, in the background: (1) do not call `setActive` before iOS says the interruption is over. With
  a mixing session it succeeds while the timer still rings. iOS then never sends the end, and `engine.start` fails
  from then on (`com.apple.coreaudio.avfaudio` 2003329396). (2) Do not set the same category again either. iOS then
  treats the session as one that does not mix, and refuses with 560557684 (cannot interrupt others), as it does
  every session that does not mix. Measured in Dec 2026 on the iPhone 15 Pro (`docs/device-testing.md`).
- `OfflineDiarizerManager` without `initialize(models:)`, `prepareModels` and `OfflineDiarizerModels.load` download by
  themselves: never use them. `SpeakerFinder` builds its models from the files on the phone.
- Small models (Qwen 3.5 0.8B and 2B at temperature 0) repeat lines for ever in a long list. So a reply stops at the
  first repeated line (`SummaryPrompt.isRepeating`).
- Asked to merge the notes of several parts, they copy the first part's and drop the rest. So on the phone the notes are
  joined in code (`MeetingSummary.joined`), and only a server's model merges them.
- From a tiny last part they make things up, so the parts are about equally long.
- They write in English unless another language is named, so the prompt names the language of the meeting.
- Ollama cuts a prompt longer than its context (4,096 tokens by default) without saying so, so a server gets the same
  parts.

## Results so far

iPhone 15 Pro (8 GB, iOS 27), 2026-12-25, signed with the rig's ad hoc profile.

- Test Ribbon: download and unpack 13.1 s. First load 11.2 s. 16.9 s of audio in 0.24 s (70x real time). Text:
  "Diff means comparing what is net new. So what is the difference between the old code and the net new code and
  analyzing if there's any bugs or problems in that difference?" Peak footprint 770 MB.
- Test cleanup: load 0.19 s (mmap). Prompt 79 tokens in 0.23 s (351 tokens/s). Generate 33 tokens in 1.12 s
  (29.3 tokens/s). Cleanup 1.35 s total. Peak footprint 227 MB. Output: "I was thinking that we should move the meeting to
  Thursday because half the team is out on Wednesday, and also can you send me the slides before then? Thanks."
- Keyboard: Settings > Apps > OpenWhispr Local shows Keyboards > OpenWhispr Local. It is registered, but not
  enabled or opened.
- Final build, fresh install: Metal backend start 11.3 s (off the main thread, so the app stays up). Test Ribbon gave
  the same text and speed. A second tap skipped the download and loaded in 0.16 s.
- Not tested on an 18 Pro.
- 2026-12-26, the dictation session on the test iPhone: Raw text 0.55 s after stop; Polished 1.52-1.56 s, for the
  bundled 16.9 s wav (32 words). Memory 1021 MB with Ribbon 1 and Text Edit 2B loaded. Cleanup runs on the CPU, because
  iOS refuses GPU work from the background. See `journal/2026-12-26-F2-dictation-session/`.

## Device tests

`tools/device-test.sh` tests the app and its keyboard on the test iPhone, with no person at it: it builds, signs,
installs, types with the keyboard, checks the shared App Group, and cleans up. See `docs/device-testing.md`.

## Install

Install through AltStore or SideStore. It signs with the user's Apple ID, and registers the App IDs (app and
keyboard) and the App Group. Then go to Settings > General > Keyboard > Keyboards > Add New Keyboard > OpenWhispr
Local.
