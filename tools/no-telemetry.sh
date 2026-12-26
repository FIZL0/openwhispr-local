#!/usr/bin/env bash
# Fails when the app's source names an analytics, telemetry or crash-reporting SDK or host, or OpenWhispr's own servers:
# the app makes no network call the user did not set up (AGENTS.md, "Hard rules").
#
#   tools/no-telemetry.sh [DIR]   look through DIR (default: ios/), leaving out build/, where the dependencies are unpacked
set -euo pipefail
cd "$(dirname "$0")/.."

# "segment" and "amplitude" are everyday words in audio code, so those two match only as the SDK or its host.
bad='sentry|firebase|crashlytics|posthog|mixpanel|google-?analytics|googletagmanager|app-measurement|bugsnag|datadog'
bad+='|appsflyer|telemetrydeck|newrelic|appcenter\.ms|statsig|launchdarkly'
bad+='|segment\.(io|com)|analytics-(swift|ios)|import +segment\b|segment(analytics|config|io)\b'
bad+='|amplitude\.com|amplitude-(swift|ios)|import +amplitude|\bamplitude(swift|\(apikey)'
bad+='|openwhispr\.com|openwhispr-api'
scan() { grep -rnIiE --exclude-dir=build -- "$bad" "$@"; }

# The pattern first has to catch what it is for, and leave the everyday words alone.
while IFS= read -r line; do
  grep -qiE -- "$bad" <<< "$line" || { echo "no-telemetry: the pattern misses: $line" >&2; exit 1; }
done <<'BAD'
import Sentry
import FirebaseAnalytics
PostHogSDK.shared.capture("x")
Mixpanel.initialize(token: "x")
import Segment
let u = "https://api.segment.io/v1/track"
import AmplitudeSwift
Amplitude(apiKey: "x")
https://api2.amplitude.com/2/httpapi
https://api.openwhispr.com/api/transcribe
BAD
while IFS= read -r line; do
  if grep -qiE -- "$bad" <<< "$line"; then echo "no-telemetry: the pattern wrongly catches: $line" >&2; exit 1; fi
done <<'GOOD'
let segments = joinTextSegments(parts)
let amplitude = samples.max()
https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF
https://github.com/OpenWhispr/openwhispr
GOOD

dir=${1:-ios}
[ -d "$dir" ] || { echo "no-telemetry: no directory $dir" >&2; exit 1; }
status=0
hits=$(scan "$dir") || status=$?
if [ "$status" -gt 1 ]; then echo "no-telemetry: the search failed" >&2; exit 1; fi
if [ -n "$hits" ]; then
  printf 'no-telemetry: FAILED, telemetry or OpenWhispr servers named in %s:\n%s\n' "$dir" "$hits" >&2
  exit 1
fi
echo "no-telemetry ok"
