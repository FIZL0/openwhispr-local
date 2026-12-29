# The home screen has the look of Hex's iPhone app, with our name, states and links

The home screen is built from Hex's own building blocks (Hex, MIT, commit 609addc), in dark and light. The same blocks
are ready for Settings, the setup, Meetings and Recent (F37b, F37c, F37d).

## Pictures

- [beside-hex.jpg](beside-hex.jpg): Hex's Home beside ours, at rest and recording, dark.
- [before-after-dark.jpg](before-after-dark.jpg), [before-after-light.jpg](before-after-light.jpg): the old home screen
  above the new one: nothing set up, downloading, ready, recording, a meeting.
- [largest-text.jpg](largest-text.jpg): the same with the largest text size, old above new, dark then light; the last two
  are the new one scrolled down.
- [small-iphone.jpg](small-iphone.jpg): the same on an iPhone SE (375 pt), old above new, dark then light.
- [iphone.jpg](iphone.jpg): the Test iPhone, with real states: no models, downloading, Ribbon 1 ready, a meeting, the test
  page, dictating, the text inserted, and Settings, which still has its old look.

All but iphone.jpg are from the Simulator (iOS 27.2), taken with [simulator.sh](simulator.sh). It can't add the keyboard or run a
dictation, so a test build started with `-testHome NAME` shows each state. [iphone.sh](iphone.sh) is the run with real
states on the Test iPhone.

Hex publishes no picture of its Home. Its two pictures here come from Hex's own source (header, dictate bar, rows), put
into a throwaway app with fixed values in place of its state. That app is not in the repo.

## Decisions

- **Light and dark**: Hex's app is always dark. Ours follows the iPhone: the brief asks for both, and our other screens
  still follow it. Dark has Hex's colours; light has the text colours of Hex's light keyboard on light grey and white.
- **No dictate bar**: Hex can dictate inside its app and ours can't. The microphone's state is in that place.
- **Order**: Meetings and Recent moved up, above Settings and Debug, and How to dictate is last. With nothing missing
  every row is on the screen at once, also on an iPhone SE.
- **Status at the top right**: words and a dot, not a button. Hex's turns its warm microphone off; ours did not do that
  before, so it is only offered as a next idea.
- The checkmark beside Ready is grey, where Hex's is green.
- The status is left out when neither Ready nor Not set up would be true: only a cleanup model is missing, or only the end
  of the setup.
- A download has a bar as well as its numbers.
- With the largest text sizes the icons go. With them, "OpenWhispr" and "Meetings" were broken in two.
- All of Hex's building blocks came over, also the ones only F37b to F37d will use, as the task names the file.

## Failed on the way

- "Not set up yet" did not fit beside the name on an iPhone SE. It is "Not set up" now.
- Some first pictures after a start of the Simulator were black, from the old build as well: the app was not up yet
  after 4 s. They were taken again.
- The first iPhone run stopped at once: a fresh install opens the setup, and the script did not tap Set up later.

## Checks

- `tools/check.sh` passes; HomeTests has 9 tests, 4 of them new.
- Contrast, worked out from the colours: every text is at least 4.5:1 on what it stands on. The lowest is 4.56 (grey on a
  chosen segment, dark, not used yet). On the home screen the lowest is 6.38 (grey on a card, dark).
- Test iPhone (iPhone 15 Pro), `tools/device-test.sh --then iphone.sh`: passed. Real states, each link opens its screen and
  comes back, a real meeting's clock, and one dictation from the keyboard: "Diff means comparing what is net new. So what is
  the difference between the old code and the net new code?" (Polished without a cleanup model, so the words as heard.)
- The spec review found that the header said Ready while the setup was not finished, and Not set up when only a cleanup model
  was missing. Both are fixed and tested in HomeTests.

The app and its data are off the Test iPhone and the Simulator again, and the temporary iPhone SE is deleted. At the end the
rig said "couldn't tidy the iPhone 15" (WebDriverAgent gave an empty answer); the app was already removed and the lock is free.

## Not verified

- The fix of the header's status on the Test iPhone: that run used the build from just before it. HomeTests covers it.
- Light look, the first-run failure note and a paused meeting on the Test iPhone: seen in the Simulator only.
- VoiceOver by ear.
- iOS 17 and 18, and the iPhone 18 Pro itself. It compiles for iOS 17.
