# Device test rig: passed on the test iPhone, and the iFizBox route worked once

## What I did

Built the test app and its dictation keyboard, signed them with iFizBox's existing ad hoc profile, and installed
them on the test iPhone with one command. Then ran the checks in `docs/device-testing.md`. Last, signed and installed
the unsigned test app with iFizBox, to check the route the person's own phone would take.

## Result

One run of `tools/device-test.sh` checks that:

- one command installs the test app and the dictation keyboard;
- "Insert test text" lands in the text field;
- the test app shows the time the dictation keyboard last opened.

It passed 4 of 4 in a row at 21:45-21:48. It passed once more after the iFizBox test, and once with `--wav` and
`--then`. The iFizBox-signed route was proved once.

Pictures:

- [Keyboard in Settings](15pro-1-keyboard-settings.png)
- [Text typed with the keyboard](15pro-2-keyboard-typed.png)
- [The test app saw the keyboard](15pro-3-app-saw-keyboard.png)
- [iFizBox signed the app](ifizbox-1-signed.png)
- [Text typed, iFizBox route](ifizbox-2-typed.png)
- [The test app saw the keyboard, iFizBox route](ifizbox-3-app-saw-keyboard.png)

## What failed on the way

1. The first design put the group in `ALTAppGroups`. It was removed, so both signing routes use the profile lookup.
   That showed the keyboard finding no group, because zsign embeds the profile only in the app. `AppGroup.swift` now
   also looks in the containing app.
2. Settings' search field was used as the test field. It moved, and taps landed elsewhere. The test app got its own
   field, "Try the keyboard".
3. Taps on keyboard keys missed, because positions are keyboard-local. `wda key` corrects for that.
4. WebDriverAgent often saw nothing in the keyboard. Switching away and back fixed it.
5. App Group data survived an uninstall, so an old time could have passed as a new one. Now the run resets, and the
   time must fall within the run.
6. Settings stopped at the Apps list after install. The script retries.
7. The `--out` option deleted old pictures. That was dropped: each run needs a new or empty folder.
8. The iFizBox `http` link got no request through. The free Apple ID identity said "Sign In Needed".

## Decisions

- Existing ad hoc profile, so nothing was made in the Apple account. App Store Connect was only read.
- No raised memory limit in test signing.
- Group folder and `owl.` key prefix, because the group can be shared with other apps.
- Test options only in `--device` builds.
- The person's note changed twice: first "don't sign here", then only the finished app for the person's own phone
  must be unsigned.

## Put back

App and keyboard removed, our App Group data removed, iFizBox's original identity restored (checked by serial), our
IPA and record removed from iFizBox, exported identity file deleted. No microphone recording was made.

## Not verified

- The simulator mode: SIM-RESULT
- A signature by AltStore or SideStore.
- An iPhone 18 Pro.
- The real microphone: there is no capture code yet (F2).
- The test input feeding a real dictation. F2 hooks it in; today the test app only counts what arrives.
