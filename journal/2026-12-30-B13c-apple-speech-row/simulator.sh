# The Models page with the row for Apple's speech files in each state:  simulator.sh PHONE OUT
# PHONE is a booted x86sim device with the test build on it.
phone=$1 out=$2 app=com.ryha.openwhisprlocal
export X86SIM_MAX_LOAD=8x
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
page() {  # page NAME [ARGS]: open Models, take a picture
  local name=$1; shift
  q launch --terminate-running-process $app -testHome ready "$@" >/dev/null; q wait-for "heading:OpenWhispr Local" --timeout 20 >/dev/null; sleep 1
  for _ in 1 2 3 4 5 6 7 8 9; do q tap id:openSettings --after none >/dev/null 2>&1 && break; q scroll down 0.35 --after none >/dev/null; sleep 1; done
  sleep 2
  for _ in 1 2 3 4 5 6 7 8 9; do q tap "button:Models" --after none >/dev/null 2>&1 && break; q scroll down 0.35 --after none >/dev/null; sleep 1; done
  sleep 2; q screenshot "$out/$name.png" --scale 2 >/dev/null; echo "shot $name"
}
mkdir -p "$out"
q ui appearance light >/dev/null; q ui content_size large >/dev/null; sleep 2
page real; q snapshot | grep -i apple || echo "real: no row"
for s in absent downloading installed failed; do page light-$s -testAppleSpeech $s; done
q ui appearance dark >/dev/null; sleep 2
for s in absent downloading installed failed; do page dark-$s -testAppleSpeech $s; done
q ui content_size accessibility-extra-extra-extra-large >/dev/null; sleep 2
for s in absent downloading failed; do
  page largest-$s -testAppleSpeech $s
  q scroll down 0.6 --after none >/dev/null; sleep 1.5; q screenshot "$out/largest-$s-2.png" --scale 2 >/dev/null
done
