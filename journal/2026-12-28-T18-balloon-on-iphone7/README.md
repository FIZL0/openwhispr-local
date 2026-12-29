# On a real iPhone 7 (iOS 15.8.8), B3's balloon colours are right when the keyboard starts fresh; a look change while it runs gives the wrong grey

Result: B3's balloon colours are right on a real iPhone with iOS 15.8.8 when the keyboard starts fresh. The check
also found a bug, filed as B10: the balloon uses the wrong grey after the iPhone's look changes while the keyboard's
process is alive. Not fixed here (this task is only the check).

## Device

- iPhone 7, iOS 15.8.8. This is `ssh 7`: jailbroken, and it belongs to iFizBox's tests (see its docs/iphone7.md).
- The app needs iOS 17, so it cannot run there whole.
- So the check uses `harness/`: a small light app with a dark-keyboard field, plus a keyboard extension built for iOS 15.
  The extension is compiled from the app's real, unchanged `ios/Sources/Keyboard/KeyboardKey.swift`. Its layout is
  simplified: the top row shows the looks iOS reports, an empty strip, then the globe and six marks.

## Looked at and not used

- Test iPhone: it is on iOS 27.0.1, so it does not show the look from before iOS 26.
- iPhone 4S: it did not answer, and it has iOS 6.
- The MacBook: agents may not use it.
- Steam Deck and the work laptop: they did not answer.
- NAS and the other Linux machines: no iPhone that helps. The T490 is only where the iPhone 7 is plugged in.
- The Windows VM: it runs no iOS.
- The iOS 18.5 Simulator: B3 used it already, and it was removed afterwards. It can be set up again with T14's steps.

## Measured

Balloon / background, in a dark-keyboard field:

- Light iPhone, keyboard fresh: ours 148 / 104, Apple's 150 / 104.
- Dark iPhone, keyboard fresh: ours 107 / 43, Apple's 107 / 43.
- Started on dark, then switched to light, keyboard still alive: ours 107 / 104. The balloon is nearly invisible. It was
  still so 15 s later.
- Started on light, then switched to dark, keyboard still alive: ours 148 / 43. Visible, but too light (Apple's is 107).

Picture: [balloon.png](balloon.png). Top row: light iPhone, bottom row: dark. Left: ours, keyboard fresh. Middle: Apple's.
Right: ours, after the look changed with the keyboard alive.

## Signals

The balloon reads `UIScreen.main.traitCollection`. In a keyboard process that keeps the look it started with. Every other
look signal logged was stale too: the window scene, its screen, `UITraitCollection.current`, and a new view or window.
Only the window, the view and its parent follow the field. That is the cause of B10.

## iOS 26 and later

Not affected, from the code, not run here: there is one dark balloon grey there, whatever the iPhone's look.

## How to repeat

1. Run `ios/build.sh` once, so `ios/build/resource` and libshim exist.
2. Run `harness/build.sh OUT`. The build needs `-runtime-compatibility-version none`, because the Linux toolchain lacks
   the iOS 15 compatibility libraries.
3. Take the lock: `~/repos/iFizBox/tools/ui-7.sh lock ID`.
4. Copy `OUT/OWLBalloon.app` and the two `.xml` entitlement files to the phone.
5. On the phone, run `ldid -S<xml>` on each binary, copy the app to `/var/jb/Applications`, and run `uicache -p`.
6. In Settings > Keyboards, add "OWL balloon".
7. Open `owlballoon://x`.
8. `harness/press.sh ID X Y FILE` takes a screenshot while a point is held.
9. To start fresh, end the keyboard's process.

## Put back

- The keyboard is removed from the list, and the app and its data are deleted.
- The look is back to dark, and the lock is released.
- One difference is left in the phone's global settings file: the keyboard list (English, Emoji) is now written out,
  where before it was implied.
- iOS's one-time "Quickly Change Keyboards" hint was dismissed.

## Not verified

- The full app on a real iPhone with iOS 17 or 18. None is here, and the iPhone 7 cannot go past iOS 15.
  It needs a person who has such an iPhone.
- Whether iOS 17 and 18 keep the old look in the same way after a change. The iOS 18.5 Simulator is no longer installed.
  The check for B10 covers it.
