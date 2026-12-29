# Pictures in the Simulator:  simulator.sh PHONE OUT LOOK SIZE [PAGES...]: a picture of each settings page, and of its next screens as it scrolls.
# PHONE is a booted x86sim device with the --device build on it
phone=$1 out=$2 look=$3 size=$4; shift 4
export X86SIM_MAX_LOAD=8x
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
mkdir -p "$out"; q ui appearance $look >/dev/null; q ui content_size $size >/dev/null; sleep 2
[ $# -gt 0 ] || set -- settings Keyboard Models Language "Word list" "Cleanup prompt" "Cleanup server" About
for page in "$@"; do
  q launch --terminate-running-process com.ryha.openwhisprlocal -testHome ready >/dev/null; q wait-for "heading:OpenWhispr Local" --timeout 20 >/dev/null; sleep 1
  for t in 1 2 3 4 5 6; do q tap id:openSettings --after none >/dev/null 2>&1 && break; q scroll down 0.6 --after none >/dev/null; sleep 1; done
  q wait-for heading:Settings --timeout 10 >/dev/null; sleep 1
  [ "$page" = settings ] || { for t in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do q tap "button:$page" --after none >/dev/null 2>&1 && break; q scroll down 0.6 --after none >/dev/null; sleep 1; done; sleep 1.5; }
  n=0; name=${page// /-}
  while [ $n -lt ${SCREENS:-4} ]; do
    q screenshot "$out/$name-$n.png" --scale 2 >/dev/null
    [ $n = 0 ] || ! cmp -s <(magick "$out/$name-$n.png" -crop 100%x80%+0+100 rgb:-) <(magick "$out/$name-$((n-1)).png" -crop 100%x80%+0+100 rgb:-) || { rm "$out/$name-$n.png"; break; }
    q scroll down 1 --after none >/dev/null; sleep 1.5; n=$((n+1))
  done
done
