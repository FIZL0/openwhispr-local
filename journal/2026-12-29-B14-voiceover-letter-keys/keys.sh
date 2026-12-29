# A --then file for tools/device-test.sh: the full keyboard with VoiceOver really on. First T23's own full part (a walk
# through the suggestions, a touch on A, B and L), then keys by touch with a double tap that types, shift,
# 123 and back; then the end of the walk, the marks on 123 and #+=, Emoji, the keys in German, and the
# emoji panel and its search.
#   tools/device-test.sh --then journal/2026-12-29-B14-voiceover-letter-keys/keys.sh
# PARTS_B14="t23 keys more panel" picks parts. "say" lines in the output are what VoiceOver's Caption Panel showed.
PARTS=none
. "$root/journal/2026-12-29-T23-voiceover-on-iphone/voiceover.sh"   # its functions, captions on, and its clean-up
parts=${PARTS_B14:-t23 keys more panel}
touch_key() { ui tap $2; heard "$1" 2; }
# The switch does not always take the first tap, and without the panel there is nothing to read.
for try in 1 2 3; do
  speak; heard caption-check 2 | tee "$out/captions.txt"; quiet
  if grep -qE 'ms: .*[A-Za-z]{4}' "$out/captions.txt"; then break; fi
  [ "$try" != 3 ] || fail "the Caption Panel is not there"
  captions on
done
typed() { say "$1: the field has '$(wda text "name == 'tryField'" 3 || true)'"; }
case $parts in *t23*)
  quiet; full on; open_app; wda tap "name == 'tryField'"; sleep 2; names full-keyboard; shot full-keyboard
  speak; touch_key 'the first suggestion' '168 1647'; walk full 46
  for p in '126 1950' '560 2109' '1090 1950'; do ui tap $p; heard "letter at $p" 2; done ;;
esac
case $parts in *keys*)
  quiet; full on; open_app; wda tap "name == 'tryField'"; sleep 2; speak
  touch_key a '126 1950'; twice; sleep 1; typed 'after a double tap on A'
  touch_key b '680 2109'; twice; sleep 1; typed 'after a double tap on B'
  touch_key shift '75 2109'; twice; sleep 1; touch_key 'L with shift' '1090 1950'; twice; sleep 1; typed 'after shift and L'
  touch_key space '600 2270'; twice; sleep 1; typed 'after space'
  touch_key 123 '75 2270'; twice; heard 'after 123' 2; touch_key 'where Q was' '75 1790'; twice; sleep 1; typed 'after the 1 key'
  shot numbers; names numbers
  touch_key ABC '75 2270'; twice; heard 'after ABC' 2; touch_key delete '1105 2109'; twice; sleep 1; typed 'after delete'
  touch_key return '1050 2270'; twice; sleep 1; typed 'after return' ;;
esac
case $parts in *more*)
  quiet; full on; open_app; wda tap "name == 'tryField'"; sleep 2; speak
  touch_key N '795 2109'; walk end 12
  touch_key 123 '75 2270'; twice; sleep 1; touch_key hyphen '68 1950'; walk marks 18
  touch_key comma '426 2109'; twice; sleep 1; typed 'after the comma key'
  touch_key '#+=' '86 2109'; twice; heard 'after #+=' 2; touch_key 'left bracket' '68 1790'; walk symbols 20
  touch_key ABC '75 2270'; twice; sleep 1; touch_key emoji '227 2270'; twice; heard 'after emoji' 2; shot emoji
  quiet; open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Language'"; sleep 1
  wda set "type == 'XCUIElementTypeSearchField'" German; sleep 1
  wda tap "type == 'XCUIElementTypeButton' AND label BEGINSWITH 'German'" 8; sleep 1
  wda stop "$app"; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
  open_app; wda tap "name == 'tryField'"; sleep 2; speak; shot german
  touch_key 'German Z' '595 1790'; twice; sleep 1; touch_key 'German Ü' '1117 1790'; twice; sleep 1; typed 'after Z and Ü' ;;
esac
case $parts in *panel*)
  quiet; full on; open_app; wda tap "name == 'tryField'"; sleep 2; speak
  touch_key emoji '227 2270'; twice; heard 'after emoji' 2; walk panel 6
  quiet; wda key 'Search emoji'; sleep 1; speak; shot search
  touch_key 'C in the search' '475 2109'; twice; sleep 1; touch_key 'A in the search' '126 1950'; twice; sleep 1; shot search-ca; walk search 4 ;;
esac
quiet; full off
