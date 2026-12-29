# Before iOS 26, the balloon over a pressed mark is as light as Apple's, also after the iPhone's look changes while the keyboard is alive

Result: B10 is fixed for iOS before 26. The balloon over a pressed mark of the dictation keyboard now uses the right
grey for the iPhone's look, also when the look changes while the keyboard's process is still running. Checked on a real
iPhone 7 with iOS 15.8.8, using T18's test app. The check failed on main and passes after the fix.

## Device

- iPhone 7, iOS 15.8.8, the same phone as T18.
- The test app from T18's harness, with the keyboard built from the app's real `ios/Sources/Keyboard/KeyboardKey.swift`.
  I added a row of dots to the harness's strip, so anything that shows through the balloon is visible.

## The bug

Found by T18, follows B3. In a field that asks for a dark keyboard, before iOS 26 the balloon took its grey from
`UIScreen.main`'s look. In a keyboard process that look stays as it was when the process started.

Balloon / background, before the fix (the check fails on main):

- Started dark, keyboard alive, then light: 107 / 43 became 107 / 104. Nearly invisible.
- Started light, keyboard alive, then dark: 148 / 104 became 148 / 43. Too light.

## The fix

File: `ios/Sources/Keyboard/KeyboardKey.swift`.

- Before iOS 26 the dark balloon is white at 0.3 see-through, so it follows the background without asking for the look.
- While the balloon shows, the keyboard's rows get a mask with a hole in the balloon's shape (`BalloonHole`). The strip,
  the dots and the key do not show through. The hole fills again as the balloon fades.
- The see-through balloon has no shadow, since the shadow would show through. There is only one balloon at a time,
  because two would add up where they overlap.
- Light balloons and iOS 26 and later are unchanged by the code.

Balloon / background, after the fix (the check passes): 107 / 43 started dark, 149 / 104 then light, 149 / 104 started
light, 107 / 43 then dark. Apple's, measured in T18: 107 / 43 for dark and 150 / 104 for light.

Pictures: [before.png](before.png) and [after.png](after.png). Both are laid out the same way. Top left: started dark.
Top right: then switched to light. Bottom left: started light. Bottom right: then switched to dark.

## Also looked at on the phone

- A light keyboard's balloon looks as before.
- Nine quick taps on neighbouring marks: all nine typed in order, only the last balloon was left, and the rows were
  whole again one second later. (The typed text read "??.?!.?!.?!": the leading "??" came from the earlier held
  presses.)

## Checks

- `tools/check.sh` passes, including the build of the app.
- Tried and failed: copying the new harness build over the old one with `cp`. The keyboard then did not start, and iOS
  fell back to Apple's keyboard, probably because the binary was overwritten in place. Removing the app first and then
  copying it fixed this. After a reinstall, pick the keyboard again: hold the globe and drag to its name.

## Put back

- The test keyboard, the app and its data are removed.
- The look is dark again, as before.
- The phone's global settings file is identical to before.
- The lock is released.

## Not verified

- The full app on iOS 17 or 18. No such iPhone is here, and the iOS 18.5 Simulator is no longer installed. The harness
  has the same key code, but a simplified layout.
- iOS 26 and later were not run. Their values are unchanged.
- The fade back of the rows was not filmed. Only the state before and after was.
