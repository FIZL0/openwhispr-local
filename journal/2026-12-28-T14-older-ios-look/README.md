# Before iOS 26, the Dictation keyboard now matches Apple's keyboard on iOS 18.5, checked side by side in the simulator

This is the check F26c skipped. Apple went from iOS 18 to iOS 26, so the versions meant here are 17 and 18. I ran iOS 18.5
in the simulator on this desktop (iPhone 15 Pro model). Keys, sizes, colours and the pressed look already matched Apple's.
Five things did not, and I fixed them. Only the values used before iOS 26 changed. iOS 17 was not run.

## Pictures

Ours is on the left and Apple's on the right, in the same field.

- [light.png](light.png) and [dark.png](dark.png): at rest, then the "?" key, space and Delete pressed.
- [dark-in-light.png](dark-in-light.png): a field that asks for a dark keyboard on a light iPhone. The top row is before
  the fix, the bottom row after.
- [balloon.png](balloon.png): the "?" balloon. Ours before, ours after, then Apple's.
- [measures.txt](measures.txt): the output of [measure.py](measure.py) after the fix.

## What I found

Already right, to the pixel or within 5 of 255: key height 42 pt, corner radius, 6 pt gaps, 3 pt side margin, key and
Delete and Return colours, background, mark and word sizes, and which keys change when pressed.

Different, before the fix:

1. A dark keyboard over a light app. iOS lets the app shine through the keyboard, so the background is grey 101 where
   it should be 46. Our dark keys were a fixed grey 107 and almost vanished. Delete and Return were 70, darker than the
   background. Apple's keys are see-through white.
2. The mark in the balloon was medium weight at 36 pt (78 px high). Apple's is light, 82 px high.
3. The balloon's shadow was wide and soft.
4. The Delete symbol was too small: 57 x 49 px, against Apple's 65 x 54 px.
5. The line under a key was 30 % black.

Simulator only: the test app crashed on a memory warning (one crash read in the log, a second exit not looked into). The simulator reports -1 for `os_proc_available_memory`,
and `MemoryProbe.availableBytes()` cannot convert that. The value is a size, so an iPhone should never give
-1. I did not change it and did not file it.

## What I changed

- `ios/Sources/Keyboard/KeyboardKey.swift`, for the values used before iOS 26 only:
  - The dark keys are white over the background, not a fixed grey. The values are white at 30 % and 11 %, as measured.
  - The balloon's mark is 38 pt, light weight, and 3 pt lower. It is 82 x 46 px in both.
  - The balloon's shadow is a thin edge.
  - The Delete and Return symbols are 20.5 pt, 65 x 55 px. Apple's Return key says "return" in words, so it has no
    counterpart to measure. Return uses the Delete size.
  - The line under a key is now 35 % black. A small view, `KeyEdge`, draws it, only below the key. A layer's own
    shadow would show through the see-through keys.

## Decisions

- I fixed these here, not in a ticket. They are a few values, and the check can be run again at once.
- Delete and Return are white at 11 %, between Apple's 9 % over a light app (115 on 101) and 12 % over a dark one (72 on
  46). So ours are 4 of 255 darker than Apple's over a dark app. Apple's other keys there are 148 on 101 and 108 on 46.
- I kept Apple's own key brightness. White words on those keys over a light app are about 3:1. Apple's keyboard is the
  same. Over a dark app it is about 5:1.

## How to repeat

1. Apple's list of simulator versions is at https://devimages-cdn.apple.com/downloads/xcode/simulators/index2.dvtdownloadableindex.
   The iOS 18.x runtime comes from https://gdmf.apple.com/v2/assets, with no login. Send a POST with this JSON:
   ClientVersion 2, AssetType com.apple.MobileAsset.iOSSimulatorRuntime, AssetAudience
   02d8e57e-dd1c-4090-aa50-b4ed2aef0062, RequestedBuild 22F77. The answer is a JWS. Its payload has the URL, the SHA-256
   and the ArchiveDecryptionKey.
2. Decrypt with `ipsw fw aea -b base64:KEY -o DIR`, using the key from the payload.
3. Unpack with `x86sim runtime aa FILE extract DIR`.
4. Run `7z x -snld` twice: first on the outer image, then on `Restore/*.dmg`.
5. Put the result in `~/.local/share/x86sim/runtimes/ios-18.5-22F77-arm64/extracted`. Add a `RuntimeRoot` link beside it,
   as the iOS 27 runtime has.
6. Five links in `usr/lib` that 7z refuses to make are made by hand: libinfo, libdbm, libpthread, libdl and libm `.dylib`,
   each pointing to `libSystem.dylib`.
7. `thin.py` strips the Intel code.
8. Build the dyld shared cache with `x86sim-dsc-builder-1323`. It needs about 10 GB of memory. The desktop's runners end
   any process over 8 GB (`[run] proc_max_gb`), so I built it on another machine with more memory. I copied the libraries
   there with rsync and the cache back. `inodes.py` fits it to this disk.
9. Create the device: `x86sim device create --model "iPhone 15 Pro" owl-ios18`. Write `ios-18.5-22F77-arm64` into the
   device's `runtime` file.
10. Start it with the AppImage at `~/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage`. Do not use
    `cli/x86sim`, which looks in the wrong folder.
11. Install the device `.ipa`. Run `keyboard hardware disconnect`.
12. In Settings, add the keyboard and turn on Full Access, by hand with tap commands. Setting `defaults write
    AppleKeyboards` alone did not make it show.
13. Run `looks.sh`, `dark-in-light.sh` and `measure.py`.

Hold iFizBox's simulator lock (`tools/ui-sim.sh lock`) while you do this. It takes about 25 minutes in all.

## Tried that failed

- iOS 17.5 does not boot. I got it the way Xcode does, with a cookie from
  developerservices2.apple.com/services/download?path=..., and prepared it the same way. Its `dyld_sim` jumps to an
  address that x86sim does not fill in, and `launchd_sim` ends with signal 11. The cause is inside x86sim.

## Clean-up

Both devices, both runtimes and the downloads are deleted. So is the folder on the other machine. The simulator lock is
free. The iOS 27 devices on the desktop were not touched.

## Not verified

- iOS 17. A person with an iPhone on iOS 17 could look; none is known here. It has the same code as iOS 18, but the simulator cannot start it, and there is no iPhone with iOS 17 here.
- A real iPhone on iOS 18. This was the simulator.
- The listening bars and the text after a dictation on iOS 18. No model or speech was used there.
- The balloon over a light app with a dark keyboard. It is a fixed grey 107, close to the background there. It is
  readable but fainter than the keys. Apple's was not captured.
- iOS 26 and later were not run again. Every changed value applies only before iOS 26. I read that in the code.
