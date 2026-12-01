#!/usr/bin/env bash
# Checks that a website responds and runs the expected build.
#
# Usage: smoke-check.sh <base-url> [expected-build-marker]
#
# Passes when <base-url>/ returns 200 and, if a marker is given, <base-url>/build-info.txt
# contains it. Retries until SMOKE_TIMEOUT runs out, because a slot or a freshly swapped
# environment can need a moment before it serves the new build.
#
# Environment:
#   SMOKE_TIMEOUT      Seconds to keep retrying (default 300).
#   SMOKE_INTERVAL     Seconds between attempts (default 10).
#   SMOKE_MARKER_PATH  Path of the build marker (default /build-info.txt).
#   SMOKE_BASIC_AUTH   user:password, when the site uses basic authentication.
#                      The deployment slot uses the same basic authentication as Live.

set -euo pipefail

base_url="${1:?Usage: smoke-check.sh <base-url> [expected-build-marker]}"
base_url="${base_url%/}"
expected_marker="${2:-}"
timeout="${SMOKE_TIMEOUT:-300}"
interval="${SMOKE_INTERVAL:-10}"
marker_path="${SMOKE_MARKER_PATH:-/build-info.txt}"

curl_args=(--silent --show-error --location --max-time 30)
if [[ -n "${SMOKE_BASIC_AUTH:-}" ]]; then
  curl_args+=(--user "$SMOKE_BASIC_AUTH")
fi

check() {
  local status marker
  status="$(curl "${curl_args[@]}" --output /dev/null --write-out '%{http_code}' "$base_url/" || echo 000)"
  if [[ "$status" != "200" ]]; then
    echo "  $base_url/ returned $status"
    return 1
  fi

  if [[ -n "$expected_marker" ]]; then
    marker="$(curl "${curl_args[@]}" --fail "$base_url$marker_path" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ "$marker" != "$expected_marker" ]]; then
      echo "  $base_url$marker_path is '${marker:-<missing>}', expected '$expected_marker'"
      return 1
    fi
  fi
}

deadline=$((SECONDS + timeout))
attempt=1
while true; do
  echo "Smoke check $base_url (attempt $attempt)"
  if check; then
    echo "Smoke check passed: $base_url"
    exit 0
  fi
  if (( SECONDS + interval > deadline )); then
    echo "Smoke check failed: $base_url did not pass within ${timeout}s" >&2
    exit 1
  fi
  sleep "$interval"
  attempt=$((attempt + 1))
done
