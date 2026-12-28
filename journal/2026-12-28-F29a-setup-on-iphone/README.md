# F29a: the setup on the iPhone

The setup ran on the test iPhone (iPhone 15 Pro, iOS 27), from a fresh install to polished text in the try-it field.
On one run the text came 2.2 s after Stop. Two download bugs were found on the way, and both are fixed.
The script is `../2026-12-28-F29-first-run-setup/iphone.sh`.

## What worked

- The setup screens needed no change. Open Settings lands on the app's own page. The keyboard step ticks itself.
  The try-it field opens with the keyboard up. Dictate works inside the app. Everything fits.

## Bugs fixed

1. After iOS closed the app for a changed switch, the download stayed at "Download stopped at 1.51 GB of 1.83 GB"
   until Try again. Every new user could hit it, as the setup sends them to those switches. Now it goes on by itself
   unless it was paused (see `ios/README.md`, `PartStore`).
2. Parts that landed while the app was closed were fetched again. Up to 55 of 71 parts were seen as completed in one
   relaunch. They were counted twice, so the screen said "2.02 GB of 1.83 GB". They now count as under way until iOS
   hands them over.

Both are in `ios/Sources/App/Settings`, outside the files the task named, because that is where the run led.

## Script fixes

- The Wi-Fi page is opened by tapping.
- `set -e` is ignored inside a tested `( )`, so the offline checks could not fail.
- The script handles an apostrophe in a query.
- Our keyboard is not an `XCUIElementTypeKeyboard`, so the script does not look for one.
- iOS keeps the keyboard's switch on over an immediate reinstall, so the script turns it off first.
- iOS closes the app when Full Access changes, so the setup then opens at its last step.

## Tried and failed

- The first run died. WebDriverAgent and the tunnel, started by another session, got signal 15 when that session
  ended. The phone was busy with other runs for long stretches.

## Checks

- `tools/check.sh` passes, with two new tests in `ModelDownloadTests`.
- The whole setup passed on the iPhone with `iphone.sh`. The pictures in this folder, a to s, are from that run.
- `pause.sh`: one model paused, the other not, then iOS closed the app for a changed switch. The paused one stayed at
  208.6 MB, the other went on by itself, and Resume went on with the first. This run came after one more line in the
  code for paused downloads; the whole setup was not run again after it, as it pauses nothing.
- The spec review found three cases where iOS and the stop mark could disagree at launch, all fixed. One of those
  fixes suspended a part twice, and Resume then did nothing: `pause.sh` showed it, and it is fixed too.

## Not verified

- Closing the app in the app switcher during a download. A slow swipe up from the bottom edge through WebDriverAgent
  did not open the switcher, so the app stayed open.
- Large text sizes and small iPhones.
- A real voice into the real microphone. The test input was used.
