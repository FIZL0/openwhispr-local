# C3: one set of building blocks for the app's screens

The app had three filled buttons (`SetupPrimaryButton`, `CardPrimaryButtonStyle`), two small buttons
(`SettingsPillButtonStyle`, `CardSmallButtonStyle`) and two small prints (`SettingsNote`, `CardNote`). Now there is one
set, all in `ios/Sources/App/Look/CardPieces.swift`: `CardPrimaryButtonStyle`, `CardSmallButtonStyle` and `CardNote`.
The look of the screens is meant to stay the same.

## What changed

- `CardSmallButtonStyle` got `isInRow` and `color`.
  - `isInRow` gives the old pill's measures: 30 pt high instead of 32, the title on one line, and a 7 pt extra hit area
    instead of 6.
  - `color` makes the trash button on a model row red. It stays a pill. The destructive role is not used, because it
    would drop the pill.
- The Card names were kept rather than renamed, to keep the diff small for other tasks working at the same time.
- `Onboarding/` and `Settings/` changed to use the set; Meetings and Recent already did.

Main moved on before the task closed: it changed a note in `ServerView.swift` (merged, as a `CardNote`) and added two
filled buttons in `Session/SwipeBackView.swift`, which now use `CardPrimaryButtonStyle` too. The pictures below were
taken before that merge; after it `tools/check.sh` was run, and no new pictures.

## Checked in the Simulator

Pictures were taken in the iOS Simulator (iOS 27.2, light, default text size) with `simulator.sh` in this folder, on the
`ios/build.sh --device` build. `compare.sh` compares them with the status bar left out. The contact sheets are `before.jpg` and
`after.jpg`.

- 11 of 15 pictures differ by 0 pixels.
- `meetings-list` differs only in the two spinners.
- `setup-landed` differs only in the blinking text cursor.
- `setup-welcome` differs by under 1 pixel of anti-aliasing.
- `settings-Models` differs only because Speaker labels had been downloaded in between. A separate `-installed` picture,
  with the model downloaded to show the trash button, is identical before and after. It was taken with a short script
  that taps Models, then Download Speaker labels. It is not kept.

The app was uninstalled from the Simulator and the Simulator was shut down.

`tools/check.sh` was run on this branch before closing the task.

## Not verified

- The dark look and the largest text sizes were not pictured. The styles' colours and fonts are unchanged.
- How a button looks while pressed. It was not pictured.
- The two buttons of the swipe-back screen (added on main meanwhile): compiled, not pictured. Their style is the one
  the setup pages use.
- The Test iPhone was not used. This is a layout check only, and the Simulator shows it.
