# Device testing

Agents test the app and its keyboard on the test iPhone (an iPhone 15 Pro, iOS 27) with no person at it. The
simulator checks layout only. The person's own phone never runs these scripts.

## 1. The one command

    tools/device-test.sh        on the test iPhone
    tools/device-test.sh sim    in the simulator: install, open, one screenshot (layout only)

On the test iPhone the script builds and signs the app and its dictation keyboard, installs them, and then:

- turns the dictation keyboard on in Settings, with Full Access;
- opens the app with the test page and the test input, taps the test field (`tryField`) and types with the keyboard:
  the keys Comma, Period, Question mark, Exclamation mark, Delete, Space and Apostrophe;
- waits for the test input to show in the app's log;
- checks that the test page shows when the keyboard last opened, at a time in this run (so the App Group is shared);
- takes screenshots, copies the app's log, and cleans up (section 5).

Options:

- `--then FILE`: after the checks, run FILE (section 2), then clean up.
- `--wav FILE`: the speech to feed in instead of the bundled sample. It goes in the build as `test-input.wav`.
- `--out DIR`: the folder for pictures and logs. It must be new or empty. Default `ios/build/device-test/<date-time>`.
- `--no-build`: use the build already in `ios/build`.
- `--keep`: leave the app, its keyboard and its data on the phone. The next run with `--keep` starts with the
  downloaded models still there (all else is reset). A run without `--keep` starts empty and cleans up.

Exit codes: 0 every check passed; 1 a check or the build failed; 2 a bad option (the usage is printed); 75 the phone
stayed busy for `OWL_DEVICE_WAIT` seconds (default 2400); 130 the run was interrupted.

The build runs first, so the phone is locked only while it is used. The script takes the phone's lock through
iFizBox's `ui-15.sh` (`ui-sim.sh` in the simulator). If another run has it, the script waits, up to
`OWL_DEVICE_WAIT` seconds, and says "waiting" once. Each run has its own lock name, so a second run from the same
worktree waits too. A run that finds another run has the lock stops, touches nothing more and cleans nothing up (exit 1).
The lock is given back however the run ends, unless another run has taken it.

Output: each run writes to its own folder. The script stops when the folder is not empty, so an old picture cannot
pass for this run. In the folder:

- `build.log` and `lock.log`;
- `1-keyboard-settings.png`, `2-keyboard-typed.png`, `3-app-saw-keyboard.png` (`sim-app.png` in the simulator, which on a fresh install shows the setup's welcome screen);
- `failed.png` and `failed.xml` (the screen's accessibility tree), after a failure only;
- the app's `.txt` files from Documents, such as `app-log.txt`.

The folder belongs to one run. Copy the pictures you want to keep into the journal.

## 2. A --then file

Write a bash file and pass it with `--then`. The script sources it, so it can call these functions and read these
variables. The script stops at the first failed command, so a failure ends the file, and clean-up still runs.

Functions:

- `ui ARGS`: iFizBox's own commands for the phone, such as `ui open URL` or `ui home`. Works in the simulator too.
- `wda ARGS`: find and touch things by name, such as `wda tap "name == 'tryField'"`. Test iPhone only. The
  commands are in `tools/wda.py`. `wda key NAME` takes the key's VoiceOver name, such as `Comma`. On the dictation
  keyboard the mode is `wda key 'Mode: Polished'` (the name shows the mode it has now), which opens its tray; then
  `wda key Raw` picks Raw.
  `wda swipe QUERY` swipes a row to the left, to show its Delete button.
  `wda path X,Y X,Y …` slides one finger through those points, in points (not pixels), such as a word typed by swipe.
  `wda held SPEED X,Y X,Y …` holds one finger still at the first point for 0.6 s, then slides it through the others at
  SPEED points a second, such as the cursor from the space bar.
  `wda set QUERY VALUE` gives a picker wheel a value, as the wheel shows it, such as `'8 sec'`.
  `wda look light|dark` sets the iPhone's appearance, and `wda look '?'` prints it. Put it back to what it was.
  `wda keyat NAME` and `wda where QUERY` print the middle of a key or an element, in points.
  `wda dismiss` closes every question of iOS on the screen and prints what each said.
- `shot NAME`: a screenshot to `$out/NAME.png`. Works in the simulator too.
- `open_app ARGS`: start the app afresh with the test page (`-testPage`, always given) and these launch arguments, such
  as `-testInput`. It never shows the setup.
- `wda launch "$app"` starts the app with no launch arguments. On a fresh install (or after `-testReset`) it shows the
  setup, the first-run steps, not the home screen. The home screen shows as the person sees it only after the setup
  was left or finished. A `--then` file that wants the home screen first taps `wda tap "name == 'setupLater'"` once.
  That choice is kept until the next `-testReset`.
- `app_log`: copy the app's `Documents/*.txt` into `$out`.
- `wait_log TEXT SECS`: wait until a line of the app's log has TEXT, or fail.
- `use_keyboard [TEXT]`: with a text field focused, switch to the dictation keyboard. It checks that TEXT (default
  "Polished") shows, and opens the keyboard again when WebDriverAgent cannot see into it.
- `ios15 ARGS`: iFizBox's `ios` tool for the test iPhone, such as `ios15 file ls`.
- `say MSG` and `fail MSG`: print a line, or print FAILED and stop.

Variables: `$app` (the app's bundle ID), `$input` (the test input: `ribbon-sample.wav`, or `test-input.wav` with
`--wav`), `$out` (the output folder), `$device` (`iphone` or `sim`), and `$group` (the App Group the app reported).

On the simulator only `ui` and `shot` work. There is no WebDriverAgent there, so no `wda` and no `ios15`. The
simulator has no number for free memory, so the app's log says "0 MB free" there. When testing the keyboard in Contacts,
do not terminate Contacts, or iOS refuses to link the keyboard's old process and Apple's keyboard stays.

An example. It opens the app with the test input, focuses the field, switches to the keyboard, types, and waits for
the log:

    open_app -testInput "$input"
    wda tap "name == 'tryField'"
    use_keyboard
    wda key 'Comma'
    wait_log "test input $input" 90

Run it with `tools/device-test.sh --then FILE`.

A long wav given with `--wav` makes the script's own test-input check wait for the whole wav (`OWL_INPUT_WAIT`, 90 s
by default). To test with one, build first with `OWL_TEST_WAV=FILE ios/build.sh --device`, then run with `--no-build`,
and use `open_app -testInput test-input.wav` in the `--then` file.

The lit Lock Screen goes dark after a few seconds, and a tap there only wakes it. So press `ui lock-button`, then tap
by position at once with `ui tap X Y`.

## VoiceOver on the test iPhone

`journal/2026-12-29-T23-voiceover-on-iphone/voiceover.sh` is a `--then` file that turns VoiceOver on, moves it with its own flicks and double taps, and reads what it speaks from the Caption Panel in screenshots. Its head has the commands and PARTS (`screens keyboard undo full`, and `cancel` with a minute of speech). The models must be on the phone, from a `--keep` run. Its functions, for reuse in a `--then` file: `captions on|off`, `speak`, `quiet`, `twice` (a double tap), `heard NAME SECS`, `during`, `walk` (flicks to the right) and `screen`.

- It always turns VoiceOver and the Caption Panel off, also after a failure, as its exit trap does. Do the same in any file of your own.
- Send one gesture per `wda` or `ui` call. Several in one call come out garbled.
- The phone's log hides the spoken text ("<private>"), so the Caption Panel is the source.
- The Caption Panel scrolls long phrases, so only a part of them is read.

## An older iOS in the simulator

iOS 18.5 runs in the simulator on the desktop. iOS 17.5 needs extra fixes to start there (T15, see
`journal/2026-12-28-T15-ios17-look/`). Nothing of either is kept installed; the devices, runtimes and downloads are deleted
after the check. The steps and scripts are in `journal/2026-12-28-T14-older-ios-look/` (section "How to repeat" in its
README.md). For a look change with the keyboard open, use `journal/2026-12-28-T19-balloon-on-ios18/look-change.sh`.

## 3. Signing

There are two routes.

### (a) The test iPhone

`ios/build.sh --device` signs the app and the dictation keyboard with iFizBox's existing ad hoc profile. The files are
in `~/.local/share/ifizbox-rig/sign` (`cert.pem`, `key.pem`, `app.mobileprovision`), and zsign, the signer, is
`~/.local/share/ifizbox-rig/zsign`. Nothing secret is in this repo, and nothing new is made in the Apple account. The
profile has the explicit App ID `com.ryha.sideload`, lists the test iPhone, and has the App Groups
`group.com.ryha.sideload.1` to `.5`.

iOS checks the `application-identifier` entitlement against the profile, not the bundle ID in Info.plist. So the app
and the keyboard both sign with the profile's App ID, and each keeps its own bundle ID (`com.ryha.openwhisprlocal` and
`com.ryha.openwhisprlocal.keyboard`).

`ios/device_sign.py` writes the entitlements: the profile's App ID and team, one of its App Groups (`OWL_TEST_GROUP`,
else the profile's last by name), the app's keychain group, and `get-task-allow` false, as the profile has it. It
leaves out the rest of what the profile allows, such as its raised memory limit. So a test gets what a user's own
signature gets, and the memory numbers are honest. It also sets `OWLTestBuild` in both Info.plists, which
`TestInput.swift` needs.

Other routes, and why not:

- The wildcard profile `com.ryha.*` has no App Groups.
- App Store Connect's API can switch App Groups on for an App ID, but it cannot create or assign a group. A profile
  made that way has an empty list of groups.
- A free Apple ID was not needed.

### (b) The person's phone

It gets only the unsigned IPA, `ios/build.sh` (the default, `--unsigned`). iFizBox signs it on the phone.

### The iFizBox route, checked once

On 2026-12-25 iFizBox (1.6.0) signed and installed the unsigned test app on the test iPhone. The team's
`com.ryha.sideload` profile was imported first, the kind of profile the person's phone uses. iFizBox's log said
`Group fix: group.com.ryha.openwhisprlocal -> the app's own folder`, the trap in section 4. The test app and the
dictation keyboard both showed `group.com.ryha.sideload.5`. The test app showed the time the keyboard opened ("not
yet" before), so the group was shared. Pictures: `journal/2026-12-25-T4-device-test-rig/ifizbox-*.png`.

To do it again:

1. Build with `ios/build.sh`.
2. Push the IPA into iFizBox's Documents: `ios fsync --app=com.ryha.ifizbox push`.
3. Open `ifizbox://myipas?file=<name>.ipa`, tap Install, then Confirm.

An `ifizbox://install?url=http://<this machine>:<port>/...` link did not work here. After Install Anyway, no request
reached the server. The cause is not found: this machine's firewall, or the phone's local network permission.

iFizBox holds one signing identity. The test iPhone's is a free Apple ID used by iFizBox's own tests, and it answers
"Sign In Needed" for a new app. So the identity is swapped for the run:

1. Export it first: `signing.export` over Web Inspector (`pymobiledevice3 webinspector cdp`).
2. Import the team's: `signing.import`.
3. Import the original again afterwards.
4. Delete our IPA (`library.delete`) and its record (`signing.forget`).

The exported file is a private key. Keep it out of the repo, and delete it.

## 4. How the App Group is found

`Sources/Shared/AppGroup.swift` tries these in order, and uses the first one iOS gives a container for. The app
and the keyboard use the same order.

1. `ALTAppGroups` in Info.plist. AltStore and SideStore list their renamed groups there.
2. The groups in `embedded.mobileprovision`: the keyboard's own copy if it has one, else the containing app's, since
   zsign embeds the profile only in the app.
3. `group.com.ryha.openwhisprlocal`.
4. `group.<bundle ID>` of the app.

The profile's groups come before our own name on purpose. In an app iFizBox signed, a group the profile lacks is
mapped into the app's own container (iFizBox's "group fix"). The keyboard does not get that fix, so the app and the
keyboard would not share. See iFizBox's `docs/signing.md`, "App Groups".

Rules for later code:

- Keep files in `AppGroup.folder` (the `OpenWhisprLocal` folder in the group), never beside it.
- Start every key in `AppGroup.defaults` with `AppGroup.keyPrefix` (`owl.`).

Other apps signed with the same profile can have the same group, so these rules keep our data apart from theirs.

## 5. The test input, the reset and clean-up

- `-testInput NAME` (a launch argument) plays a wav from the app bundle in place of the microphone. It works only in a
  `--device` build, which has `OWLTestBuild`. A build for people ignores it. `TestInput.buffers(of:)` gives the
  wav as float buffers in real time, as the microphone would.
- `-testPage` (a launch argument, test builds only) shows the test page in place of the home screen's upper part: the field `tryField`,
  the App Group the app found, and when the keyboard last opened. `open_app` always passes it.
- `-testHome NAME` (a launch argument, test builds only) shows the home screen in one state, for pictures: `nothing`,
  `downloading`, `ready`, `failed`, `microphone-on`, `recording`, `writing`, `meeting` or `meeting-paused`. It skips the
  first-run setup. In the simulator, `x86sim`'s `launch --terminate-running-process BUNDLE -testHome NAME` gives a
  picture of each state. `ios/README.md`, "The home screen".
- `-testTrip NAME` (a launch argument, test builds only) shows what covers the app while the keyboard has it open, for pictures: `starting`, `cleaning`, `text-ready`, `returning`, `swipe-back`, `swipe-back-host` or `failed`. `-testTripMoment SECONDS` holds the go-back picture (`SwipeBackPicture`) still at that time in its 4 s loop.
- `-testMeetings NAME` and `-testRecent NAME` (launch arguments, test builds only) show the Meetings and Recent screens
  in one state, for pictures: `empty`, `problem`, `recording`, `paused` or `list` for Meetings, and `empty`,
  `dictations`, `recordings` or `working` for Recent. Give either with `-testHome ready`, which skips the setup. Then
  open the screen with a tap on `openMeetings` or `openRecent`. `journal/2026-12-29-F37d-meetings-recent/simulator.sh`
  takes them all.
- `-testSetup NAME` (a launch argument, test builds only) shows one step of the setup in one state, for pictures:
  `welcome`, `microphone`, `microphone-off`, `keyboard`, `keyboard-on`, `waiting`, `stopped`, `try-it`, `unpolished` or
  `landed`. It skips what would bring the state about. `journal/2026-12-29-F37c-hex-setup/simulator.sh` takes them all.
  `ios/README.md`, "The first-run setup".
- `-testDarkKeyboard` (a launch argument, test builds only, and `-testPage` too) adds a field `darkField` that asks for
  a dark keyboard, whatever the iPhone's own look.
- `-testFreeSpace BYTES` (a launch argument, test builds only) makes the setup think the iPhone has this much free
  space, to see the "not enough free space" message.
- `-testSpeechHangs` (a launch argument, test builds only) makes the first transcription after the launch never return,
  to see the limits end it and the recording be kept in Recent (`ios/README.md`, "The dictation session").
- `-testFinishHangs` (a launch argument, test builds only) makes the first search for a meeting's speakers after the
  launch, and the first request to the Summary model, never return, to see the limits let them go (`ios/README.md`,
  "Meeting mode").
- `-testKeyboardInput NAME` (a launch argument, test builds only) makes the dictation keyboard record the wav NAME from
  the app bundle in place of its microphone. Open the app once with it: the name is the App Group key
  `owl.test.keyboardInput`, read by `TestInput`, and it lasts until the next `-testReset` or an empty NAME.
  `ios/README.md`, "Recording in the keyboard". The microphone's web page runs beside the wav
  (`KeyboardTestCapture.swift`), so that the keyboard's memory is that of a real take. The words still come from the wav.
- `-testKeyboardCleanup fails`, `missing` or `dies` (a launch argument, test builds only). `fails` makes each cleanup in
  the dictation keyboard fail, to see the raw text and the hint. `missing` acts as an iPhone without Apple Intelligence:
  until the person picks, Polished uses Text Edit 0.8B in the keyboard where it fits, else opens the app when a Text Edit
  model is downloaded (`PolishedCleanup.standard`). `dies` ends the dictation keyboard in the middle of its cleanup, as iOS
  does over its memory limit. iOS then shows its own keyboard; pick ours again and the raw text goes in. It lasts until
  the next `-testReset`, or until the app is opened with another word in place of these (any other word, such as `works`,
  turns them off).
- `-testKeyboardSpeech apple` or `ribbon` (a launch argument, test builds only). `apple`: Ribbon 1 loads 10 minutes
  later in the dictation keyboard, so Apple's speech recognition gets the takes that end before it
  (`KeyboardAppleSpeech.swift`). `ribbon`: as if Apple had no speech files for the language. Either lasts until the
  next `-testReset`, or until the app is opened with another word in place of these. `apple` is used by
  `journal/2026-12-29-B13a-apple-speech-while-loading/iphone.sh`.
- `-testKeyboardProblem NAME` (a launch argument, test builds only). Ribbon 1 has that problem in the dictation
  keyboard: `notHere`, `didNotLoad`, `setAside`, `memoryWarning` or `noRoom` (`KeyboardDictation.RibbonProblem`). Two more
  names, `lowMemory` (as if iOS left the keyboard 20 MB) and `shutMicrophone` (a microphone that never opens), always
  open the app, with the reason in the log (`Dictate opens the app: ...`). It
  lasts until the next `-testReset`, or until the app is opened with another word such as `none`.
- Darwin notifications `com.ryha.openwhisprlocal.test.keyboard-microphone` and
  `com.ryha.openwhisprlocal.test.keyboard-sample` (test builds only) switch the dictation keyboard between its
  microphone and the bundled sample wav while the app runs (`TestInput.switchKeyboardInputIfAsked`).
  Send one with `pymobiledevice3 notification post --udid UDID NAME`.
- `-testAppleSpeech NAME` (a launch argument, test builds only). Shows the row for Apple's speech files in one state, for
  pictures: `absent`, `downloading`, `installed` or `failed`. The Simulator has no SpeechTranscriber, so without it the
  row is hidden there. Used by `journal/2026-12-30-B13c-apple-speech-row/simulator.sh`.
- `-testCleanupSet` (a launch argument, test builds only) cleans up each line of `Documents/cleanup-set.tsv` through the same
  code as a take, for the self-correction set. `tools/cleanup-score.sh` builds, installs and runs it in the app and in the
  keyboard, and writes `scores.md`. The keyboard's model is warmed 3 s before each transcript, as a take does.
  `docs/research/self-corrections.md`.
- `tools/cleanup-score.sh --small` runs the set with Text Edit 0.8B in place of 2B. The keyboard then cleans up with
  0.8B too, in place of Apple's model. Without `--small` the app uses 2B and the keyboard uses Apple's model.
- In a test build the dictation keyboard logs `memory peak N MB` in the speech category each time its peak rises by 2 MB
  or more (`MemoryPeak.swift`). A Text Edit cleanup also logs its `highest memory`. The F46 script
  (`journal/2026-12-30-F46-polished-in-keyboard/iphone.sh`) prints the highest of each keyboard at its end.
- The real capture (F2) must ask `TestInput.wav` first. When it is set, it reads `buffers(of:)` and leaves the
  microphone alone.
- `-testReset` deletes our folder in the App Group, the `owl.` keys, the app's Documents (its log) and the meetings
  (`Application Support/Meetings`) at launch. With `-testKeepModels` too, the group's `Models` folder stays. What it
  could not delete is listed in `Documents/test-reset-failed.txt`, which the script copies. It works in test builds
  only. iOS keeps an App Group after its apps are uninstalled, so a setting or a recording would outlive the test.
  The script runs `-testReset` before the test and again in clean-up.
- `-testDamageRibbon` (a launch argument, test builds only) deletes one file of the downloaded Ribbon 1 at launch:
  `Encoder.mlmodelc/weights/weight.bin`. When a session then starts, the app's log says "Ribbon 1 is damaged and has
  to be downloaded again: Encoder.mlmodelc", and Models offers Download Ribbon 1 again. Nothing outside the app can
  delete from the App Group on iOS 27 (pymobiledevice3's `core-device remove-file` says it is not supported), so the
  test is done in the app. If the file could not be deleted, the reason is in `Documents/test-damage-failed.txt`, which
  the script copies. The example is the last part of `journal/2026-12-28-F16-model-residency/iphone.sh`;
  `ONLY=damaged` in the environment runs just that part.
- A memory warning: `pymobiledevice3 notification post --udid UDID com.ryha.openwhisprlocal.test.memory-warning`. A test
  build then does what it does when iOS warns it, and the dictation keyboard on screen gets it too. iOS 27 refuses to
  send a real one from Linux (CoreDevice's `sendmemorywarningtoprocess` fails with error 2). For a real warning, use
  `-testFreeMemory` below.
- `-testFreeMemory MB` (a launch argument, test builds only) fills the app's memory at launch with random data, until iOS
  allows only MB more. It stays full until the app is closed. It logs `test: filled …` and the lowest free memory
  (`test: N MB free at the least`). Near the limit iOS sends real memory warnings, which is the way to get a real one.
- Clean-up (unless `--keep`) resets, uninstalls the app (which takes its dictation keyboard with it), and checks that
  no `OpenWhisprLocal` folder is left in the App Group. Other apps' data in the group is not touched.
- A real microphone recording must be kept in `AppGroup.folder` or the app's own container, so that clean-up
  deletes it.

## 6. Gotchas

- WebDriverAgent gives positions inside a third-party keyboard from the keyboard's own corner, so `wda tap` misses
  there. Use `wda key NAME`, which corrects for it.
- About every second time, WebDriverAgent sees nothing inside the dictation keyboard until it is opened again.
  `use_keyboard` does that.
- Apple's own keyboard has a key named Dictate too. After a dictation keyboard is killed, iOS shows its own, so
  `wda seen Dictate` is true for the wrong keyboard. Pick ours again before a take, as the F46 script does with
  `pick_keyboard 'OpenWhispr Local'`.
- A tap in the middle of a Settings row does not flip a switch. Use `wda on QUERY` to turn a switch on, and
  `wda off QUERY` to turn it off. Both tap near the switch.
- Just after an install, the `App-prefs:<bundle ID>` link stops at the Apps list, because Settings does not know the
  app yet. The script retries.
- Links into General > Keyboard (`App-prefs:` with that path) don't work on iOS 27. Go through the app's own page and
  tap Keyboards.
- `App-prefs:WIFI` opens the Apps list on iOS 27. Start `com.apple.Preferences` with `wda launch` and tap
  `name == 'com.apple.settings.wifi'`.
- Settings' own search field moves and is unreliable as a test field. The test page has the field `tryField` instead.
- Removing the app removes its dictation keyboard from the list. Reinstalled right away, the keyboard's switch was
  still on, with Full Access off.
- A silent stretch of over 30 minutes with no `ui`, `wda` or `ios15` command makes the lock stale.
- The lock is taken without `AGENT_SLOT`, and as `owl-<ID>-<process ID>`, where ID is the branch name after `task/`.
  iFizBox's `ui-release.sh` frees locks by slot number and by task ID. Without `AGENT_SLOT` a slot number cannot match,
  and the `owl-` prefix keeps the task ID from matching iFizBox's own tasks: the likely cause of the T1 lock vanishing
  twice (not confirmed). The process ID is there because `ui-15.sh` lets the same name in twice, and the first run to
  end freed it under the other.
- A run killed outright (`kill -9`) leaves its lock until it is stale (30 minutes), and the next run waits for that. To
  free it sooner, only when that process is gone:
  `sh ~/repos/iFizBox/tools/ui-15.sh unlock owl-<ID>-<process ID>` (the "waiting" line shows the name).
- Never put files in the App Group with `ios file push`: the folders it makes belong to root, and the app cannot
  delete them or write in them. Let the app make its own files. (`ios fsync --app=...` into the app's Documents is
  fine.)
- To interrupt a session, use a 3-minute Clock timer: tap Start at screenshot pixel 1010 1464, and the ringing banner's X
  at 1033 175, with `ui tap`. Look at the screenshot first: Clock offers the last length used, and with a timer running
  Start is elsewhere. Siri is off on the test iPhone, so it cannot be used for this. The example script is
  `journal/2026-12-26-F8-warm-mic/interruption-test.sh`.
- A haptic can be checked without a hand, from the phone's system log. Use the real microphone, not the test
  input. Look for `muteHaptics: [doMute: 1`, since iOS logs `played feedback` for a muted haptic too. The example
  script is `journal/2026-12-28-T8-haptic-on-iphone/haptic-test.sh`.
- To see "Taking longer than usual…" over the dictation keyboard, pause the app (SIGSTOP) before Done. The message shows
  in the top row, not over the dots.
- iOS's question about the microphone stays on the screen when a run stops at it, also over a new install. Before it
  installs, the script runs `wda dismiss`, which closes any question of iOS left on the screen (it answers Don't Allow
  or Cancel). Then it uninstalls the app, because the answer counts for the next install until the app is removed.
  Downloaded models stay, as they are in the App Group (seen with Ribbon 1 and `--keep`). If the app could not be
  removed, the run stops.
- A WebDriverAgent left from a cut-off run can still run but no longer answer, and `ui up` does not start it again.
  When `ui up` fails, the script closes it (`ios kill com.ryha.wda.xctrunner`) and tries once more.
- WebDriverAgent drops a connection now and then. `tools/wda.py` asks once more, after 3 seconds, for what only looks
  (wait, text, seen and the like). It never repeats a touch, since the first may have landed.
- Two scripts at once under the same lock name break each other: the first to end releases the phone for both.
