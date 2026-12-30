# Text Edit without opening the app (R5b)

Measured on the Test iPhone (iPhone 15 Pro, iOS 27) on 2026-12-29 with a throwaway build. Scripts and logs:
`journal/2026-12-30-R5b-cleanup-without-leaving/`. "The trip" is what "With the app closed: Open the app" does today:
the dictation keyboard opens the app, Text Edit cleans up, and the app goes back.

## What works

| Way | Works? | Evidence | Time | What the person sees |
| --- | --- | --- | --- | --- |
| The trip as it is today | Yes, but it leaves nothing running | Each of 3 trips ended "session off", "Text Edit 2B dropped", "return: Notes opened" | App in front for about 2 to 6 s | The app takes over the screen on every take |
| Trip, then the app plays silence (audio background mode) | **Yes** | Later takes: "asked to clean up in background, state=2", text in the field, Notes stayed in front. Still alive and cleaning after 6 minutes locked | Text 2.1, 2.2 and 6.0 s after the take; 7.8 s after the locked minutes | One trip, then nothing: no window, no microphone dot |
| Trip that also starts a Session (microphone stays on) | Yes | The app recorded and cleaned later takes itself in the background | Text 2.2 s after the take | Orange microphone dot and Dynamic Island microphone on every screen |
| Picture in Picture, started while the app is in front (or by itself on leaving it) | Yes | "pip did start"; a take behind Notes was cleaned in the background | 5.4 s | A window over about two thirds of the width and a fifth of the height, top right |
| Picture in Picture, asked for while the app is behind | No | `AVKitErrorDomain -1001 Failed to start picture in picture` (silence was playing) | n/a | Nothing |
| Picture in Picture from the keyboard | No | Supported, audio session active, `isPictureInPicturePossible` false, never active | n/a | Nothing |
| Background URLSession from the keyboard, keyboard process stays | No | A 60 MB download in the App Group ran in `nsurlsessiond`; the app was not launched | n/a | Nothing |
| The same, keyboard process ends right after (`exit(0)`) | The app starts in the background | 5 of 5 times "URL session events for app, state=2" | 1.9 to 3.1 s after the keyboard ended (public API: `application(_:handleEventsForBackgroundURLSession:)`) | The keyboard goes away: it ended itself |
| The whole way: the app not running, the keyboard asks for a background request to `127.0.0.1` and stays up (public API: `URLSession(configuration: .background(withIdentifier:))` with `sessionSendsLaunchEvents`, then `downloadTask(with:).resume()`) | **No, 0 of 6** (2026-12-30) | "keyboard asked iOS to start the app", then no app launch at all | Raw text inserted after 10 s | Notes stays in front; 10 s of waiting, then the raw words |
| Adapter trained for Apple's model | No | iOS 27.1 SDK: `obsoleted: 27.0`; signing profile has no adapter entitlement | Not run | Nothing: it cannot be built for iOS 27 |

So nothing measured starts the app unseen in a way the dictation keyboard can use. iOS hands a session's events to the
process that made it while that process lives, and starts the app only once the keyboard is gone. Ending the keyboard
on purpose would take it off the screen while it waits for the text.

## The microphone dot and battery

Screen locked, about 4 minutes each, the iPhone's own power telemetry (`PowerTelemetryData.SystemLoad`), on USB power.
The first idle run was still settling, so the steady values are given.

| Way of waiting | System load | Above idle | Microphone dot |
| --- | --- | --- | --- |
| Nothing running | about 330 to 390 mW | - | None |
| Silence playing | about 400 to 440 mW | roughly 70 mW | None |
| Microphone on | about 485 to 520 mW | roughly 140 mW | Orange, all the time |

The app used 22 to 64 MB while waiting in silence (Text Edit is dropped after each cleanup and loads again in 0.2 to
1.4 s), and about 990 MB as a Session with both models kept. At 70 mW, a phone that waited all 16 waking hours would
use about 1.1 Wh, somewhat under a tenth of an iPhone's battery; at 140 mW about 2.2 Wh. These are short samples: an estimate, not a
day's measurement.

A real recording by the keyboard interrupts the silent app's audio. It resumed by itself after an 18 s take and after
a 157 s take.

## How often a day would still open the app

A model, not a measurement: invented days (clusters of replies with gaps), counting a take as opening the app when the
last take was longer ago than the app keeps waiting.

| Day | Today | 5 min | 15 min | 30 min | 1 h | 2 h | All day |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Light (10 takes) | 10 | 7 | 7 | 7 | 6 | 5 | 1 |
| Normal (30 takes) | 30 | 19 | 19 | 16 | 5 | 1 | 1 |
| Heavy (60 takes) | 60 | 20 | 20 | 20 | 1 | 1 | 1 |

Five minutes already saves about a third of the openings on a normal day and two thirds on a heavy one. One hour or
more is where they nearly all go away.

## The adapter

An adapter trained for Apple's model needs the Foundation Models Framework Adapter Entitlement, which the Account
Holder of an Apple Developer Program membership has to request
([Apple's page, as archived](https://web.archive.org/web/20251226085522/https://developer.apple.com/apple-intelligence/foundation-models-adapter/)).
iFizBox's signing cannot have it: its provisioning profile is another team's and does not list it, and a re-signed app
gets only what the profile lists. It would not help anyway: the iOS 27.1 SDK marks
`SystemLanguageModel.Adapter` and `SystemLanguageModel(adapter:)` **obsoleted in iOS 27.0**, and Apple's address for
that page now leads to its Apple Intelligence overview. An adapter also fits one version of Apple's model only.

## Recommendation

After a trip, keep the app running by playing silence, for a time the person picks (1 hour by default, or off).
It is public API, needs no window and no microphone dot, and in the model above turns 30 openings on a normal day into
5. F47 built it. On the Test iPhone the silent app was still alive and cleaning after 65 minutes locked
(`journal/2026-12-30-F47-stay-ready/`).
The raw transcript is still inserted if the app does not answer. Built by F47. The first take after the time has
passed still opens the app once.

## Not verified

- A phone call, Siri or another app's audio while the app waits in silence, and whether it comes back.
- Low memory or many hours: whether iOS ends the silent app. The longest run was 65 minutes locked (F47, Test
  iPhone, `journal/2026-12-30-F47-stay-ready/`).
- The iPhone 18 Pro.
- Battery over a real day.
- A SwiftUI `Button(intent:)` in the keyboard as another public way to start the app.
