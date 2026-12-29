# T16: the "Try these by hand" list has 6 checks

The runner's "Try these by hand" list had 16 checks when it was read (11 when T16 was filed). F35a and T18 landed on the way and added 2: 18. Now it has 6 (limit 10). The runner has no command to edit single checks, so its notes file (`.runner/outcome/by-hand.json`, not in git) was edited by a small script, as T7 and T11 did by hand. The runner shows the list again only once T16 lands.

## What became of each check

| Check (shortened) | Now | Why |
|---|---|---|
| F3 globe key | Dropped | Run here, passed. |
| F33a keyboard on a 375 pt wide iPhone | Dropped | Run here, passed. |
| F14 swipe right along the bottom edge on the Swipe screen | Dropped | Run here, passed. |
| F29a closing the app in the app switcher during a download | Dropped | Run here, passed. |
| R4 measurements on the Test iPhone (iPhone 15 Pro) | Dropped | Stale. R4a did them. |
| R4a real phone call during a recording | Dropped | That was a throwaway spike, not in the app. The call with today's app is F8's check. |
| F35a messages over the new dots | Dropped | F35b's own task checks these states. |
| T18 balloon on a real iPhone with iOS 17 or 18 | Dropped | No such iPhone here. T14 and T15 looked at both versions in the Simulator, and F35b replaces these keys. |
| T12 the same on an iPhone 18 Pro and on iPhones before the A14 | 18 Pro half merged into T1; older half dropped | The 18 Pro half is T1's. No such older iPhone is known here. |
| F18a Clean up while I talk with a real voice, and F32 smoothness by eye with the real microphone | Merged into F2 | One sitting of real speech. |
| F33a VoiceOver on the strip | Merged into F26a | The same check. |
| T1 "iPhone 18 Pro" | Kept, reworded | Still the finished app on an iPhone 18 Pro. |
| F2 speech into the real microphone | Kept, reworded | Nobody speaks at the Test iPhone. |
| F26a VoiceOver by ear | Kept, reworded | A check by ear. |
| F8 real phone call and Siri | Kept | Still a dictation and a meeting recording, with a real phone call and with Siri. |
| T3 Reddit and Product Hunt opinions | Kept | The sites block this machine. |
| B6 endless processing | Kept | It is on the person's own iPhone, where the fault was seen. |

## Checks run in the Simulator

The Simulator ran iOS 27.2 on this desktop, with iFizBox's Simulator lock held. Two temporary devices were made with `x86sim device create`: "iPhone SE (3rd generation)" (375 x 667 pt, with a Home button) and "iPhone 13 mini". New for later tasks: x86sim has models with a Home button. T7 thought only the presets existed.

- **iPhone SE**, test build of this branch. The keyboard code was the same as main's then; F35a's dots came later. Run in Contacts' First name field. The picture `iphone-se.jpg` shows, left to right: at rest, globe held, language list, dark, and after a tap on the globe.
  - The keyboard shows its own globe key. Holding it opens iOS's keyboard menu; tapping it goes to the next keyboard.
  - All six marks and space type.
  - Nothing is cut off: the top row with "English (US)" (the longest on-device language name), "space", and the longest message with the widest button ("To dictate, allow Full Access for this keyboard in Settings." beside "Open Settings", in two lines). That last one was seen, but its picture was overwritten.
  - Small fault seen: on an iPhone with a Home button the bottom row of keys touches the bottom edge of the screen (Apple's keys leave about 4 px). Noted on F35b, which replaces the layout.
  - The colours stayed light when the iPhone turned dark with the keyboard open. That is already B4.
- **iPhone 13 mini**, throwaway build (see below). The picture `swipes.jpg` shows, left to right: the download after the reopen, the Swipe screen, and Safari after the swipe.
  - Download: closed in the app switcher at about 660 MB of 1.83 GB (iOS's log: reason UserSwipeUp, process exited). Reopened after about 50 s, it went on by itself to 710 MB, then 1.09 GB 20 s later.
  - Swipe: the dictation link was opened from Safari, and the Swipe screen said "The microphone is on". A swipe along the very bottom edge (y 2339 of 2340 px) went back to Safari, twice: once from the setup screen, once from the Swipe screen.

## Failed on the way

- The app crashes in the Simulator when it reads free memory, as T14 found: `os_proc_available_memory` returns -1 there, and MemoryProbe cannot convert it. It hits on a memory warning and when Ribbon 1 loads.
- For the mini, a throwaway build treated -1 as 6 GB (one line in MemoryProbe.swift, not committed). The first two tries at that line converted -1 too and crashed the same way.
- A swipe 15 px above the edge did nothing.
- Our keyboard did not come up at the first picks from the globe menu. It did after iOS's own "Quickly Change Keyboards" tip had been dismissed.
- The session was cut off once and resumed.

## State

Both temporary Simulator devices are deleted, and the lock is freed. The iPhone 15 Pro was not used. No source change was made.

## Not verified

- The 6 kept checks.
- That the recording goes on after the swipe. The Simulator showed the app as suspended after it. On the iPhone, F14 saw the dictation carry on after going back by button and by the status bar link, not by swipe.
- A real iPhone with a Home button or 375 pt wide.
- The 13 mini drew the app in a letterbox, so its layout says nothing.
- Dictation itself on these models.
- That the runner shows the shorter list. It does so only after T16 lands.
