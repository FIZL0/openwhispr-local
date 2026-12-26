# 2026-12-25 F7: session liveness and request safety

The keyboard must know whether the app is running before it sends a request to it. The rules are in
`ios/Sources/Core/SessionPolicy.swift`, in the shared core.

## What was done

- `ios/Sources/Core/SessionPolicy.swift`: upstream's KeyboardRecordingStartupGate, DarwinStartRequest,
  DarwinStopRequest, RecordingStopPolicy and CaptureLeasePolicy, copied from OpenWhispr commit 41454d8. The logic is
  unchanged. A few comments are fitted to this app. Also a new `SessionHeartbeat`.
- Tests: `ios/tests/SessionPolicyTests.swift`, 9 tests, passing on Linux: upstream's cases plus heartbeat cases.
- NOTICE entry for the copied code.

## How the heartbeat works

- The app writes `session_heartbeat_ms` (epoch milliseconds, as text) to the App Group every 1 s.
- The keyboard calls `SessionHeartbeat.route`. It says open the app when the stamp is missing or over 5 s old.
  Otherwise it sends the Darwin message.
- `stop` removes the stamp when a session ends, so the keyboard opens the app at once and does not wait 5 s.

## Decisions

- The timer is not in Core. The app owns it (F2 and F8). It must run on the main run loop in .common mode, as the
  comment in the file says.
- A stamp up to 1 s in the future counts as alive. Further ahead it does not, since the clock was probably set back.
  This is the same rule as upstream's start requests.
- Stamps are text because upstream's checks read text. `Date.epochMs` makes one. Core's IPC messages carry `sentAt`
  as a Date, and F2 turns it into a stamp with `sentAt.epochMs` for the freshness checks.

## What failed

None.

## Second session

The code, tests and NOTICE had already landed on main (bc322b5), but this journal had not and the task was not ticked. This session brought the journal over. The runner's rescue had filed the changed lines of F3 and F2 as new tasks F21 and F22, so their notes were moved to F3 and F2 and the copies dropped.

## Not verified

- The heartbeat between the app and the keyboard on the iPhone. Nothing calls it yet. F2, F3 and F8 wire it in.
