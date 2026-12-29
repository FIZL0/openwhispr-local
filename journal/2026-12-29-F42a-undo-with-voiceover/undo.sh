# A --then file for tools/device-test.sh: Undo with VoiceOver really on, on the test iPhone. T23's voiceover.sh has the
# functions and the undo part, which runs last here. Before it: what is said after the text, and where VoiceOver's
# cursor goes when Undo's time is over under it, on the dictation keyboard and on the full keyboard.
#   tools/device-test.sh --keep --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
# WAYS="expire full t23" picks parts. It downloads Ribbon 1 and Text Edit 0.8B when they are not on the iPhone.
t23=$root/journal/2026-12-29-T23-voiceover-on-iphone/voiceover.sh
eval "$(sed -n '/^eval /,/^listen()/p' "$t23")"
trap 'code=$?; set +e; quiet; captions off; (exit $code); finish' EXIT
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
expire() {  # expire NAME: dictate, wait for the text, put the cursor on Undo and leave it there until Undo is gone
  during "$1-text" 16 twice
  shot "$1-undo"
  ui tap "$2" "$3"; heard "$1-on-undo" 4
  heard "$1-goes" 45
  shot "$1-gone"
  during "$1-double-tap" 6 twice  # on Dictate it starts a dictation
  shot "$1-after"
  # While it listens: its own Undo, by a double tap, and where the cursor is then.
  sleep 4; twice; sleep 12; ui tap "$2" "$3"; sleep 1.5; during "$1-undone" 6 twice; shot "$1-undone"
}
ways=${WAYS:-expire full t23}
captions on
case $ways in *expire*)
  session; field; speak; listen; expire bar 385 1968
  quiet ;;
esac
case $ways in *full*)
  full on; session; wda tap "name == 'tryField'"; sleep 2; shot full-ready
  at Dictate; say "Dictate at $X $Y"; speak
  ui tap "$X" "$Y"; sleep 2; twice; sleep 8; shot full-listening
  # The cursor is on Done or elsewhere: put it on Done, at the strip's right end.
  ui tap 1080 "$Y"; sleep 1.5
  expire full 300 "$Y"
  quiet; full off ;;
esac
case $ways in *t23*) PARTS=undo; . "$t23" ;; esac
