# A --then file for tools/device-test.sh, after states.sh with --keep: what Apple's accessibility inspector finds in the
# keyboard, moving its focus as VoiceOver does (inspector-*.txt; WDA's own view of the same moment is in *.xml), and what the keyboard
# shows while the app does not answer (it is paused with SIGSTOP before Done: late-*.png) and after it runs on.
#   tools/device-test.sh --keep --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
eval "$(sed -n '/^address()/,/^names()/p' "$root/journal/2026-12-28-F35b-hex-layout/states.sh")"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
look=$(wda look '?')
wda look dark; sleep 1
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
inspect() {
  names "$1"
  timeout 60 pymobiledevice3 developer accessibility list-items --udid "$udid" >"$out/inspector-$1.txt" 2>&1 || true
  say "inspector, $1: $(grep -oE '"spoken_description": "[^"]*"' "$out/inspector-$1.txt" | cut -d'"' -f4 | sed -n '/Open OpenWhispr\|^Raw/,/^Return/p' | tr '\n' ';')"
}
dvt() { timeout 60 pymobiledevice3 developer dvt "$@" --udid "$udid"; }
session; field; inspect rest
at Dictate; dictate="$X $Y"
ui tap $dictate; sleep 2; inspect listening
at Done; done_at="$X $Y"; ui tap $done_at; wda seen Undo 20; inspect undo; shot undo
wda key 'Mode: Polished'; sleep 1; inspect mode; wda key Close; sleep 3
for n in 1 2 3; do say "quiet $n"; sleep 6; ui tap $dictate; sleep 12; ui tap $done_at; done
sleep 8
say "the app does not answer while it processes"
pid=$(dvt process-id-for-bundle-id "$app"); say "the app's pid is $pid"
address; use_keyboard; sleep 1
at Dictate; ui tap $X $Y; sleep 9; at Done; dvt signal "$pid" --signal-name STOP; ui tap $X $Y
for n in 1 2 3 4 5 6 7 8; do shot late-$n; done
dvt signal "$pid" --signal-name CONT
for n in 1 2 3 4 5 6; do shot on-$n; done
sleep 5; shot on-end; names on-end
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*dots' "$out/syslog.log" | grep -av 'heard ' | cut -d: -f2- >"$out/dots.log" || true
grep recording "$out/dots.log"
wda look "$look"
