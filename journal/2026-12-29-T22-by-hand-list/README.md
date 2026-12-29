# T22: the "Try these by hand" list has 8 checks

The runner's "Try these by hand" list had 11 checks, and F41 added one, so 12. The limit is 10. Now it has 8 checks. The runner has no command to edit single checks, so its notes file (`.runner/outcome/by-hand.json`, not in git) was edited by a small script, as T7, T11, T16, T20 and T21 did. No app code changed.

## What became of each check

| Check | Now | Why |
|---|---|---|
| F40 "the keyboard opens on iOS 17 to 26" | Dropped | Run here in the Simulator on iOS 26.0 and 18.5, passed. iOS 17 and 26.1 to 26.5 were not run, see Not verified. |
| F40 "Polished on an iPhone without Apple Intelligence" | Moved to T25 | A runner can do it on the Test iPhone by turning Apple Intelligence off in Settings and on again. It could not be done here: the iPhone was off USB from 09:35, then an iFizBox task had it, then T23 had it for about an hour. T25 is queued for the same iPhone and the same setting. Since F41, such an iPhone opens the app when it has a Text Edit model, so the check now covers both cases. |
| F41 final build on the Test iPhone | Dropped | Already queued as T25, which a runner does. |
| F37b hear the Settings pages with VoiceOver | Merged into F35b | It is the same check by ear as F35b, one sitting. |
| T3, T1, F2, F8, B6, F38, F36b | Kept unchanged | T3 sites block this machine; T1 real iPhone 18 Pro; F2 real voice; F8 real phone call and Siri; B6 the person's own iPhone; F38 Bluetooth headset; F36b own finger and hearing the clicks. |

## Older iOS in the Simulator

The test app was built with `ios/build.sh --device` from this branch, with main merged in up to F41 (703d12b). It ran on two temporary Simulator devices: iPhone 17 Pro on iOS 26.0 (23A343), and iPhone 15 Pro on iOS 18.5 (22F77).

iOS 26.0 is the first with FoundationModels. iOS 18.5 has no FoundationModels framework at all (looked in the runtime), so it is the case where a link that is not weak would stop the keyboard from starting.

`older-ios.jpg` shows them, left to right: iOS 26.0 keyboard open, iOS 26.0 after typing and Dictate, iOS 18.5 open, iOS 18.5 after typing and Dictate.

On both: the app opens, and the keyboard opens with Full Access on. "?" and "," land in the field. Dictate brings iOS's question to open the app, since there is no microphone permission or model in the Simulator. The keyboard's process ID stayed the same from open to after Dictate (6214 is iOS 26.0's and 6859 iOS 18.5's, with Full Access on), so no crash.

On iOS 18.5 the first try at typing did nothing: SpringBoard was not answering for some seconds. The second try, with the same keyboard process, worked.

## How to repeat

- **iOS 26.0:** `x86sim runtime fetch 23A343` downloads and unpacks the runtime. Its library cache builder is then killed (SIGKILL) by the runner's 8 GB per process limit, as in T20. The cache was built on rycs instead, as T14 and T19 did for 18.5, copied back and fitted with T14's `inodes.py`. It works for iOS 26 too.
- **iOS 18.5:** T14's steps with B3's corrections. 7zz leaves empty files in place of the five links, so make them with `ln -sf`. gdmf.apple.com was asked with its certificate checked, using `ca-bundle.pem` (no `curl -k`). SHA-256 matched.
- **Timing:** rycs was at load 80. The first build took over 15 minutes and was cut off by the task's own time limit. The second took about 8 minutes, and the one for 18.5 about 2.
- **Settings:** `App-prefs:<app>` only opens Settings' first page in the Simulator, so go General > Keyboard > Keyboards. Row names have ids on iOS 26 and labels on iOS 18. Full Access is set with `set-value`; a tap does not flip it.
- The script `older-ios-sim.sh` was put together from the commands that worked. It was not run whole after its last change.

## State

Both Simulator devices, both runtimes with their translated code, and the downloads and the folder on rycs are deleted. The Simulator lock is free.

The Test iPhone was not touched.

## Not verified

- The kept checks.
- iOS 17 (T15 shows it needs five more fixes to start; same code path as 18.5).
- iOS 26.1 to 26.5.
- A real iPhone on any of these.
- A dictation or cleanup on iOS 26 (no model or microphone in the Simulator).
- That the runner shows the shorter list. It does so only after T22 lands.
- Polished with Apple Intelligence really off: T25 does it.
