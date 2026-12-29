# A simulated memory warning must leave the app open:  memwarn.sh PHONE IPA OUT
# PHONE is a booted x86sim device, IPA a --device build. Take the Simulator lock first (tools/ui-sim.sh in iFizBox).
set -u
phone=$1 ipa=$2 out=$3 app=com.ryha.openwhisprlocal
export X86SIM_MAX_LOAD=8x
q() { timeout 200 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
mkdir -p "$out"
q install "$ipa" >"$out/install.txt" 2>&1 || { echo "FAILED: install"; exit 2; }
q launch --terminate-running-process $app -testHome ready
q wait-for id:openSettings --timeout 30 >/dev/null || { echo "FAILED: the app did not open"; exit 2; }
folder=$(q get_app_container $app data | tail -1)
before=$(q ps OpenWhisprLocal); echo "before: $before"
q memwarn; sleep 8
after=$(q ps OpenWhisprLocal); echo "after:  $after"
q screenshot "$out/after.png" --scale 1 >/dev/null
q logs $app --lines 60 --translator 5 >"$out/log.txt" 2>&1
grep -rh "memory warning\|Ribbon 1 .*memory" "$folder/Documents" --include='*.txt' | tail -4
pid() { grep -w OpenWhisprLocal <<<"$1" | awk '{print $1}' | head -1; }
if [ -n "$(pid "$before")" ] && [ "$(pid "$before")" = "$(pid "$after")" ]; then echo "PASSED: the app is still open"
else echo "FAILED: the app closed"; exit 1; fi
