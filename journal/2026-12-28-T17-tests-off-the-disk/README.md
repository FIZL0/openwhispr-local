# T17: the Linux tests run off the disk, so LiveChunksTests no longer stalls

LiveChunksTests ran over its 300 s limit in ios/check.sh when the disk was very busy (seen in F33a), and nothing was printed.

## Cause

Each Desk in the test uses a real UserDefaults suite, which is a plist in ~/.config on the btrfs disk. inotifywait counted about 5,260 file events there in one run. The results folder was not the cause here: /tmp is already in memory on this machine.

## What changed

- `ios/check.sh` runs all the Linux tests with HOME, XDG_CONFIG_HOME and TMPDIR in one new folder under /dev/shm, removed at the end. Without /dev/shm it uses the usual temporary folder.
- When the 300 s limit stops a test program, it prints "ios check: NAME was stopped: it ran over its 300 s limit" and still exits 124. It names the test program, not the case inside it.
- The limit is unchanged. LiveChunksTests.swift needed no change.

## Checked

Beside a script with 24 threads that wrote and synced 6 KB files on the same disk (24 to 1,606 files a second):

- `tools/check.sh` passed in 133 s, with 0 test settings file events in ~/.config and 4,120 in /dev/shm.
- LiveChunksTests alone, three times each, alternating: on disk 113, 245 and 119 s; in memory 6.7, 7.0 and 6.7 s.
- With the limit cut to 0.01 s in a temporary copy of the script, the message named the test (CleanupGuardsTests), the exit was 124, and the folder in /dev/shm was gone.

The original stall over 300 s was not reproduced; the longest on-disk run was 245 s.

## Left over

- Earlier runs left over 100 owl-tests-*.plist files in ~/.config (116 counted at the start). They are not removed, since they are outside the worktree. New gate runs add none.
- A small empty folder from the measuring, /dev/shm/owl-measure.*, goes at the next restart.

## Not verified

- A machine without /dev/shm (the fallback folder).
