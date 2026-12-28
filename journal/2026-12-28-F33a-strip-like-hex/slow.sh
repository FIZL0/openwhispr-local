# A --then file for tools/device-test.sh: "Taking longer than usual…" under the dots, dark and light. For a throwaway
# build only, with DictationStateMachine.slowAfter at 0.3 instead of 3. Same --wav as states.sh.
sed '/^press() {/,$d' "$root/journal/2026-12-28-F33a-strip-like-hex/states.sh" >"$out/parts.sh"; . "$out/parts.sh"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
for look in light dark; do
  wda look $look; sleep 1
  session; field; wda key Polished; sleep 1
  wda key Dictate; sleep 30; at Done; ui tap $X $Y
  for n in 1 2 3 4; do shot slow-$look-$n; done
  sleep 6
done
