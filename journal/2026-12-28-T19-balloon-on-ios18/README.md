# On iOS 18.5 in the Simulator, the balloon over a held mark stays clearly lighter than the background after the iPhone goes from dark to light

Result: T19 is the check B10 skipped. On iOS 18.5 the balloon over a held mark of the Dictation keyboard stays clearly
lighter than the background after the look changes from dark to light, with the keyboard open. With the key code from
before B10, iOS 18.5 shows the same fault as iOS 15.8.8 did, so the check can see it. No app code changed.

## Device

- Where: the iOS Simulator on the Linux desktop. Model iPhone 15 Pro, iOS 18.5 (22F77).
- The real app and the Dictation keyboard, built with `ios/build.sh --device`. Full Access on.
- The test page's field that asks for a dark keyboard (`-testDarkKeyboard`).
- `look-change.sh` holds "?" and takes a picture, changes the look with the keyboard open, and holds it again. The
  keyboard's process ID was the same before and after each change.

## Measured

Balloon / background, grey 0-255:

- Before B10: the same app built with `KeyboardKey.swift` from before `ac4439d`. Built only for this check, thrown
  away, not committed.
  - Started dark: 107 / 43.
  - Then light: 107 / 102. This is the fault.
  - Started light: 148 / 102.
  - Then dark: 148 / 43.
- Current code:
  - Started dark: 107 / 43.
  - Then light: 148 / 102.
  - Started light: 148 / 102.
  - Then dark: 107 / 43.

Picture: [balloon.png](balloon.png). Top row is before B10, bottom row is now. Left to right: started dark, then light,
started light, then dark.

## How to repeat

T14's steps with B3's corrections worked again: `journal/2026-12-28-T14-older-ios-look/` and
`journal/2026-12-28-B3-dark-balloon-older-ios/`. About 20 minutes in all.

- `x86sim start owl-ios18` boots the runtime. Then `x86sim --phone owl-ios18 wait home`.
- `look-change.sh OUT`, then `measure.py OUT`.
- `x86sim runtime delete 22F77 --all` removes the runtime and its translated code.

## Failed on the way

- `boot` is not an x86sim command. It is `start`.
- The first pick of our keyboard fell back to Apple's, because its process was still starting. The second pick worked.
- The app stopped once with SIGTRAP soon after its second launch. It ran again after a relaunch. Not looked into. It may be
  the free-memory crash in the Simulator that T14 and T16 describe.
- `gdmf.apple.com` was asked without checking its certificate (`curl -k`). The archive came over checked HTTPS from
  `updates.cdn-apple.com`, and its SHA-256 matched the one in the answer.

## Machines

- This desktop ran the check.
- The other Linux machine (rycs) only built the library cache.
- Not used: Test iPhone (iOS 27), iPhone 7 (iOS 15, where B10 was checked), the MacBook (off limits), the NAS and the
  Windows VM (cannot run iOS).

## Put back

- The Simulator device, the runtime and the downloads are deleted.
- The folder on the other machine is deleted.
- The Simulator lock is free.

## Not verified

- A real iPhone on iOS 17 or 18. None is here. The Simulator runs Apple's own iOS and keyboard, so no person is asked.
- iOS 17 was not run. T15 shows it needs five more fixes to start. There it gave the same keyboard values as iOS 18.5.
- iOS 26 and later were not run.
