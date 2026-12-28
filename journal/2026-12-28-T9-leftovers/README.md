# T9: tools/device-test.sh survives what an earlier run left on the test iPhone

A run that stopped early could leave things on the test iPhone that broke the next run. Now the script closes or
removes them first.

## What changed

- The script closes any question of iOS left on the screen before it installs (`wda dismiss`, which answers Don't
  Allow or Cancel), then uninstalls the app, because the answer counts for the next install until the app is removed.
  Downloaded models should stay, as they are in the App Group (not yet seen). The old tap on Allow after the install is gone, as the question
  is closed before it.
- When `ui up` fails, the script closes a WebDriverAgent left from a cut-off run (`ios kill com.ryha.wda.xctrunner`)
  and tries once more.
- `tools/wda.py` asks once more, after 3 seconds, for what only looks (wait, text, seen and the like). It never repeats
  a touch, since the first may have landed. This file was outside T9's file list. Its note suggested the change: T11
  had worked around the dropped connections in its own script.
- `docs/device-testing.md`: the gotchas in section 6 and the `wda dismiss` command in section 2 describe the above.

## Checked

On the test iPhone, with `check.sh WORKDIR` in this folder (`bash check.sh WORKDIR`, a new folder). It uses
`leave-prompt.sh`, a `--then` file. All passed on 2026-12-28, on the first try.

1. A run with `--keep` ended with the microphone question on the screen (`IFIZBOX_UI_TIDY=0`, so the rig did not tidy
   the screen).
2. The next plain run said "closed a question left on the screen: Allow “OpenWhispr Local” to access your microphone?
   ..." and passed.
3. WebDriverAgent was frozen with SIGSTOP (`pymobiledevice3 developer dvt signal PID 17`), and curl confirmed it no
   longer answered. The next run said "WebDriverAgent does not answer: closing it and starting it again" and passed.

These were also the real runs of T10's lock: the first waited for another project's task to give the phone back.

Dropped connections were checked against a small local server that cut off the first request of each kind. `text`
was asked again and got its answer. `stop` (not a look) was sent once and failed, as designed.

The phone was left clean: the last run removed the app, its keyboard and its data.

## Not verified

- A connection dropped by the real WebDriverAgent. It did not happen in these runs.
- More than one question on the screen at once.
- A run with `--keep` after a left question, so that the downloaded models really stay after the uninstall was not
  seen.
