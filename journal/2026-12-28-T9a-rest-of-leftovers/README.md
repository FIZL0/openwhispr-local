# T9a: the rest of T9

T9a is "the rest of T9". T9's code was complete and tested, but its session ended while it waited for its spec review,
before it ran `agent-runner done`, so the runner landed it as "part". The rest was that review, and what T9 had listed
under Not verified.

## Review

A fresh reviewer read T9's diff again and found nothing missing. One fix was made: after a left question, the script
ignored a failed uninstall, so a run could go on with the microphone denied. Now it lists the apps and stops if the app
is still there, or if the list cannot be read.

Left as is: "WebDriverAgent does not answer" is also printed when `ui up` fails for another cause, such as the phone
being off USB. The real error is printed just above it, and the second try is harmless.

## Checked

On the test iPhone, with `check.sh WORKDIR` in this folder (2026-12-28, passed on the first try). Runs 2 and 3 used the
script with the fix.

1. A `--keep` run downloaded Ribbon 1 (557 MB) and ended with the microphone question on the screen.
2. The next `--keep` run closed the question, uninstalled and installed the app, and passed. The Models screen still
   said Ribbon 1 "downloaded", with no new download.
3. A plain run passed and cleaned up.

Two questions at once were closed by `wda dismiss`, but against a small local stand-in for WebDriverAgent, not on the
phone.

The new stop was checked with the script's own lines and a stand-in for the `ios` tool: it stops when the app is still
listed and when the list cannot be read, and goes on when the app is gone. The listed line has the form the test iPhone
gives (`com.ryha.openwhisprlocal OpenWhispr Local 0.1.195`).

The phone was left clean: the app and its data were removed.

## Not verified

- A connection dropped by the real WebDriverAgent. It did not happen in these runs. T9 checked it against a local server.
- Two real questions of iOS at once.
- A real failed uninstall. None failed in the runs.
