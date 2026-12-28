# For tools/device-test.sh --then: records a two-speaker wav as a meeting, and checks its speakers, its summary, the
# export and the deleting. Build first with the wav, then run without building (the wav is long):
#   OWL_TEST_WAV=two-speakers.wav ios/build.sh --device
#   tools/device-test.sh --no-build --then journal/2026-12-26-F6-meeting-summary/iphone.sh
# MEETING_SECS is the length of the wav.
secs=${MEETING_SECS:-150}
up() { ui swipe 589 1900 589 900 0.4; sleep 1; }
installed() { wda wait "name == 'status $1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" "$2"; }
get() {  # get TITLE ID SECS
  if installed "$2" 2 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'" 5
  installed "$2" "$3"
}
say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
get 'Ribbon 1' ribbon-1 900
up; get 'Speaker labels' speaker-labels 300; shot models-speakers
up; get 'Qwen 3.5 2B' 'qwen3.5-2b-q4_k_m' 1200; shot models-summary

say "a meeting of $secs s"
open_app -testInput test-input.wav; wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wda wait "name == 'meetingElapsed'" 20
sleep "$secs"
wda tap "name == 'endMeeting'"
wait_log ': 2 speakers in' 120
wda tap "label CONTAINS 'writing summary' OR label CONTAINS '2:'" 5
sleep 1; shot writing-summary
wait_log 'summary by' 300
sleep 1; shot meeting-top; up; shot meeting-2; up; shot meeting-3; up; shot meeting-4

say "naming a speaker and the meeting"
for i in 1 2 3 4; do ui swipe 589 900 589 1900 0.3; done
# A tap at the right end puts the cursor behind the title. The dictation keyboard is the one that opens.
wda wait "name == 'meetingTitle'"; ui tap 1080 522; sleep 1; wda set "name == 'meetingTitle'" ' launch'; wda key Return; sleep 1
case $(wda text "name == 'meetingTitle'") in *M' launch') ;; *) fail "the title is not changed" ;; esac
shot title
for i in 1 2 3 4 5 6; do wda wait "name == 'speaker 1' AND visible == 1" 1 2>/dev/null && break; up; done
wda tap "name == 'speaker 1'"; sleep 1; wda set "type == 'XCUIElementTypeTextField' AND placeholderValue == 'Name'" 'Ryan'; shot naming; wda tap "label == 'Save'"
sleep 1; shot named

say "exporting"
for format in Markdown 'Plain text'; do
  wda tap "name == 'exportMeeting'"; sleep 1; wda tap "label == '$format'"; sleep 3; shot "share-$format"
  wda tap "label == 'Save to Files'"; sleep 3; shot "files-$format"
  # The folder the app's Documents are in, where this script can read the file. The second time it is open already.
  # Never saves anywhere else: the other folders are other apps'.
  here="type == 'XCUIElementTypeButton' AND label BEGINSWITH 'OpenWhispr Local, Actions'"
  if ! wda wait "$here" 2 2>/dev/null; then
    ui swipe 589 1900 589 900 0.4; sleep 1; shot "folders-$format"
    wda tap "type == 'XCUIElementTypeCell' AND label BEGINSWITH 'OpenWhispr Local,'"
    wda wait "$here" 5
  fi
  # Save, by its place: WebDriverAgent gives places in this sheet from the sheet's own corner.
  sleep 1; ui tap 1024 322; sleep 3; shot "saved-$format"
done
ios15 fsync --app=$app tree --path=/Documents
# The names have spaces in them.
ios15 fsync --app=$app tree --path=/Documents | grep -o '[^|/-][^|/]*launch\.[mt][dx]t*$' >"$out/exported" || fail "no exported file"
while read -r file; do
  ios15 fsync --app=$app pull --srcPath="/Documents/$file" --dstPath="$out" </dev/null
  [ -s "$out/$file" ] || fail "could not read back $file"
  python3 "$root/journal/2026-12-26-F6-meeting-summary/check-turns.py" "$out/$file" || fail "the turns in $file"
done <"$out/exported"
[ "$(wc -l <"$out/exported")" = 2 ] || fail "not two exported files"

say "deleting"
wda tap "name == 'moreMeeting'"; sleep 1; wda tap "label == 'Delete meeting'"; sleep 1; shot deleting
wda tap "label == 'Delete meeting' AND type == 'XCUIElementTypeButton'"
wait_log 'deleted with its recording' 20
wda wait "label == 'None yet.'" 10; shot deleted
