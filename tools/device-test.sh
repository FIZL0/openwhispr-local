#!/usr/bin/env bash
# Test the app and its keyboard on a device, with no person (docs/device-testing.md):
#   tools/device-test.sh                 on the test iPhone: build, sign, install, turn the keyboard on with Full
#                                        Access, type with it in a text field, see that the app and the keyboard share
#                                        the App Group, feed the test wav in, save screenshots and the log, clean up
#   tools/device-test.sh sim             in the simulator: install, open, screenshot (layout only)
# Options:
#   --then FILE   after that, run FILE (a bash file, sourced here: it has the functions below), then clean up
#   --wav FILE    the speech to feed in instead of the bundled sample (goes in as test-input.wav)
#   --out DIR     a new or empty folder for screenshots and the log (default ios/build/device-test/<date-time>)
#   --no-build    use the build already in ios/build
#   --keep        leave the app, its keyboard and its data on the device, and start with the models an earlier --keep
#                 run downloaded; clean up with a run without it
# It takes the device's lock through iFizBox's ui-*.sh (waiting up to OWL_DEVICE_WAIT seconds, default 2400) and gives
# it back however it ends. Exit 0: every check passed. 1: one failed. 75: the device stayed busy.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
rigs=${OWL_IFIZBOX:-$HOME/repos/iFizBox}/tools
app=com.ryha.openwhisprlocal
export SWIFT_TOOLCHAIN=${SWIFT_TOOLCHAIN:-$HOME/.local/share/swift/swift-6.4.2-RELEASE-ubuntu24.04}
export IOS_SDK=${IOS_SDK:-$HOME/.local/share/ios-sdk/iPhoneOS27.1.sdk}

say() { echo "device-test: $*"; }
fail() { say "FAILED: $*" >&2; exit 1; }

device=iphone then_file='' wav='' out='' build=1 keep=0
while [ $# -gt 0 ]; do
  case $1 in
    iphone|sim) device=$1 ;;
    --then) then_file=$(realpath -e "$2"); shift ;;
    --wav) wav=$(realpath -e "$2"); shift ;;
    --out) out=$(realpath -m "$2"); shift ;;
    --no-build) build=0 ;;
    --keep) keep=1 ;;
    *) sed -n '2,15p' "$0"; exit 2 ;;
  esac
  shift
done
[ -n "$out" ] || out=$root/ios/build/device-test/$(date +%Y%m%d-%H%M%S)
mkdir -p "$out"
[ -z "$(ls -A "$out")" ] || fail "$out is not empty: an old log or picture there could pass for this run's"
# The lock's owner. Prefixed: iFizBox's own tasks have the same ids, and its ui-release.sh frees locks by id. With this
# run's process ID: the rig lets an owner in twice, so two runs on one branch would share the device.
branch=$(git -C "$root" rev-parse --abbrev-ref HEAD)
me=owl-${branch#task/}-$$
if [ $device = iphone ]; then rig=$rigs/ui-15.sh; else rig=$rigs/ui-sim.sh; fi

# --- for a --then file ---------------------------------------------------------------------------------------------
ui() { sh "$rig" "$me" "$@"; }                        # iFizBox's own commands: ui tap X Y, ui open URL, ui home …
# Without AGENT_SLOT: iFizBox's ui-release.sh frees a lock that names its slot number, and slots count from 1 there too.
lock() { env -u AGENT_SLOT sh "$rig" lock "$me"; }
# `ui` commands check the lock themselves; what goes past them asks here. Locking again is the check: it fails when
# another run has the device, and keeps our lock from going stale in a long wait.
still_ours() { lock 2>/dev/null || { say "another run has the device's lock now" >&2; exit 1; }; }
wda() { still_ours; python3 -I "$root/tools/wda.py" "$@"; }  # by name, the test iPhone only: wda tap "name == 'Allow'" …
ios15() { still_ours; (cd "${IFIZBOX_15_RIG:-$HOME/.local/share/ifizbox-rig}" && ios --udid="${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" "$@"); }
shot() {  # shot NAME: a screenshot in the output folder
  if [ $device = iphone ]; then ios15 screenshot --output="$out/$1.png" >/dev/null 2>&1; else ui shot "$out/$1.png" >/dev/null; fi
  say "screenshot $out/$1.png"
}
open_app() { wda launch "$app" "$@"; }                # afresh; `open_app -testInput "$input"` for the test input
app_log() {  # app_log: the app's Documents/*.txt into the output folder
  local f
  for f in $(ios15 fsync --app=$app tree --path=/Documents 2>/dev/null | grep -o '[^|/-][^|/]*\.txt$'); do
    ios15 fsync --app=$app pull --srcPath="/Documents/$f" --dstPath="$out" >/dev/null 2>&1 || true
  done
}
wait_log() {  # wait_log TEXT SECS: wait for a line with TEXT in the app's log
  local end=$((SECONDS + $2))
  until app_log; cat "$out"/*.txt 2>/dev/null | grep -F -- "$1" >/dev/null; do
    [ $SECONDS -lt $end ] || fail "the app's log never said: $1"
    sleep 2
  done
}
last_opened() {  # the app's line about the keyboard, which is below the end of its first screen
  local try
  for try in 1 2 3; do
    if wda text "label BEGINSWITH 'Keyboard last opened'" 3 2>/dev/null; then return; fi
    ui swipe 590 1900 590 1300 >/dev/null
  done
  wda text "label BEGINSWITH 'Keyboard last opened'" 3
}
pick_keyboard() { wda hold "name == 'Next keyboard'"; wda tap "type == 'XCUIElementTypeCell' AND name BEGINSWITH '$1'"; }
use_keyboard() {  # use_keyboard [TEXT]: with a text field focused, switch to our keyboard; TEXT is something it shows
  local try
  for try in 1 2 3 4 5; do
    pick_keyboard 'OpenWhispr Local'
    if wda seen "${1:-Polished}" 6 2>/dev/null; then return; fi
    # The keyboard is up, but about every second time WebDriverAgent sees nothing inside it. Opened again, it does.
    say "WebDriverAgent can't see into the keyboard: opening it again ($try)"
    pick_keyboard English
  done
  fail "the keyboard never showed '${1:-Polished}'"
}

# --- the lock ------------------------------------------------------------------------------------------------------
installed=0 group=''
clean_up() {  # nothing of the test stays: the shared data (recordings too), the app, and with it the keyboard
  local left='' apps
  open_app -testReset && sleep 2 && left=$(ios15 file ls --app-group="$group" --path=/ 2>/dev/null)
  ios15 uninstall $app >/dev/null 2>&1  # also when the reset failed: the keyboard must not stay
  apps=$(ios15 apps --list 2>/dev/null) || return 1
  case $apps in *"$app "*) say "the app is still installed" >&2; return 1 ;; esac
  # What other apps with this group keep there is not ours to judge: only our own folder must be gone.
  [ -n "$left" ] || { say "could not see whether the App Group was emptied" >&2; return 1; }
  case $left in *'"OpenWhisprLocal'*) say "left in the App Group: $left" >&2; return 1 ;; esac
}
finish() {
  code=$?
  trap - EXIT
  set +e
  if ! lock 2>/dev/null; then  # touch nothing: another run is using it
    say "FAILED: lost the device's lock during the test, so nothing was cleaned up" >&2
    [ $code != 0 ] || code=1
    exit $code
  fi
  if [ $installed = 1 ]; then
    [ $code = 0 ] || { shot failed; ui source >"$out/failed.xml"; }
    app_log
    if [ $keep = 0 ]; then
      clean_up || { say "FAILED: could not put the iPhone back as it was" >&2; [ $code != 0 ] || code=1; }
    fi
  fi
  sh "$rig" unlock "$me"
  [ $code != 0 ] || say "passed: screenshots and log in $out"
  exit $code
}
take_lock() {
  local end=$((SECONDS + ${OWL_DEVICE_WAIT:-2400})) told=''
  until lock 2>"$out/lock.log"; do
    [ $SECONDS -lt $end ] || { cat "$out/lock.log" >&2; exit 75; }
    [ -n "$told" ] || { say "waiting: $(cat "$out/lock.log")"; told=1; }
    sleep 15
  done
  trap finish EXIT
  trap 'exit 130' INT TERM HUP
}

# --- build first: the lock is only held while the device is used ---------------------------------------------------
ipa=$root/ios/build/OpenWhisprLocal-device.ipa
if [ $build = 1 ]; then
  say "building"
  OWL_TEST_WAV=$wav "$root/ios/build.sh" --device >"$out/build.log" 2>&1 || { tail -30 "$out/build.log" >&2; fail "the build ($out/build.log)"; }
fi
[ -f "$ipa" ] || fail "no $ipa (run without --no-build)"
input=ribbon-sample.wav
if [ -n "$wav" ]; then input=test-input.wav; fi
take_lock

# --- the simulator: layout only ------------------------------------------------------------------------------------
if [ $device = sim ]; then
  # One left running for long can stop answering: start it again then.
  ui boot || { say "restarting the simulator"; ui shutdown || true; ui boot; }
  sleep 20  # it says booted before it takes an install (iFizBox's docs/simulator.md)
  ui install "$ipa"
  ui launch $app
  sleep 8
  shot sim-app
  if [ -n "$then_file" ]; then . "$then_file"; fi
  exit 0
fi

# --- the test iPhone ----------------------------------------------------------------------------------------------
ui up || {  # it does not start a WebDriverAgent again that still runs but no longer answers
  say "WebDriverAgent does not answer: closing it and starting it again"
  ios15 kill com.ryha.wda.xctrunner >/dev/null 2>&1 || true
  ui up
}
ui wake
# A question an earlier run left on the screen covers the app, also over a new install. The answer counts for the next
# install too, unless the app is removed first.
asked=$(wda dismiss)
if [ -n "$asked" ]; then
  say "closed a question left on the screen: $asked"
  ios15 uninstall $app >/dev/null 2>&1 || true  # it may not be installed
  apps=$(ios15 apps --list 2>/dev/null) || fail "could not see whether the app was removed"
  case $apps in *"$app "*) fail "the app could not be removed, so its answer to the question would stay" ;; esac
fi
say "installing"
installed=1
ui install "$ipa" --as-is
since=$(date +%s)
if [ $keep = 1 ]; then open_app -testReset -testKeepModels; else open_app -testReset; fi
has=$(wda text "label BEGINSWITH 'App Group:'" 20)
group=${has#App Group: }
case $group in group.*) ;; *) fail "the app says '$has'" ;; esac
old=$(last_opened)
case $old in *"not yet"*) ;; *) fail "the reset left old data in the App Group: $old" ;; esac

say "turning the keyboard on, with Full Access"
for try in 1 2 3 4 5; do  # just after an install Settings may not know the app yet, and stops at its list of apps
  wda stop com.apple.Preferences
  ui open "App-prefs:$app"
  if wda tap "name == 'KEYBOARDS'" 5 2>/dev/null; then break; fi
  [ $try != 5 ] || fail "Settings has no Keyboards row for the app"
done
wda on "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
# iOS asks only when it was off (it is still on after a run with --keep).
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
for switch in "name == '$app.keyboard'" "label CONTAINS 'Full Access'"; do
  wda wait "type == 'XCUIElementTypeSwitch' AND value == '1' AND $switch" 5
done
shot 1-keyboard-settings

say "typing with the keyboard"
open_app -testInput "$input"
wda tap "name == 'tryField'"
use_keyboard
for key in Comma Period 'Question mark' 'Exclamation mark' Delete Space Apostrophe; do wda key "$key"; done
sleep 1
shot 2-keyboard-typed
typed=$(wda text "name == 'tryField'")
case $typed in ",.? '") ;; *) fail "the text field has '$typed'" ;; esac

say "checking the test input and the shared App Group"
wait_log "test input $input: " "${OWL_INPUT_WAIT:-90}"
if cat "$out"/*.txt | grep -F "test input $input: 0.0 s" >/dev/null; then fail "the test input gave no sound"; fi
open_app
sleep 1
shot 3-app-saw-keyboard
seen=$(last_opened)
python3 -Ic '
import datetime, re, sys
said = re.search(r"opened: (.*)", re.sub(r"\s", " ", sys.argv[1]))
t = datetime.datetime.strptime(said[1], "%m/%d/%y, %I:%M:%S %p").timestamp()
sys.exit(not int(sys.argv[2]) - 1 <= t <= datetime.datetime.now().timestamp() + 5)' "$seen" "$since" ||
  fail "the app shows '$seen', not a time in this test: the App Group is not shared"
say "$seen"

if [ -n "$then_file" ]; then say "running $then_file"; . "$then_file"; fi
