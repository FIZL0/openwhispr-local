# F41: a setting for where Polished text is cleaned up with the app closed

Settings > Cleanup > "With the app closed": "In the keyboard" (Apple's model, the default) or "Open the app" (Text Edit).
Both put cleaned text in the field on the Test iPhone, and the app opened only for "Open the app".

## How "Open the app" works

The keyboard records and transcribes, saves the raw text with the pending results, and sends the start message with the
transcript in it. It opens the app with the usual link, marked for a cleanup. The app cleans up with the microphone off,
hands the text back the usual way and goes back by itself. The raw text is inserted when the app can't be asked or
opened, answers with an error, does not answer in 10 s, or its cleanup fails.

## Decisions

- Nothing picked and no Apple Intelligence, but a Text Edit model is there: the app is opened. The keyboard could only
  insert raw text there. This is the default F40 asked to consider.
- The app comes up only after Done (or the 5 minute limit). A take a closed keyboard left, or one a lost microphone
  ended, is cleaned up in the keyboard, so the app never comes up unasked.
- The microphone stays off, so no session starts: the next dictation is recorded in the keyboard again.
- The row is hidden before iOS 26, where every dictation opens the app anyway.
- With an own cleanup server the app is opened for the whole dictation, as before.

## Measured on the Test iPhone (`iphone.sh`, `states.jpg`, speech in `said.txt`)

- In the keyboard: "We should meet on Wednesday at three. Please bring the final report."
- By the app: "So I think we should meet on Wednesday at 3. And please bring the final report with you."
- Cleanup in the app took 17.0 s the first time after the install, then 4.0 s.
- In `states.jpg` the line under the setting is the older, longer one; it is one sentence now.

## Fixed after the review

- An error from the app during a handover left the keyboard with only the error. It inserts the raw text now.
- A paused keyboard could give up on the app before it looked at what the app says.
- The line under the setting was two sentences.

## Known

- Whoever comes back more than 30 s after the cleanup finds the text in Recent, not in the field, as with every
  dictation.
- A new keyboard that appears before the app has given its first sign of life inserts the raw text. It was not seen.

## The second iPhone run did not happen

The run above passed whole, on the build before the review fixes. A second run, on the final build and with the `missing`
part, stopped while the keyboard was being turned on: the iPhone left USB at 09:34:59 and was not back 7 minutes later.
The clean-up run failed for the same reason, so the test app, its keyboard and both models are still on the iPhone.
`tools/device-test.sh` without `--keep` removes them.

## Not verified

- The final build on the iPhone. The review fixes are covered by Linux tests and `tools/check.sh`, which passes.
- A real iPhone without Apple Intelligence: only Linux tests. The part `missing` of `iphone.sh`,
  which acts as one, has not run.
- A handover that fails (app not opened, no answer, an error, Cancel), and an own server with this setting: Linux
  tests only.
- "Go back by itself" off after a cleanup ("Your text is ready"), the setup's try-it step with "Open the app", and the
  new row with the largest text sizes or in light: not looked at.
- Real speech into the microphone, iOS 26 and the iPhone 18 Pro.
