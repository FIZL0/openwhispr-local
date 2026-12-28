# The person closes the app in the app switcher during the download: it goes on when the app is opened again.
bar() { wda text "name == 'setupDownload'" 5 2>&1 || true; }
wda launch "$app" -testReset; sleep 4
wda tap "name == 'setupNext'"; sleep 6
say "before: $(bar)"
ui swipe 590 2550 590 1300 1.5; sleep 2; shot 1-switcher
ui swipe 590 1300 590 100 0.2; sleep 2; shot 2-closed
running=$(ios15 ps --apps 2>/dev/null || true)
case $running in *OpenWhisprLocal*) fail "the app was not closed" ;; esac
sleep 5; ui launch $app; sleep 4
first=$(bar); say "after: $first"; sleep 8; then=$(bar); say "after: $then"; shot 3-after
case $first$then in *stopped*) fail "it looks stopped" ;; esac
[ "$first" != "$then" ] || fail "it did not go on"
