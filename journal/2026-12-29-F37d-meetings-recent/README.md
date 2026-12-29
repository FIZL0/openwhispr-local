# Meetings and Recent have the same look as Home and Settings, and do all they did

Hex has no meetings, so these screens are our own design, made from the building blocks F37a took over for Home: the same
cards, colours, text sizes and buttons, in dark and light.

## Pictures

- [dark.jpg](dark.jpg), [light.jpg](light.jpg): every state. Meetings: empty, could not start, recording, paused, the
  list; one meeting: done, transcribing, failed, waiting for a speech model, writing the summary, summary failed, no
  summary model, no speech; Recent: empty, dictations, recordings without text, trying one again; a row swiped to delete.
- [largest-text.jpg](largest-text.jpg), [largest-text-small-iphone.jpg](largest-text-small-iphone.jpg): the largest text
  size, on an iPhone 18 Pro (dark) and an iPhone SE (light), scrolled down.
- [small-iphone.jpg](small-iphone.jpg): an iPhone SE (375 pt), dark and light.
- [iphone.jpg](iphone.jpg): the Test iPhone, with a real meeting and a real recording kept in Recent.

All but iphone.jpg are from the Simulator (iOS 27.2), taken with [simulator.sh](simulator.sh) and made-up meetings
(`-testMeetings`, `-testRecent`), as it can't record. [iphone.sh](iphone.sh) is the run on the Test iPhone.

## Decisions

- **No Pause button.** The task says "start, pause and end", but the app never had one: a meeting pauses by itself when
  something else takes the microphone. That state is kept and shown; a button would be a new feature.
- Start meeting is the one filled button, End meeting the same in red. The clock is large, with a Recording or Paused
  label over it.
- What still happens to a meeting has a line of its own in the list, with a spinner or a warning sign.
- Meetings is still a list underneath, as only that lets a row be swiped to delete.
- Date and length are one line under the title. The date is left out when it is the title.
- The title grows to more lines, so a long one can be read whole.
- The speakers' colours are our own: iOS's orange and green are too pale to read on white.
- With the largest texts, icons and spinners go and the two buttons in Recent stand below each other.
- A failed meeting now also says that its recording is kept.

## Failed on the way

- The first version broke words in two with the largest texts ("Co-py"), and "Working…" ran out of its card.
- Some pictures were taken before the screen was there (a missed tap, the simulator busy after an install). They were
  replaced: in dark.jpg the done and the transcribing meeting, and in small-iphone.jpg four of the dark ones, are from the build
  before the fixes for the largest texts, which do not change the normal size.
- Two iPhone runs stopped on mistakes in the script: it asked for a key named Return, which is Done in the title, and it
  tapped the word on the card's own Delete button in place of the question's. The third run passed.

## Checks

- `tools/check.sh` passes, with MeetingTests, MeetingSummaryTests and RecentTests.
- Test iPhone (iPhone 15 Pro), `tools/device-test.sh --then iphone.sh`: passed, with the final build. A meeting of 25 s
  from the test input: recording, finding speakers, opened with its speaker and transcript, a new title, the speaker
  named, the share sheet for Markdown, and deleted by a swipe. Then a recording that gave no text in Recent: tried again,
  copied, deleted.
- Contrast, worked out from the colours: the speakers' names are at least 5.4:1 on a card, white on End meeting 5.2:1.
- The spec review found that a title pasted with a line break lost the space between two words. Fixed: a line break that
  is pasted becomes a space, and Return ends the editing. It also found gaps in the small iPhone's pictures, now filled,
  and that Meetings had its title in another place than Recent in a wide window.

The app and its data are off the Test iPhone again, and the two temporary simulators are deleted.

## Not verified

- A title pasted with a line break: only the code was read. Return was tried on the Test iPhone.
- A wide window (a folding iPhone unfolded): the app is for iPhone only, and the Simulator here has none.
- On the Test iPhone: a written summary (no summary model was downloaded), a paused, failed or waiting meeting, a very
  long transcript, and light. In the Simulator with made-up meetings only, the long transcript not at all.
- Saving the exported file: the share sheet opened with it, and the export code is unchanged.
- VoiceOver by ear, and iOS 17 and 18. It compiles for iOS 17.
