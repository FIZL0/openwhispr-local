# openwhispr-local

OpenWhispr Local: an unofficial, account-free fork of OpenWhispr's iPhone app as a small native Swift app — a
Hex-style dictation keyboard with Ribbon 1 (speech) and OpenWhispr Text Edit (cleanup) running on the phone.
Read `docs/superpowers/specs/2026-12-25-openwhispr-local-design.md` before any task: it is the spec.

- `ios/` the app + keyboard extension, built on Linux like `~/repos/comeover/ios` and `~/repos/iFizBox`
  (`docs/native.md`). Read comeover's `ios/README.md` Gotchas first. Reuse their approach; never edit those repos.
- Upstream source (MIT, reference): `git clone --depth 1 --filter=blob:none --sparse https://github.com/OpenWhispr/openwhispr`
  then `git sparse-checkout set openwhispr-mobile`, into your scratchpad (never into this repo). Copied files keep
  their MIT header and get a line in `NOTICE`.
- Build env defaults: `SWIFT_TOOLCHAIN=~/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04`,
  `IOS_SDK=~/.local/share/ios-sdk/iPhoneOS27.1.sdk`, rustup's `ld64.lld`.
- Gate: `tools/check.sh`. Each part that exists keeps its own check green.

## Hard rules
- No network calls the user did not configure: no accounts, telemetry, analytics, crash reporting, update pings.
  Only model downloads from Hugging Face (on the user's tap) and the user's own servers.
- It is unofficial: README and About say "not affiliated with OpenWhispr / Gizmo Labs". Keep the upstream MIT notice.
- Every merge that changes the app puts its build on the person's shared app source by itself (`tools/publish.sh`,
  the runner's merge hook): never send one by hand from a task, and no Taildrop or notify. Never ask the person to
  install, try or report on a build; the plan's last task tells them when the app is finished. Test on the devices
  yourself, under their locks: the iPhone 15 Pro (`~/repos/iFizBox/tools/ui-15.sh`, `docs/iphone15.md` there) for
  anything on-phone, the iOS Simulator (`tools/ui-sim.sh`, `docs/simulator.md` there) for layout, and
  `tools/device-test.sh` here once it exists. Device busy: wait for it. What neither can show (an iPhone 18 Pro)
  goes under **Not verified** in the journal; it never blocks a task.
- Never lose a dictation: on any cleanup failure, insert the raw transcript.
- Commits as FIZL0 (repo config handles it).
- One plain shell command at a time; delete only paths named in full; never `git reset --hard`, `git clean`,
  `git stash`, `git push --force`.

Tasks: this repo is worked by agent-runner. Use the agent-runner skill (or run `agent-runner guide`): queue work
with `agent-runner plan add`, never edit the plan's TODO.md by hand, never merge task/* or wip/* branches. Asked to
do something now? Use `agent-runner take "what" --kind K`; never edit the main checkout.
