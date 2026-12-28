# one model paused, the other not; iOS closes the app through the Full Access switch
status() { wda text "name BEGINSWITH 'status $1'" 5 2>&1 || true; }
models() { wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 2; }
wda launch "$app" -testReset; sleep 4
wda tap "name == 'setupNext'"; sleep 6
wda tap "name == 'setupLater'"; sleep 1
models; shot 1-models
wda tap "type == 'XCUIElementTypeButton' AND label BEGINSWITH 'Pause'"; sleep 2; shot 2-paused
say "ribbon: $(status ribbon-1) | edit: $(status openwhispr-text-edit-2b)"
wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2
wda tap "name == 'KEYBOARDS'" 8
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 3
ui launch $app; sleep 4
if wda wait "name == 'openSettings'" 3; then say "iOS had closed the app"; models; else say "the app was still open"; fi
shot 3-after
for i in 1 2 3 4; do say "ribbon: $(status ribbon-1) | edit: $(status openwhispr-text-edit-2b)"; sleep 4; done
paused=$(status ribbon-1)
case $paused in Paused*) ;; *) fail "it did not stay paused: $paused" ;; esac
wda tap "type == 'XCUIElementTypeButton' AND label BEGINSWITH 'Resume'"; sleep 6; shot 4-resumed
say "ribbon: $(status ribbon-1) | edit: $(status openwhispr-text-edit-2b)"
for i in $(seq 12); do
  sleep 5; now=$(status ribbon-1); say "$(date +%T) ribbon: $now"
  case $now in "${paused#Paused at }"|Paused*) ;; *) break ;; esac
done
shot 5-went-on
case $now in "${paused#Paused at }"|Paused*) fail "Resume did not go on" ;; esac
