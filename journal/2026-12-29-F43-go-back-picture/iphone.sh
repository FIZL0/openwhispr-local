# The drawn stroke on the go-back screen of our own app, on the Test iPhone: it must go back to Notes.
#   iphone.sh OUT      with a test build in ios/build (ios/build.sh --device). Leaves the app off the iPhone.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
rig=$HOME/repos/iFizBox/tools/ui-15.sh app=com.ryha.openwhisprlocal me=owl-F43-$$ out=$1
mkdir -p "$out"
end=$((SECONDS + 5400))
until env -u AGENT_SLOT sh "$rig" lock "$me" 2>/dev/null; do
  [ $SECONDS -lt $end ] || { echo "the iPhone stayed busy"; exit 75; }
  sleep 15
done
ios15() { (cd "$HOME/.local/share/ifizbox-rig" && ios --udid=00008130-0018450C3661001C "$@"); }
finish() { ios15 uninstall $app >/dev/null 2>&1 || true; ios15 apps --list 2>/dev/null | grep $app || echo "the app is off the iPhone"; sh "$rig" unlock "$me"; }
trap finish EXIT
sh "$rig" "$me" up
sh "$rig" "$me" wake
ios15 apps --list 2>/dev/null | grep $app || echo "the app was not on the iPhone"
sh "$rig" "$me" install "$root/ios/build/OpenWhisprLocal-device.ipa" --as-is
wda() { python3 -I "$root/tools/wda.py" "$@"; }
for trip in swipe-back text-ready; do
  wda launch $app -testHome ready -testTrip $trip
  sleep 3
  ios15 screenshot --output="$out/iphone-$trip.png" >/dev/null 2>&1
  python3 -I "$here/strokes.py" $app drawn drawn-slow
done
