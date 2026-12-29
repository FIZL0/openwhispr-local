# B12: the app crashed when it logged free memory after a memory warning

In the Simulator, a memory warning crashed the app. It now logs "0 MB free" there and stays open. Nothing changes on an iPhone.

## Cause

In the Simulator, `os_proc_available_memory()` returns -1. `MemoryProbe.availableBytes()` (`ios/Sources/App/MemoryProbe.swift`) did `UInt64(-1)`, which traps. T14 and T16 had already seen the -1.

## Fix

`availableBytes()` turns a negative number into 0. It is fixed there and not in `memory()` in `DictationSession.swift`, because every reader of `MemoryProbe` would crash the same way: model loading, the meeting summary log, and the dictation keyboard's log. 0 already means "iOS sets no limit" in `RibbonKillGuard`.

- Simulator: the log says "0 MB free". The app does not load models ahead there, since the budget sees 0.
- iPhone: the number is never negative, so nothing changes.

Docs: `docs/device-testing.md` has the crash warning replaced by a note about "0 MB free". The advice not to terminate Contacts stays, as it is about iOS linking the old keyboard process.

## Check

[memwarn.sh](memwarn.sh) on a temporary iPhone 18 Pro Simulator, iOS 27.2. It opens the app, sends a memory warning, and compares the app's pid before and after 8 s.

- Before the fix, on main (4aba7a2): FAILED, the app closed. The check failed on main before the fix. Crash report: "guest exception 8", x0 = ffffffffffffffff (-1), in OpenWhisprLocal `memory()` + 232, called from the memory warning observer in `DictationSession.init`.
- After the fix: PASSED, same pid 3322 before and after. Log lines:
  - "memory warning, memory 34 MB, 0 MB free"
  - "Ribbon 1 not loaded, memory 35 MB, 0 MB free"

## Failed on the way

The temporary Simulator `owl-b12` was booted, and the app installed on it, while F24 (another project's task) held the Simulator lock. The command went on after the lock was refused. F24's device was not touched. `owl-b12` was stopped, and testing began only after the lock was free.

## Noticed, not changed

`KeyboardViewController.swift` reads `os_proc_available_memory()` directly, as a signed Int. It does not crash, but with -1 the keyboard in the Simulator thinks there is too little memory to record.

## State

`owl-b12` is deleted and the lock is freed.

## Not verified

- On an iPhone: not run. There the number is a real size, so `max(0, n)` changes nothing.
- iPhone SE simulator: not run. It takes the same code path.
