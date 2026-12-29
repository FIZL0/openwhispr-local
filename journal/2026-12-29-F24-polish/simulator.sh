#!/usr/bin/env bash
# Pictures (and, with AUDIT=1, the accessibility audit) of every screen of the app in the Simulator:
#   shots.sh PHONE OUT LOOK SIZE [SCREEN...]
# PHONE is a booted device of x86sim with the test build on it. LOOK: light | dark. SIZE: large | accessibility-extra-extra-extra-large …
# SCREENS=3 also takes what comes further down.
set -u
export X86SIM_MAX_LOAD=8x
phone=$1 out=$2 look=$3 size=$4; shift 4
app=com.ryha.openwhisprlocal
q() { timeout 100 "$HOME/.local/share/simbox/home/engine/x86sim/current/x86sim.AppImage" --phone "$phone" "$@"; }
tap() { for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18; do q tap "$1" --after none >/dev/null 2>&1 && return; q scroll down 0.6 --after none >/dev/null 2>&1; sleep 0.7; done; echo "no $1"; }
start() { q launch --terminate-running-process $app "$@" >/dev/null 2>&1; q wait still 8 >/dev/null 2>&1; }
home() { start -testHome ready "$@"; q wait-for "heading:OpenWhispr Local" --timeout 20 >/dev/null 2>&1; }
mkdir -p "$out"; q ui appearance "$look" >/dev/null; q ui content_size "$size" >/dev/null; sleep 2
[ $# -gt 0 ] || set -- \
  setup-{welcome,microphone,microphone-off,keyboard,keyboard-on,waiting,stopped,try-it,unpolished,landed} \
  home-{nothing,downloading,ready,failed,microphone-on,recording,writing,meeting,meeting-paused} \
  trip-{starting,returning,swipe-back,swipe-back-host,failed} \
  meetings-{empty,problem,recording,paused,list} meeting-{1,2,3,4,5,6,7,8} \
  recent-{empty,dictations,recordings,working} \
  settings keyboard models language word-list cleanup-prompt cleanup-server transcription-server about notices debug
for screen in "$@"; do
  case $screen in
    setup-*) start -testSetup "${screen#setup-}"; sleep 1 ;;
    home-*) start -testHome "${screen#home-}" ;;
    trip-*) start -testHome ready -testTrip "${screen#trip-}" ;;
    meetings-*) home -testMeetings "${screen#meetings-}"; tap id:openMeetings ;;
    meeting-*) home -testMeetings list; tap id:openMeetings; q wait still 5 >/dev/null; tap "id:meeting ${screen#meeting-}" ;;
    recent-*) home -testRecent "${screen#recent-}"; tap id:openRecent ;;
    debug) home; tap id:openDebug ;;
    *) home; tap id:openSettings; q wait still 5 >/dev/null
      case $screen in
        settings) ;;
        keyboard) tap "button:Keyboard" ;; models) tap button:Models ;; language) tap button:Language ;; word-list) tap "button:Word list" ;;
        cleanup-prompt) tap "button:Cleanup prompt" ;; cleanup-server) tap "button:Cleanup server" ;;
        transcription-server) tap "button:Transcription server" ;; about) tap button:About ;;
        notices) tap button:About; q wait still 5 >/dev/null; tap button:Notices ;;
      esac ;;
  esac
  q wait still 6 >/dev/null 2>&1; sleep 0.5
  name=$look-$size-$screen
  for ((n = 0; n < ${SCREENS:-1}; n++)); do
    [ $n = 0 ] || { q scroll down 0.8 --after none >/dev/null; q wait still 4 >/dev/null; }
    q screenshot "$out/$name-$n.png" >/dev/null 2>&1 || echo "no $name-$n"
    if [ -n "${AUDIT:-}" ]; then { echo "== $name-$n"; q ax-audit 2>&1; } >>"$out/audit.txt"; q snapshot >"$out/$name-$n.txt" 2>&1; fi
  done
done
