# A --then file for tools/device-test.sh: Apple's keyboard in the test app's field, light and dark, letters and numbers,
# at rest and with a key held.
here=$root/journal/2026-12-28-F26c-system-look
was=$(wda look '?'); say "the iPhone is $was"
ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
hold() {  # NAME OUT: Apple's key, by name
  python3 -I "$root/tools/wda.py" where "name == '$1'" >"$out/at.txt"
  read -r x y <"$out/at.txt"
  python3 -I "$here/press.py" "$x" "$y" "$out/$2.png"
}
for look in light dark; do
  wda look $look
  open_app; wda tap "name == 'tryField'"
  use_keyboard
  pick_keyboard English; sleep 2
  shot apple-$look
  ui source >"$out/apple-$look.xml"
  hold Q apple-$look-q; hold space apple-$look-space; hold delete apple-$look-delete
  wda tap "name == 'more'"; sleep 1
  shot apple-$look-numbers
  ui source >"$out/apple-$look-numbers.xml"
  hold '?' apple-$look-question
done
kill $forward 2>/dev/null || true
wda look dark
