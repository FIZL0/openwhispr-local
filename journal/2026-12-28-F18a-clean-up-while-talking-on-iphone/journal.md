# F18a: 'Clean up while I talk' timed on the iPhone 15 Pro

With the setting on, the text comes about 1 s after Stop, however long the dictation is. With it off, it takes 2 s at
15 s and 26 s at 160 s. No code of the app was changed: the pauses need no tuning.

The setting is F18 (`journal/2026-12-28-F18-clean-up-while-talking/journal.md`). This folder holds the iPhone run.

## Setup

- Two rounds of the same synthetic talk (one Piper voice, `talk.txt`), in Polished mode, with Text Edit 2B.
- iPhone 15 Pro, test build. The sound was fed in place of the microphone.
- The sound recorded was 15.6-16.3 s, 59.6-61.1 s and 161.9-162.9 s long. Each Stop fell inside a long silence.
- Run with `iphone.sh`: `tools/device-test.sh --no-build --then journal/2026-12-28-F18-clean-up-while-talking/iphone.sh`.

## Times

Seconds from Stop to text (the log's "text N s after stop"):

| about | on, round 1 / 2 | off, round 1 / 2 | stretches done before Stop |
|-------|-----------------|------------------|----------------------------|
| 15 s  | 1.22 / 1.22     | 2.03 / 2.02      | 1                          |
| 60 s  | 1.12 / 1.16     | 6.47 / 6.45      | 6                          |
| 160 s | 0.89 / 0.83     | 26.23 / 26.71    | 17                         |

- No dictation fell back to the whole. All six runs with it on said "clean up while talking: N stretches before stop".
- Memory with it on was 998-1034 MB, with about 2.35 GB free. With it off it was the same, but 443 MB
  after the 160 s ones (why was not looked into). The log has no low-memory note.

## Texts

Both rounds gave the same text. At 15 s and 60 s, on and off are identical, letter for letter. At 160 s they differ in
four places:

| talk.txt             | off                        | on                          |
|----------------------|----------------------------|-----------------------------|
| the dog can stay     | the Dodd can stay          | the dog can stay            |
| a new watering can in the shed | a new watering in this shed | a new water ink in this shed |
| right behind the door | right behind the door     | right, behind the door      |
| around seven tonight | around 7 tonight           | around seven tonight        |

No join reads badly. No sentence is broken, no word is lost or doubled, and no capital is wrong at a join.

The 15 s text is the same with the setting on and off:

> Hi Sarah, I just got off the phone with the builders. They can start on the kitchen on Tuesday morning. We need to have
> everything out of the cupboards by then. Could you ask your brother for some boxes?

The other texts are in this folder: `text-on-*.txt` and `text-off-*.txt` (round 1). The 14, 58 and 160 in the names are
the seconds.

## Settings row

`setting-on.png`: the icon, the label and the switch line up with the rows around it. The note under the group explains
the trade-off.

## Discard during the recording

With the setting on, 14.9 s of sound were recorded and then discarded. Nothing was inserted. Safari's field kept only the
address of the page that was open there. The session was ready at once.

## Failed on the way

- The first run (one round) had Stop about 7.5 s late, in mid-speech. WebDriverAgent takes 7 to 8 s to find the keys
  Dictate and Stop. So the ends of its texts could not be compared.
- `iphone.sh` now takes that off the sleep (`LAG`). Its texts agree with the later ones otherwise.
- `iphone.sh` also skips a model that is already downloaded.

## Found on the way

With the setting off, at 160 s, the cleanup's guesses stop working part way: 421 steps, 124 of 194 guesses right, and
22 s of reply. At 60 s it took 33 steps, with 148 of 189 right. Both rounds show the same. Filed as a follow-up, plan
id B2.

## Not verified

- A real voice in a real room, so the pause limits are not tested. Here there was one synthetic voice and clean silences.
- Whether the waveform stays smooth while the models work. This was not measured: the recordings had their full length.
- An iPhone 18 Pro: none here.
