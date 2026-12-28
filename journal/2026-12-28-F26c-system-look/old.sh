# A --then file for tools/device-test.sh: the look for before iOS 26, on the test iPhone's iOS 27. It needs a throwaway
# build in which KeyboardShape.isGlass is false.
here=$root/journal/2026-12-28-F26c-system-look
ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
for look in light dark; do
  wda look $look
  open_app; wda tap "name == 'tryField'"; use_keyboard; sleep 1
  shot old-$look
  for key in Comma 'Question mark' Space Delete; do
    wda keyat "$key" >"$out/at.txt"; read -r x y <"$out/at.txt"
    python3 -I "$here/press.py" "$x" "$y" "$out/old-$look-${key%% *}.png" 250 >/dev/null
  done
done
kill $forward 2>/dev/null || true
wda look dark
