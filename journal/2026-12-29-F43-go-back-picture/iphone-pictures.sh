# The same pictures as simulator.sh, and Reduce Motion and the largest text, on the Test iPhone:
#   iphone-pictures.sh OUT     with a test build in ios/build. Puts light/dark and Reduce Motion back, and leaves no app.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
rig=$HOME/repos/iFizBox/tools/ui-15.sh app=com.ryha.openwhisprlocal me=owl-F43-$$ out=$1 udid=00008130-0018450C3661001C
mkdir -p "$out"
end=$((SECONDS + 5400)) motion='' look=''
until env -u AGENT_SLOT sh "$rig" lock "$me" 2>/dev/null; do
  [ $SECONDS -lt $end ] || { echo "the iPhone stayed busy"; exit 75; }
  sleep 10
done
ios15() { (cd "$HOME/.local/share/ifizbox-rig" && ios --udid=$udid "$@"); }
wda() { python3 -I "$root/tools/wda.py" "$@"; }
access() { timeout "$1" pymobiledevice3 developer accessibility settings "${@:2}" --udid $udid; }
finish() {
  [ -z "$motion" ] || { kill -INT "$motion" 2>/dev/null || true; wait "$motion" || true; }
  access 60 show 2>&1 | grep -i motion || true
  [ -z "$look" ] || wda look "$look" || true
  ios15 uninstall $app >/dev/null 2>&1 || true
  sh "$rig" unlock "$me"
}
trap finish EXIT
sh "$rig" "$me" up
sh "$rig" "$me" wake
look=$(wda look '?')
echo "the iPhone was $look"
access 60 show 2>&1 | tail -12 || true
sh "$rig" "$me" install "$root/ios/build/OpenWhisprLocal-device.ipa" --as-is
picture() {  # picture NAME TRIP ARG...
  local name=$1 trip=$2; shift 2
  wda launch $app -testHome ready -testTrip "$trip" "$@"
  sleep 2.5
  ios15 screenshot --output="$out/$name.png" >/dev/null 2>&1 || echo "no picture: $name"
}
largest=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL)
for now in light dark; do
  wda look $now
  sleep 2
  for moment in 0.6 1.3 1.9 3; do picture "$now-$moment" swipe-back -testTripMoment $moment; done
  picture "$now-text-ready" text-ready -testTripMoment 1.3
  picture "$now-host" swipe-back-host -testTripMoment 1.3
  picture "$now-largest" swipe-back-host -testTripMoment 1.3 "${largest[@]}"
done
pymobiledevice3 developer accessibility settings set REDUCE_MOTION True --udid $udid > "$out/motion.txt" 2>&1 &
motion=$!
sleep 12
picture reduce-motion-a swipe-back
sleep 0.7
ios15 screenshot --output="$out/reduce-motion-b.png" >/dev/null 2>&1
cat "$out/motion.txt"
echo done
