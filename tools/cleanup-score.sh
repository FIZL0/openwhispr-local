#!/usr/bin/env bash
# Runs the self-correction set (docs/research/self-corrections.tsv) on the test iPhone, through the dictation keyboard's
# cleanup (Apple's model) and through the app's (Text Edit), and prints both scores and every output:
#   tools/cleanup-score.sh [--runs N] [--small] [options of tools/device-test.sh]
#     --runs N   clean each transcript up N times (default 1)
#     --small    with Text Edit 0.8B in place of 2B: the keyboard then cleans up with it too
#     --keep     leave the app and Text Edit (1.3 GB, else downloaded each time) on the iPhone for the next run
# The table is also in scores.md in the output folder. Exit 1: a transcript gave no output. A low score is no failure.
# docs/device-testing.md has the rest.
if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  # Sourced by device-test.sh, with the app installed and the keyboard on.
  wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
  open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
  size=2B status=openwhispr-text-edit-2b-v1-q4_k_m in_keyboard="Apple's model"
  if [ -n "${CLEANUP_SMALL:-}" ]; then size=0.8B status=openwhispr-text-edit-0.8b-v1-q8_0 in_keyboard="Text Edit 0.8B"; fi
  has_text_edit="name == 'status $status' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')"
  if ! wda wait "$has_text_edit" 3 2>/dev/null; then
    say "downloading Text Edit $size"
    wda tap "label == 'Download Text Edit $size'"
    wda wait "$has_text_edit" 1800
  fi
  wda stop "$app"
  python3 -I "$root/tools/cleanup_score.py" set "$root/docs/research/self-corrections.tsv" "${CLEANUP_RUNS:-1}" > "$out/cleanup-set.tsv"
  ios15 fsync --app="$app" push --srcPath="$out/cleanup-set.tsv" --dstPath=/Documents >/dev/null 2>&1
  lines=$(wc -l < "$out/cleanup-set.tsv")
  wait_scores() {  # wait_scores NAME: until the results are all there
    local end=$((SECONDS + 60 + lines * 11))
    until app_log; grep -qsx '# done' "$out/cleanup-$1.txt"; do
      [ $SECONDS -lt $end ] || fail "$1: no end after $(grep -c . "$out/cleanup-$1.txt" || true) of $lines transcripts"
      sleep 3
    done
  }
  say "Text Edit in the app: $lines transcripts"
  open_app -testCleanupSet
  wait_scores app
  say "$in_keyboard in the keyboard: $lines transcripts"
  wda tap "name == 'tryField'"; use_keyboard
  wait_scores keyboard
  shot cleanup-scored
  return 0
fi
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
runs=1 small='' in_keyboard="Apple's model" out='' rest=()
while [ $# -gt 0 ]; do
  case $1 in
    --runs) runs=$2; shift ;;
    --small) small=1 in_keyboard="Text Edit 0.8B" ;;
    --out) out=$(realpath -m "$2"); shift ;;
    --wav) rest+=("$1" "$2"); shift ;;
    --keep|--no-build) rest+=("$1") ;;
    *) sed -n '2,10p' "$0"; exit 2 ;;
  esac
  shift
done
[ -n "$out" ] || out=$root/ios/build/device-test/cleanup-$(date +%Y%m%d-%H%M%S)
set=$root/docs/research/self-corrections.tsv
python3 -I "$root/tools/cleanup_score.py" check "$set"
CLEANUP_RUNS=$runs CLEANUP_SMALL=$small "$root/tools/device-test.sh" --out "$out" --then "$root/tools/cleanup-score.sh" ${rest[@]+"${rest[@]}"}
code=0
python3 -I "$root/tools/cleanup_score.py" score "$set" "$in_keyboard in the keyboard=$out/cleanup-keyboard.txt" \
  "Text Edit in the app=$out/cleanup-app.txt" > "$out/scores.md" || code=$?
cat "$out/scores.md"
echo "cleanup-score: $out/scores.md"
exit $code
