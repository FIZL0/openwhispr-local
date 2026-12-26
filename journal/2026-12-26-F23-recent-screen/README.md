# Recent: dictations that were not inserted can be seen, copied and deleted.

On the test iPhone a real dictation whose keyboard was gone when its text came turned up in Recent. Copy and Paste gave
its text, and Delete removed it.

## What changed

- A Recent screen in ios/Sources/App/Recent.
- A Recent row on the first screen, one line in SpikeApp.swift. The row is always there, with a count, so a person can find it before they need it. The screen has an empty state.
- Each entry shows the time, the text, and the raw transcript when it differs.
- Copy copies the text. The button then reads Copied.
- Delete asks first. The question is attached to the Delete button, because the text cannot be brought back.
- The dictation being cleaned up is read from the session's last state message. The session code did not change.
- The list is read again every 2 s while the screen is on. An entry joins by getting older than 30 s. The keyboard removes entries.
- The listing logic makes no iOS calls. Tests are in ios/tests/RecentTests.swift.
- ios/README.md has a new section on Recent.

## Checks

- ios/check.sh passed: Linux tests, 5 new ones, and a compile for iOS.
- Simulator: iPhone 18 Pro, iOS 27.2, light mode. Run with tools/device-test.sh sim --then simulator.sh.
  - One entry: Copy turned to Copied.
  - A second entry with empty text showed its raw transcript.
  - Delete asked, then removed it. Nothing was left.
- Picture: simulator.png, made from the script's pictures.
- Test iPhone (iPhone 15 Pro), dark mode, with tools/device-test.sh --then iphone.sh: a Raw dictation was started in Safari,
  and the session was ended in the app while it recorded, so no keyboard was there to insert the text. 40 s later it was
  in Recent. It was copied, pasted in the "Try the keyboard" field, and deleted. Picture: iphone.png.

## Fixed on the way

- The first pictures showed the raw transcript cut to one line with "...". Text now takes its full height.
- The delete question pointed at the middle of the list. It is now attached to Delete.
- The first simulator.sh wrote its made-up entry to every App Group of the team, not only ours. Two leftovers remain in the simulator: a made-up OpenWhisprLocal folder in the group.com.ryha.ifizbox container, and a made-up results folder in the test app's own Application Support. Nothing reads them. They stay because this task may delete only in its own worktree. The script now writes to our group only.

## Not verified

- A dictation left out of Recent while a cleanup over 30 s runs on a phone. Only the Linux tests cover it.
- The "Could not delete" message: a delete that fails was not made to happen.
- Large text sizes.
