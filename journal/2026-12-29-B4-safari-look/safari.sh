# A --then file for tools/device-test.sh: Safari left running while the iPhone goes from dark to light and from light to
# dark, with the dictation keyboard open, and with Safari in the background and the keyboard opened again. Then the test
# field that asks for a dark keyboard, on a light iPhone. A build that logs "B4 " lines gets them in look.log.
#   tools/device-test.sh --out DIR --then journal/2026-12-29-B4-safari-look/safari.sh
# Then: python3 journal/2026-12-29-B4-safari-look/contrast.py DIR
look=$(wda look '?')
say "the iPhone's look was $look"
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
address() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
again() { address; wda seen Polished 4 2>/dev/null || use_keyboard; sleep 1; }
reopened() { wda tap "label == 'Close' OR label == 'Cancel' OR label == 'close'" 5; sleep 2; again; }  # without leaving Safari
took() { shot "$1"; echo "$(date +%H:%M:%S) $1" >>"$out/times.txt"; }

wda stop com.apple.mobilesafari
wda look dark; sleep 1
again; took safari-1-dark
wda look light; sleep 2; took safari-2-light-while-open
reopened; took safari-2b-light-reopened-in-safari
ui home; sleep 1; again; took safari-3-light-opened-again
ui home; sleep 1; wda look dark; sleep 2; again; took safari-4-dark-from-background
ui home; sleep 1; wda look light; sleep 2; again; took safari-5-light-from-background
wda look dark; sleep 2; took safari-6-dark-while-open
reopened; took safari-6b-dark-reopened-in-safari
ui home; sleep 1; again; took safari-7-dark-opened-again

wda look light; sleep 1
open_app -testDarkKeyboard; wda tap "name == 'darkField'"; use_keyboard; sleep 1; took field-8-dark-asked-on-light
wda look "$look"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -a 'B4 ' "$out/syslog.log" >"$out/look.log" || true
