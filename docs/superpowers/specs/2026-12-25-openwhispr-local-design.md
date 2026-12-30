# OpenWhispr Local — design

2026-12-25. Status: approved direction, design for the builder.

## Intent

The user dictates on their computer with OpenWhispr desktop (Ribbon 1 for speech, OpenWhispr Text Edit 2B for
cleanup) and it works well. The official iPhone app does not: its on-device mode fails, cleanup does not happen,
and it is slow. They want the desktop experience on the phone: the same two models, running on the iPhone, from a
dictation keyboard, with nothing tied to an account.

OpenWhispr Local is a small native Swift iOS app, open source, an **unofficial** fork of the MIT-licensed
`OpenWhispr/openwhispr` (`openwhispr-mobile/`, © Gizmo Labs Inc.). It is installed by sideloading from an AltStore
source.

## Goals

- A dictation keyboard with Hex's own layout and look, credited to Hex (MIT): compact, the dictate bar only by default
  (the full keyboard with letter keys is a choice, see "The full keyboard" below), on the system's background, light and dark after the text field and the system, the same on every iOS version. Greys and the text's
  colour; the red and orange status dots, a red Remove (a language), the blue return key, and the warm dots and glyph
  are the only colours. No green anywhere:
  - top row: app glyph (opens the app), **language** and **mode** (Raw / Polished) as words, with **Undo** after a
    changed insertion;
  - a strip: the dots and a grey **Dictate** capsule (microphone); while recording, **Done** and a round X
    (**Discard**); while processing, the same round X as **Cancel**;
  - a key row (`,` `.` `?` `!` `'` `"` `space` `⌫` `⏎`), and the system globe key when iOS asks for it
    (`needsInputModeSwitchKey`). Space held still becomes a trackpad for the cursor, as on Apple's keyboard, with
    haptics when Full Access is on. The full keyboard's space bar does the same.

  This is the default. With the setting "Full keyboard" on, the keyboard shows the full keyboard instead (see below).
- Speech to text on the phone with **Ribbon 1** (the desktop's model), through **FluidAudio** (Core ML / Neural
  Engine) and the Core ML build OpenWhispr publishes:
  `https://huggingface.co/OpenWhispr/ribbon-1/resolve/ba14e13d579ab6c5966abcd178a82bf4487cad90/coreml/openwhispr-ribbon-1-coreml.zip`.
- Cleanup ("Polished") on the phone with **OpenWhispr Text Edit 2B** (Qwen 3.5 2B fine-tune, `qwen35` arch, GGUF
  Q4_K_M, 1.27 GB) through **llama.cpp**:
  `https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf`.
  Same system prompt, chat template and settings (temperature 0, chunking) as upstream
  `src/services/reasoning/LocalCleanupModelService.ts` and `src/lib/cleanupTranscript.ts`.
- Optional **remote servers**, each off by default, each a base URL (+ optional API key):
  - cleanup: any OpenAI-compatible `/v1/chat/completions` (LM Studio, Ollama, llama-server), model name field;
  - transcription: any OpenAI-compatible `/v1/audio/transcriptions` (whisper.cpp server, speaches).
  Reached over Tailscale or LAN. On failure or timeout (a few seconds to connect), fall back to on-device.
- The main app holds meeting mode (below) and settings: model downloads (progress, size, delete), languages, default mode, cleanup prompt
  (editable, reset to upstream default), word list (custom vocabulary fed to cleanup the way upstream does), remote
  servers with a "Test" button, and setup steps for adding the keyboard and Full Access.
- Builds on this Linux machine the way `~/repos/comeover/ios/build.sh` and `~/repos/iFizBox` (`docs/native.md`,
  "Building on Linux") already do: swift.org Linux toolchain (`SWIFT_TOOLCHAIN`, 6.4.2 at
  `~/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04`), `IOS_SDK` (`~/.local/share/ios-sdk/iPhoneOS27.1.sdk`),
  rustup's `ld64.lld`, clang — a plain build script, no Xcode, no xtool. Read comeover's `ios/README.md` "Gotchas"
  first (`@State` macro missing on Linux → `@ViewState` typealias; zsign signs the zipped IPA, not the folder).
  Output: an unsigned IPA (with the app + keyboard appex and their entitlements declared) that AltStore/SideStore
  signs on the phone — they register the App IDs and App Group for the user's Apple ID.
- Released two ways: (1) the private tailnet-only app source shared by all projects, where the finished app and its
  updates are sent with `ipa-send` (`~/repos/ipa-source`); (2) GitHub Releases on the public repo with an
  AltStore v2 `altstore-source.json`, like opentennis (`tools/ios-ipa.sh`, `ios-source.sh`, `release.sh`).

- **Meeting mode** (added by the user mid-design: "I'd like meeting mode too"), in the main app:
  - Record a long meeting in the background (screen off, phone locked), written to disk as it goes so a crash or
    kill loses at most a few seconds; survives interruptions (calls, Siri) by resuming. A Live Activity shows
    elapsed time with an End button. Upstream to reuse: `modules/live-pcm-streaming/ios/` (`MeetingRecordingWriter`,
    `CaptureHealthPolicy`, `WavHeader`), `modules/live-activity/ios/` (`EndMeetingIntent`, controller),
    `src/lib/meetingRecovery.ts` (recovering an interrupted recording).
  - Transcribe with Ribbon 1 in chunks (during the meeting if it keeps up, else after), or with the remote
    transcription server if set.
  - Speaker labels with FluidAudio's diarization (upstream `modules/speaker-diarization/ios/`), as "Speaker 1/2…",
    renamable per meeting.
  - A summary (key points, decisions, action items) from the remote cleanup server's model if set (Claude's call: a
    desktop model like the user's `qwen2.5:14b` in Ollama summarizes far better than a 2B), else from an on-device
    general instruct GGUF the user can download (builder picks one per RAM tier like the cleanup models; Text Edit models are
    cleanup-tuned, not summarizers). No summary model → transcript only.
  - A Meetings list: title (editable, defaults to date/time), duration, transcript with speakers, summary; export
    as Markdown/plain text through the share sheet; delete (removes audio too). Everything stays on the phone.

## Non-goals

- Letter keys, autocorrect, swipe typing and emoji are not in the default keyboard, the dictate bar only. The full
  keyboard, a choice, has Hex's letters, autocorrect, suggestions, swipe typing and emoji, in eight languages (see "The
  full keyboard"). A trackpad for the cursor without holding the space bar first.
- Notes, chat, calendar, cloud sync, sharing links, voice enrollment/profiles,
  tones, translation, snippets.
- Android. iPad layout polish.

## Anti-goals (a failure even if it works)

- Any network call the user did not configure: no accounts, sign-in, telemetry, analytics, Sentry, crash
  reporting, referral, update pings. The only outbound traffic is model downloads from Hugging Face and Apple's speech
  files from Apple (each on the user's tap), and the user's own remote servers. A test greps the source for known SDK names/hosts.
- Presenting as the official app: the name is "OpenWhispr Local", the README and About screen say "unofficial fork,
  not affiliated with OpenWhispr / Gizmo Labs", and the upstream MIT notice is kept.
- Slower or worse than the desktop on the same text when a remote server is configured.

## Constraints

- No Mac, no Xcode, no SwiftPM build for iOS: dependencies (FluidAudio's Swift sources, llama.cpp) are compiled by
  the build script with swiftc/clang against the SDK, or linked from a prebuilt static library/xcframework slice.
- Phones: the user's own is an **iPhone 18 Pro** (iOS 27), but agents never test on it: on-phone checks and speed
  targets are measured by the agents on the **iPhone 15 Pro** test phone (8 GB, iOS 27). Other people's devices will
  use it too, so it must work on any iPhone that runs iOS 17 (FluidAudio needs 17), with smaller models on low-RAM
  phones. Deployment target iOS 17.
- Keyboard extensions have a small, unpublished memory limit. Upstream measured Ribbon in the keyboard
  (`plugins/keyboard-extension/ios/KeyboardParakeetTranscriber.swift`: memory budget checks, Neural Engine memory not
  counted below iOS 27). Text Edit 2B (~1.5 GB resident) will not fit in the keyboard.
- `qwen35` (Qwen 3.5, DeltaNet layers) needs a recent llama.cpp; pin a release that loads this GGUF.
- Sideloaded, signed by the user (sidedrop/AltStore). App Group shared between app and keyboard;
  `RequestsOpenAccess` = true.
- Identity: GitHub `FIZL0/openwhispr-local`, public, MIT; commits as FIZL0 noreply.

## Approaches considered

1. **Fork the Expo/React Native app and strip accounts/telemetry.** All features, but needs Xcode/CocoaPods
   (macOS-only CI), a large surface to strip, and upstream merges reintroduce account code. Rejected.
2. **Native Swift app built on Linux (comeover's toolchain), reusing upstream's Swift.** Small, builds here, no account code
   ever exists. **Chosen** by the user ("mostly the keyboard, go with the native Swift app").
3. Thin client that sends everything to the desktop. Rejected as the default: the user wants it to work on the phone;
   kept as the optional remote-server setting.

## How it works

**Capture.** Either the keyboard records itself (keyboard dictation, see "Calls made after review"), or the Hex/upstream
host-app session: keyboard opens the app via URL scheme, the app starts a background audio session and records, the user
returns to their app; the keyboard drives start/stop over the App Group + Darwin notifications. Upstream code to reuse:
`modules/app-group-storage/ios/` (`KeyboardRecordingStartupGate`, `HostAppObserver`, `ReturnTargetResolver`,
`CaptureLeasePolicy`).

**Transcription.** Keyboard dictation: Ribbon 1 in the keyboard. In the main app: remote transcription server if set and
reachable; else Ribbon 1 via FluidAudio (upstream `modules/parakeet-asr/ios/`, `SharedSpeechModels.swift`).

**Cleanup.** Keyboard dictation: by default Polished is cleaned in the keyboard by Apple's Foundation
Models, with a prompt and examples made for that model, or with the person's own prompt.
Settings > Cleanup > "With the app closed" has a second choice, "Open the app": the keyboard saves the raw transcript and
opens the app, which cleans it with Text Edit and hands the text back. The app comes up only for a take the person just
ended with Done (or the 5 minute limit); other takes are cleaned in the keyboard. Until the person picks, an iPhone
without Apple Intelligence (or with it off) that has a Text Edit model downloaded uses "Open the app". If the cleanup
fails or is unavailable, the raw transcript is inserted with a hint; for "Open the app" that includes the app not being
asked, not opening, or not answering within 10 s. In the main app: raw mode returns the transcript.
"Stay ready for" (default 1 hour, with "Open the app") keeps the app running after a cleanup, so later takes
are cleaned without opening it.
Polished: remote cleanup server if set and reachable; else the local Text Edit model. Keep it loaded and the
system-prompt prefix prefilled for the session (upstream `prewarmLocalCleanup.ts`). If cleanup fails, return the raw
transcript and tell the keyboard, which shows a short hint — never lose the dictation. With no text at all (a step ran
out of time, or transcription failed), the recording is kept in Recent to try again, and never inserted by itself.
Cancel during processing never inserts the text and never loses what was said: the words already heard go to Recent,
or the recording is kept there when there are none yet.

**Insertion.** `textDocumentProxy.insertText`, with a leading space when the text before the cursor needs one.

## The full keyboard

A setting, "Full keyboard", in the app's Settings. It is off by default, for new and existing installs, so the
dictation keyboard is the dictate bar of Goals until the person turns it on. The person chose to offer it; the default
stays the dictate bar only.

On, the dictation keyboard shows Hex's letter keys, autocorrect, suggestions and swipe typing, with a Dictate key at
the right end of the suggestions. That key drives our dictation: a tap, or a hold that is lifted, and a slide off
it opens the language and the mode. During a dictation one row, the dictation strip, takes the place of the
suggestions, with the dictation's dots, messages, language and mode.

The keys are Hex for iPhone's (MIT, credited to Hex). They are not copied into the app: `ios/build.sh` downloads Hex at
a pinned commit, checks its sha256, and compiles the files that `ios/hex-files.txt` lists, with small patches, into
`FullKeyboard.framework` inside the app. The dictation keyboard opens that framework by name, with `dlopen`, only when
the setting is on. With it off, none of its code or word lists load.

Its keys come in eight languages: English, Norwegian (Bokmål), Spanish, German, Italian, French, Portuguese and Polish.
Each has its own letters (German QWERTZ with ü ö ä, French AZERTY, Norwegian å ø æ, Spanish ñ), autocorrect and
suggestions. The keys follow the dictation language. With Auto-detect, or a dictation language without word lists here,
they stay on the language typed last, else the iPhone's first language that has word lists, else English. A quick slide
on the space bar goes to the next language, or the one before, when there are two or more; the space bar then shows the
language's name. The slide changes the dictation language too, unless that is Auto-detect or a language the keys do not
have. Held without sliding, the space bar becomes a trackpad for the cursor (see "Goals"). The keyboard tells the app
being typed in its language, so that app's spell check follows.

Swipe typing is Hex's, in English and Spanish, not in the others. A person slides one finger over the letters of a word and lifts it, and the
word is typed; other readings of the slide are among the suggestions. It is switched on each time the keyboard appears,
and it is off with VoiceOver.

Emoji are Hex's too. An emoji key beside 123 shows where a field takes any text, not in a web address, email or
ASCII-only field. It swaps the letters for the emoji panel: suggestions for the text before the cursor, the emoji used
most, all of them by category, and delete. Its search brings the letters back, which then type into the search and not
into the field; Done goes back to the panel. Among the keyboard's own suggestions are up to three emoji for the word just
finished (`pizza` offers 🍕), with next words in the slots they leave, or one for the word being typed, never in place
of what was typed, of a correction or of the person's own words. The search words are English, German, Spanish and Norwegian; in the other languages they are English. Which emoji and skin tones the person picks is counted in the keyboard's own settings on
the phone, never in the App Group, never sent.

Each key also asks iOS for its key click, beside the haptic tick. iOS plays it or not, by its Keyboard Feedback
setting and silent mode; the keyboard's root view, `KeyboardInputView`, adopts `UIInputViewAudioFeedback` for that,
and the dictate bar asks for none.

Left out of Hex: its typing logs, clipboard history, learning how a person types, the downloaded typing model, and its
name and logo. A word kept over autocorrect is remembered only while the keyboard's process lives, never stored.

## The app's look

The user chose Hex's app interface, fitted to OpenWhispr Local: Hex's colours, cards and rows, with our name, glyph
and states. The app follows the iPhone's look. In dark it uses Hex's own colours. In light, its text uses the colours
of Hex's light keyboard, on light grey and white.

The Home screen shows, from the top: the status (Not set up, Ready, Microphone on, Listening, Writing, a meeting's
running time, or Paused); what is still missing, under Finish setting up, where, while the setup is unfinished,
Continue setup is the one filled button; a dictation that did not start, said under the title Dictation did not start
with a red mark; whether the microphone is on; Meetings and Recent; Settings and Debug; and how to dictate in three
steps. Settings, Meetings, Recent, Debug and the swipe screen (the screen for going back to the person's app) have
the same look.

The setup has the look too. It keeps its four steps: download both models, with their sizes, only on a tap; the
microphone; the keyboard, with Full Access; and try it. A pill at the top shows how far the download is, and a problem
with it shows as a card with Try again. Set up later is always at the top right. The try-it step also counts a
dictation that the keyboard makes into text itself, as it does in Raw.

Never taken from Hex: its name, logo, dictate bar in the app, feedback form, What's new, review prompt, typing logs and
links. The look makes no new network call.

## Calls made after review (Claude's, not the user's — the user can overturn them)

- **Keyboard dictation (Hex-style).** On iOS 26 and later, with the microphone allowed, the keyboard dictates by
  itself with the app closed: a hidden `WKWebView` records, Ribbon 1 transcribes in the keyboard, and Polished is
  by default cleaned by Apple's Foundation Models, with a prompt made for that model or the person's own. The audio is
  written to the App Group as it comes; a hide or interruption ends the take and it is transcribed, at once or when the keyboard next opens. A take
  that a closed keyboard ended is inserted by the next keyboard if that comes within 30 s of the take's end; later it goes
  to Recent, and after 24 h it stays there as a kept recording. With "Open the app" picked (Settings > Cleanup > "With the
  app closed"), the keyboard saves the raw transcript and opens the app for a take the person just ended with Done (or the
  5 minute limit), and the app cleans it with Text Edit; other takes are cleaned in the keyboard.
  With "Stay ready for" (1 hour by default) the app keeps running after a cleanup, so later takes go to it without
  opening. With the person's own
  cleanup server set, Polished opens the app for the whole dictation, whatever that setting. A live session still records
  and cleans in the app (Text Edit). The keyboard opens the app, as before, on iOS 18–25, without the microphone
  permission, or when there is too little memory. If cleanup fails or is unavailable, the raw transcript is inserted with
  a hint. A session starts when the keyboard opens the app, the orange mic indicator
  shows, and it ends after an idle timeout (setting, default 5 min) or from the app.
- **Cleanup model, chosen per device.** **Text Edit 0.8B Q8** (`localCleanupCatalog.ts` URL) is recommended on every
  phone: the keyboard can run only it, and it does the self-correction set as well as 2B (36 of 38 against 35).
  2B (the desktop's) is the more careful one for the app, so the app uses it when it is downloaded and fits.
  The download screen offers 0.8B and 2B (and 4B Q4_K_M on ≥ 11 GiB phones, as an option) with the recommended one marked;
  the user can override. If the chosen model fails to load or the app gets a memory warning while it is loaded,
  cleanup steps down one size for the session and says so. (Upstream ships iOS local cleanup disabled,
  `LOCAL_CLEANUP_GGUF_IOS_ENABLED = false`, so this path is ours to make work.) On iOS 27+ the Neural Engine's memory
  counts against the app's limit (upstream `KeyboardParakeetTranscriber.swift` notes), so budget Ribbon + LLM
  together there. Load Ribbon and the LLM once per session; never both on the CPU at once.
- **Speed target.** Polished adds at most ~2 s after stop for a 30-word dictation on the iPhone 15 Pro with 2B (Raw:
  text within ~1 s). Log per-stage timings (capture end → transcript → cleaned) to a debug screen and the app's log,
  so the agents can read them. Streaming partial text into the field is out of scope.
- **The spike also proves 2B loads and completes once on the phone** (a "Test cleanup" button in the spike app),
  run by the agent on the iPhone 15 Pro.

## Left to the builder

- Package layout (app target, keyboard appex, a shared Swift module for models/settings/pipeline).
- How llama.cpp gets in: the ios-arm64 slice of the official release `llama-*-xcframework.zip`, or building its
  C/C++ (Metal backend) with clang + CMake against the SDK. FluidAudio: compile its Swift sources into the build
  (pin a tag).
- Which upstream Swift files to copy vs rewrite; copied files keep their MIT header + a NOTICE entry.
- Tests: Swift unit tests for the pieces that run on Linux (settings, prompt building, chunking, remote client
  request/response, fallback decisions, the telemetry grep). On-device behaviour is checked by the agents on
  the iPhone 15 Pro, never by the user.

## First task: feasibility spike

Before any app work: prove the Linux build makes an IPA containing an app + keyboard appex (`PlugIns/*.appex`) that
links **FluidAudio** and **llama.cpp** (calls one symbol from each), and that `ld64.lld` produces a loadable
Metal-using binary. The agent installs it on the iPhone 15 Pro to confirm the keyboard shows up. If either cannot link, stop and report; the fallback for that library
is upstream's approach of last resort (sherpa-onnx's prebuilt iOS xcframework for speech; building llama.cpp with
clang + CMake outside SwiftPM and linking the static lib).
