# For tools/device-test.sh --then: two checks from the "Try these by hand" list, on the test iPhone.
#   1. A meeting's summary written by a cleanup server: OWL_SERVER (address), OWL_SERVER_KEY, OWL_SERVER_MODEL.
#   2. Two dictations in a row in real email, URL, name and plain fields, on the page OWL_PAGE in Safari.
# server.py beside this file is both the server and the page, and writes what the fields hold to OWL_VALUES.
# WebDriverAgent now and then drops a connection. Asked again it answers, which is safe for what only looks.
wda() {
  python3 -I "$root/tools/wda.py" "$@" && return
  case $1 in wait|text|seen) sleep 3; python3 -I "$root/tools/wda.py" "$@" ;; *) return 1 ;; esac
}
# The iPhone's Tailscale is on demand: opening its app connects it, and nothing is switched.
vpn() { ui launch io.tailscale.ipn.ios; wda wait "label == 'Connected'" 30; sleep 2; }

say "a cleanup server, and Ribbon 1"
vpn
open_app; wda tap "name == 'openSettings'"; sleep 1
ui swipe 589 1900 589 900 0.4; sleep 1  # the row is below the end of the screen
wda tap "label BEGINSWITH 'Cleanup server'"; sleep 1
wda tap "name == 'serverAddress'"; sleep 1; ui type "$OWL_SERVER"
wda tap "name == 'serverKey'"; sleep 1; ui type "$OWL_SERVER_KEY"
wda tap "name == 'serverModel'"; sleep 1; ui type "$OWL_SERVER_MODEL"
wda tap "name == 'testServer'"
said=$(wda text "name == 'testOutcome'" 70)
say "Test button: $said"
case $said in Works*) ;; *) fail "the iPhone does not reach the server" ;; esac
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200

say "a meeting, summarized by the server (no summary model is on the phone)"
vpn
open_app -testInput "$input"; wda tap "name == 'openMeetings'"; wda tap "name == 'startMeeting'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wda wait "name == 'meetingElapsed'" 20
sleep 45
wda tap "name == 'endMeeting'"
wait_log "summary by $OWL_SERVER_MODEL" 300
wda tap "label CONTAINS '0:4' OR label CONTAINS '0:5'" 5; sleep 2; shot server-summary

say "real fields, Raw"
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 loaded' 120
vpn; ui open "$OWL_PAGE"; sleep 4
for field in Email URL Name Plain; do
  wda tap "label == '$field field' OR placeholderValue == '$field field'"; sleep 1
  use_keyboard Raw; wda key Raw; sleep 1
  for n in 1 2; do wda key Dictate; sleep 6; wda key Stop; sleep 4; done
  shot "field-$field"
  grep -F "\"$field field\"" "$OWL_VALUES" | tail -1 || fail "nothing was inserted in the $field field"
done
app_log; tail -12 "$out/app-log.txt"
