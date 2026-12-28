#!/usr/bin/env bash
# Build the unsigned IPA and put it on the shared, tailnet-only app source (ipa-send; docs/SETUP.md).
# The runner runs it after every merge ([hooks] merge in runner.toml). It does nothing when nothing the app is built
# from changed since the last build it published. A failure publishes nothing, and the next merge tries again.
set -euo pipefail
cd "$(dirname "$0")/.."
export SWIFT_TOOLCHAIN=${SWIFT_TOOLCHAIN:-$HOME/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04}
export IOS_SDK=${IOS_SDK:-$HOME/.local/share/ios-sdk/iPhoneOS27.1.sdk}

inputs=(ios NOTICE docs/licenses ':!ios/tests' ':!ios/README.md' ':!ios/check.sh')
state=$(git rev-parse --path-format=absolute --git-common-dir)/owl-published  # the last published commit
head=$(git rev-parse HEAD)
last=$(cat "$state" 2>/dev/null || true)
# With no last commit, or one git does not know, git diff fails: publish.
if [ -n "$last" ] && git diff --quiet "$last" "$head" -- "${inputs[@]}" 2>/dev/null; then
  echo "publish: the app has not changed since ${last:0:7}; nothing to do"
  exit 0
fi

notes=$(git log --no-merges -n 20 --format='- %s' ${last:+"$last..$head"} -- "${inputs[@]}" 2>/dev/null || true)
ios/build.sh --unsigned
ipa-send ios/build/OpenWhisprLocal-unsigned.ipa --icon ios/icon/AppIcon1024.png \
  --about "On-device dictation keyboard. Unofficial: not affiliated with OpenWhispr / Gizmo Labs." \
  --notes="Development build, not the finished app.
${notes:-New build.}"
printf '%s\n' "$head" > "$state"
