#!/usr/bin/env bash
set -euo pipefail

# HTTP checks against a running hello-distr stack, shared by the smoke tests.
#
# Usage:
#   ./deploy/scripts/distr-smoke-checks.sh <BASE_URL> <HOST>
#
# BASE_URL is where the proxy is reachable (e.g. http://127.0.0.1:8080),
# HOST is the hostname the proxy is configured for (sent as Host header).
#
# Environment:
#   SMOKE_MESSAGE_FILE  if set, the message created by a previous run is read from this
#                       file and must still be the latest message (persistence check),
#                       and the message created by this run is written to it.

BASE_URL="$1"
HOST="$2"

CURL=(curl --silent --show-error --fail --max-time 10
  --retry 10 --retry-delay 2 --retry-all-errors
  -H "Host: ${HOST}")

echo "Checking backend health through the proxy..."
"${CURL[@]}" "${BASE_URL}/api/health"
echo

if [ -n "${SMOKE_MESSAGE_FILE:-}" ] && [ -s "$SMOKE_MESSAGE_FILE" ]; then
  echo "Checking that the previously created message was persisted..."
  expected="$(cat "$SMOKE_MESSAGE_FILE")"
  latest="$("${CURL[@]}" "${BASE_URL}/api/latest-message")"
  if [ "$latest" != "$expected" ]; then
    echo "Expected persisted message '${expected}', got '${latest}'" >&2
    exit 1
  fi
fi

echo "Checking message round trip through the proxy..."
message="smoke test $(date +%s%N)"
"${CURL[@]}" -X POST -H "Content-Type: application/json" \
  -d "{\"text\": \"${message}\"}" "${BASE_URL}/api/messages" >/dev/null
latest="$("${CURL[@]}" "${BASE_URL}/api/latest-message")"
if [ "$latest" != "$message" ]; then
  echo "Expected latest message '${message}', got '${latest}'" >&2
  exit 1
fi
if [ -n "${SMOKE_MESSAGE_FILE:-}" ]; then
  echo "$message" >"$SMOKE_MESSAGE_FILE"
fi

echo "Checking frontend through the proxy..."
page="$("${CURL[@]}" "${BASE_URL}/")"
if ! grep -qF "$message" <<<"$page"; then
  echo "Expected frontend to render the latest message '${message}'" >&2
  exit 1
fi

echo "All checks passed."
