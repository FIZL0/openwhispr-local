# B16a: the setup downloads Text Edit 0.8B

Result: a fresh setup now gets Text Edit 0.8B on every iPhone, the one Text Edit model the dictation keyboard can run.
Before, an 8 GB iPhone got 2B, so without Apple's model Polished opened the app. Shown by Linux tests only: the run on
the iPhone 15 Pro is filed as B16a1 (this session ran out of room for it).

## The bug on main (before the fix)

`OnboardingTests` on main's code failed, with an 8 GB phone's memory (8,000,000,000 bytes) given to `SetupDownload.items`:

    got  [ribbon-1, openwhispr-text-edit-2b-v1-q4_k_m]
    want [ribbon-1, openwhispr-text-edit-0.8b-v1-q8_0]
    FAILED: one tap gets Ribbon 1 and the cleanup model that works in the keyboard
    OnboardingTests: 1 failures in 15 tests

After the fix the same test passes (15 of 15). The memory is no longer asked for, so the test does not give it any more.
This shows what the setup downloads, not the app opening on a phone: that is B16a1's first run.

## What changed

- `CleanupModel.recommended` is `TextEditInKeyboard.model` (0.8B), whatever the memory. The setup and the "Recommended
  for this iPhone" mark in Settings > Models follow it.
- `SummaryModel.recommended` has the old rule itself: 2B from 7.2 GiB, else 0.8B.
- The note on 2B in Models said "Best balance of speed and accuracy", beside another model marked as recommended. It says
  "Makes fewer mistakes, but only works in this app" now.

## Decisions

- What the app uses with no pick did not change (`CleanupModel.choose`): 2B when it is there and fits. Whoever has both has
  2B for the app, where it made 1 mistake in 18 against 7 for 0.8B (F28). On the self-correction set they are even
  (35 and 36 of 38).
- The setup still keeps a cleanup model that is here or on its way. So who has only 2B is not made to download again:
  B16b offers them 0.8B on the home screen.
- A pick under "With the app closed" is not touched.

## Other ways the app still opens with 0.8B downloaded

Found by reading the code, not tried on a phone.

- The keyboard's memory limit not noted yet: no. The keyboard notes it each time it opens (`viewDidLoad`), before a take
  can ask. But until it was opened once, Settings shows "Open the app" on an iPhone without Apple's model, which is wrong
  for what will happen. Only the shown value is off, unless iOS reports no free memory figure at all: then the limit is
  never noted and the app does open.
- Text Edit set aside: yes, without Apple's model. After two keyboards in a row that ended in its cleanup, the limit is
  noted as 0, and the app opens for up to a day, or until a new build or a cleanup that works. F46 chose this.
- A keyboard limit under 148 MB: yes, without Apple's model.
- For any dictation or any in Polished, whatever the model: iOS before 26, no Full Access, no microphone permission, an own
  cleanup server, Ribbon 1 not usable while Apple's speech recognition can't take over, less than 32 MB free, no microphone
  within 3 s. A live session is used while there is one.

## Failed on the way

- My first version made the app use 0.8B too when both are there. A CoreTests test that waits for 2B to load then hung,
  and F28's numbers spoke against it, so it was taken back.
- The first run of `tools/check.sh` stopped because a file was edited during it. Run again on the final code, it passed.

## Files

- `iphone.sh`: the check for the Test iPhone, written and not run yet (B16a1).

## Not verified

- Anything on the iPhone: the fresh setup, the app opening before the fix, the take staying in Notes after it (B16a1).
- How the new note on the 2B row looks (B16a1).
