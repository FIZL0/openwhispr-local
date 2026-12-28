# T10: two runs of tools/device-test.sh at once

Two runs of `tools/device-test.sh` could use the test iPhone at the same time. Now they cannot.

## What changed

- The lock's owner name has the run's process ID: `owl-<ID>-<process ID>`. The rig lets one name in twice, so two
  runs from one branch shared the phone, and the first to end freed the lock under the other.
- `wda` and `ios15` go past `ui-15.sh`'s own check, so they first take the lock again under the same name. That fails
  when another run has it, and refreshes it otherwise, so a long wait does not make it stale.
- The end of the run makes the same check before any clean-up. If the run has lost the lock, it stops, cleans up
  nothing and leaves the other run's lock alone (exit 1).
- If the lock was freed and nobody has it, the run takes it back and goes on.

## Checked

`two-runs.sh` in this folder, with `WORKDIR` a new folder: `bash two-runs.sh WORKDIR`. It uses a fake rig folder
(`OWL_IFIZBOX`), a fake `ios` and a fake `python3`, but iFizBox's real lock code on its own lock folder. No phone was
touched. It needs a build in `ios/build` (`--no-build`).

- The second of two runs from one worktree waited, then got its turn.
- The lock was given back at the end.
- A run whose lock was taken stopped before the next command, cleaned nothing up, and left the other run's lock alone.

Passed. Nothing failed on the way.

## Not verified

The simulator's lock (`ui-sim.sh`) uses the same code path, but no simulator run was made. A real run on the test
iPhone is made with T9, in T9's journal.
