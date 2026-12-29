# T20: the "Try these by hand" list has 7 checks

The runner's "Try these by hand" list had 11 checks. The limit is 10. Now it has 7. The runner has no command to edit single checks, so its notes file (`.runner/outcome/by-hand.json`, not in git) was edited by a small script, as T7, T11 and T16 did. No app code changed.

## What became of each check

| Check | Now | Why |
|---|---|---|
| B4 dark and light in Safari on the iPhone 18 Pro | Dropped | Run here on an iPhone 18 Pro in the Simulator. The keyboard follows iOS (below). |
| F26a VoiceOver by ear | Merged into F35b | Same check. F35b replaced the layout F26a's check was about. |
| F39 real sentence in Raw with the app closed | Merged into F2 | One sitting of real speech. |
| F38 real phone call during a keyboard recording | Merged into F8 | One sitting of phone calls and Siri. |
| F38 iOS 26, and a phone with little memory | Dropped | No such iPhone is known here, so nobody could do it. Still not verified (below). |
| F38 Bluetooth headset | Kept, reworded | No headset is paired with the Test iPhone. The desktop does not offer the Bluetooth headset role, and turning it on would change the person's own sound settings. |
| T1 iPhone 18 Pro | Kept | The finished app's speed and Text Edit 4B on the real phone. |
| F2 | Kept, reworded | Nobody speaks at the Test iPhone. |
| F8 | Kept, reworded | No phone service on the Test iPhone. |
| F35b VoiceOver | Kept, reworded | By ear. |
| B6 endless processing | Kept | On the person's own iPhone, where the fault was seen. |
| T3 Reddit and Product Hunt | Kept | The sites block this machine. |

## Safari check in the Simulator

The Simulator ran iOS 27.2 on this desktop, with iFizBox's Simulator lock held. The device was a temporary iPhone 18 Pro. The app was a test app of this branch, with the same app code as main at the time. The check was done in Safari's address bar.

The scripts `safari-sim.sh` and `contrast-sim.py` are in this folder. `contrast-sim.py` is B4's contrast check, with this screen's positions. It needs 4.5:1, and the same light or dark as the globe, which iOS draws.

- **First run**, `safari-18-pro.jpg`. The states were, in order: dark while open, light while open, light reopened in Safari, dark while open, dark reopened, light from background, dark from background. 6 of 7 passed.
  - The fourth failed. The iPhone was dark, but the keyboard stayed light. The message text was just under 4.5:1 (printed as 4.5).
  - In the sixth it was the opposite: the iPhone was light and the keyboard dark. It was readable.
  - In both, Safari's own address bar and iOS's globe also had the old look. So our keyboard matched what iOS drew around it.
- **Second run**, `safari-18-pro-again.jpg`. First, light reopened. Then dark while open, three times over about half a minute. It stayed light each time. Then light from background, three times, right each time. So it does not settle by waiting. Reopening the keyboard in Safari put it right in the first run.
- **Apple's own keyboard**, `safari-apple-keyboard.jpg`: light, dark while open (it stays light), dark reopened (right), light while open (it stays dark). It sticks in the same way, so this is iOS's or Safari's, not ours. All text stays readable. B4's fault (white words on a light keyboard) did not appear.
- The difference from B4's run on the Test iPhone (iOS 27.0.1) is this. There the look followed each time while open. Whether a real iPhone 18 Pro sticks like the Simulator is not known.
- `contrast-sim.py`'s numbers mean nothing for the Apple keyboard picture. It was only used to make the sheet.

## Tried and failed

- iOS 26.5 for the F38 check: x86sim can fetch it (`runtime fetch 23F77`). Building its library cache was killed (SIGKILL), most likely by the runner's 8 GB limit per process, as T14 found. It was not pursued on another machine. x86sim's help lists no simulated microphone, so the keyboard's real recording could probably not be tested there anyway. That was read in the help, not tried.
- Settings' keyboard list: "OpenWhispr Local" is in a section between Suggested Keyboards and Other iPhone Keyboards. Big scrolls jump over it. Swipe in small steps. A tap right after opening a page can miss, so wait for the page first.

## State

The temporary iPhone 18 Pro, the downloaded iOS 26.5 and a scratch copy of the code are deleted. The lock is freed. The Test iPhone was not used, because F36 had it.

## Not verified

- The 7 kept checks.
- The keyboard recording and transcribing on iOS 26, and on a phone with little memory (no such phone).
- Safari colours on a real iPhone 18 Pro.
- The Safari run had Full Access off. So it shows the Full Access message and Open Settings, not the language names and Dictate.
- Web page text fields in Safari.
- That the runner shows the shorter list. It does so only after T20 lands.
