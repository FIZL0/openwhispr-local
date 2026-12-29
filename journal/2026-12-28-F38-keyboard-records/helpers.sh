# What iphone.sh and interruptions.sh share.
R=OpenWhisprLocal/Recordings
front() { curl -s -m 20 http://127.0.0.1:8100/wda/activeAppInfo | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["value"]["bundleId"])'; }
tap_if() { wda tap "type == 'XCUIElementTypeButton' AND name == '$1'" "${2:-3}" 2>/dev/null || true; }
notes() { ui launch com.apple.mobilenotes; sleep 2; }
# Notes opens the note it had, with or without a keyboard.
focus() { wda wait "name == 'Next keyboard'" 3 2>/dev/null || { ui tap 590 500; sleep 2; }; }
new_note() { notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; use_keyboard; }
app_closed() { ! ios15 ps 2>/dev/null | grep -q '"OpenWhisprLocal"' || fail "the app is running"; }
# `ios file ls` never ends when the folder is not there.
files() { still_ours; timeout 15 ios --udid="${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" file ls --app-group="$group" --path=$R 2>/dev/null | grep -o '[0-9A-F-]\{36\}\.wav' | sort -u || true; }
new_wav() {  # new_wav NAME: the one wav that was not there before, pulled as NAME.wav, and its note as NAME.json
  local f
  f=$(files | grep -v -F -x -f "$out/known" | head -1)
  [ -n "$f" ] || fail "no new wav ($1): $(files | tr '\n' ' ')"
  echo "$f" > "$out/last"
  pull_wav "$1"
}
pull_wav() {
  local f; f=$(cat "$out/last")
  ios15 file pull --app-group="$group" --remote="$R/$f" --local="$out/$1.wav" >/dev/null 2>&1
  ios15 file pull --app-group="$group" --remote="$R/${f%.wav}.json" --local="$out/$1.json" >/dev/null 2>&1
  say "$1: $(ffprobe -v error -show_entries format=duration:stream=sample_rate,channels,codec_name -of csv=p=0 "$out/$1.wav" | tr '\n' ' ') $(cat "$out/$1.json")"
  ffmpeg -hide_banner -i "$out/$1.wav" -af volumedetect -f null - 2>&1 | grep -E 'mean_volume|max_volume' || true
}
known() { echo none > "$out/known"; files >> "$out/known"; }
seconds() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/$1.wav"; }

allow_microphone() {  # also checks that the app is opened while it is not allowed
  say "without the microphone permission the app is opened"
  open_app -testKeyboardRecords; sleep 1; wda stop $app; sleep 7
  known; new_note
  wda key Dictate; tap_if Open
  wda wait "type == 'XCUIElementTypeButton' AND name == 'Allow'" 10 || fail "the app did not ask for the microphone"
  shot 10-no-permission
  [ "$(front)" != com.apple.mobilenotes ] || fail "still in Notes"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'"; sleep 6
  [ -z "$(files)" ] || fail "the keyboard recorded without the permission"
  wda stop $app; sleep 7  # the session's heartbeat runs out
}
