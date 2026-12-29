# The first-run setup has the look of Hex's iPhone app, dark and light, on F37a's building blocks

The setup is Hex's look (Hex, MIT, commit c9dc162), in dark and light. Its steps and rules are as in F29 and F29a.

## Pictures

- [beside-hex.jpg](beside-hex.jpg): Hex's pages above, ours below, dark.
- [dark.jpg](dark.jpg), [light.jpg](light.jpg): every step and state, dark and light.
- [largest-text.jpg](largest-text.jpg): the largest text, dark then light; the last two are scrolled down.
- [small-iphone.jpg](small-iphone.jpg): an iPhone SE: dark, light, and the largest text.
- [iphone.jpg](iphone.jpg): the Test iPhone, with real states.

The Simulator pictures are iOS 27.2, taken with [simulator.sh](simulator.sh) and the new test argument `-testSetup NAME`.
The Simulator can't add the keyboard, download or dictate, so those states come from the test build. Hex's pages came from
Hex's own source with fixed values, in a throwaway app that is not in the repo.

## Decisions

- Microphone and keyboard stay two steps. Hex has one page, but the picture of the switches needs the room.
- Hex's demo page and its last page, "Hex is ready", are left out. "You're all set" is ours.
- No step dots, as in Hex.
- A ring in the pill in place of Hex's hexagon, which is its logo.
- Continue is on the microphone page, because iOS asks right after.
- A download problem is a card with Try again. With the largest texts it scrolls with the page.
- "Don't see Keyboards?" from Hex shows the other way through Settings.
- The lock line says "goes only to the server you set up" when a server is set.
- A tick shows for 0.6 s before the microphone step goes on.
- Only F37a's text colours are used.

## Bug found and fixed

Since F39 the keyboard makes a Raw dictation into text itself, and the app was not told. By the code, the try-it step would
never have ended in Raw. This was not reproduced on the old build. The step now looks for the keyboard's kept recording.

## Failed on the way

- With the largest text, the problem card pushed the title off and cut the button. Words like Microphone were hyphenated.
  Both are fixed.
- Some Simulator pictures were blank or black because the app was not up yet. They were taken again.

## Checks

- OnboardingTests has one new test. `tools/check.sh` passes.
- [iphone.sh](iphone.sh) is F29's script, with Done for Stop and a Raw dictation at the end. It passed three times on the Test
  iPhone (iPhone 15 Pro), the last time on the final build; iphone.jpg is from the second. The run: fresh install, no space, no network, microphone refused
  then allowed, keyboard added. iOS closed the app when Full Access changed, and the setup went on at the last step. Polished text landed in the field, the setup was opened again from Settings, it was left early, then Raw.
- The script starts the app again during the download, which then goes on (18%, 33%, 44% in iphone.jpg). When iOS closed the
  app, both models were already here. F29a checked that case, and the download code has not changed.
- The spec review found four things, all fixed: with the largest text nothing showed at once that a download had stopped (now a
  warning in the top bar), VoiceOver had lost "Step 2 of 4" (now with the title), a cancelled Raw take could count for up to
  2 s, and our keyboard step was missing in beside-hex.jpg.
- Contrast: every text colour is at least 4.5:1.
- The app and its data are off the Test iPhone. The temporary simulated iPhones are deleted.

## Not verified

- Light look and the largest text on the Test iPhone: Simulator only.
- The own-server lock line, and "Don't see Keyboards?" opened: not looked at.
- A Raw take that is cancelled in the try-it step, followed at once by a paste: from the code only. A discarded one leaves
  no trace, so a paste within 2 s of it still counts.
- small-iphone.jpg's largest text is from before the warning in the top bar.
- VoiceOver by ear.
- iOS 17 and 18, and a real iPhone 18 Pro.
- A real voice: the test input was used.

## For F40

A Polished dictation cleaned in the keyboard also counts, and the try-it step can't see there that cleanup failed.
