# 2026-12-26 F20: the app has its icon on the home screen

The app shows its icon on the home screen. The icon is drawn in `ios/icon/icon.svg`, and two PNGs are rendered from it.

## What was done

- `ios/icon/AppIcon60x60@2x.png` (120 px) and `ios/icon/AppIcon60x60@3x.png` (180 px): rendered from `icon.svg` with
  rsvg-convert, then the alpha channel removed with ImageMagick (`-alpha off`).
- `ios/Bundle/App-Info.plist`: `CFBundleIcons` > `CFBundlePrimaryIcon` > `CFBundleIconFiles` = `AppIcon60x60`.
  comeover uses the older top-level `CFBundleIconFiles` key; this uses `CFBundleIcons` as the task asks.
- `ios/build.sh`: copies both PNGs into the app.

## How it was checked

- 2026-12-26: `ios/build.sh --unsigned` made an IPA that holds both PNGs, and its Info.plist names `AppIcon60x60`.
- Installed on the iOS Simulator (iPhone 18 Pro, iOS 27.2) with iFizBox's `tools/ui-sim.sh`. The icon shows on the
  home screen, see `journal/2026-12-26-F20-app-icon/home-screen.jpg`.
- The name under the icon is cut to "OpenWhisp…". The display name "OpenWhispr Local" was not changed, as it is
  outside this task.
- `tools/check.sh` passed, with the iOS compile.
- The app was removed from the simulator afterwards. The simulator was left booted.

## Not verified

- The icon on a real iPhone. Not tried: the task's check is the simulator.
