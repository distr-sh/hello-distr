#!/usr/bin/env bash
set -euo pipefail

# Build all hello-distr images from source, start them with the production
# deploy/docker-compose.yaml and check that the whole stack actually works.
#
# Usage:
#   ./deploy/scripts/distr-smoke-test.sh
#
# Environment:
#   HELLO_DISTR_SMOKE_TEST_PORT  host port the proxy is published on (default: 8080)
#   KEEP_RUNNING=1               do not tear the stack down after the test
#
# Exit code: 0 if all checks pass, 1 otherwise. Container logs are printed on failure.

cd "$(dirname "$0")/../.."

export HELLO_DISTR_HOST="hello-distr.test"
export HELLO_DISTR_PROTOCOL="http"
export HELLO_DISTR_DB_NAME="hello-distr"
export HELLO_DISTR_DB_USER="hello-distr"
export HELLO_DISTR_DB_PASSWORD="smoke-test"
export HELLO_DISTR_SMOKE_TEST_PORT="${HELLO_DISTR_SMOKE_TEST_PORT:-8080}"

COMPOSE=(docker compose
  --project-name hello-distr-smoke-test
  -f deploy/docker-compose.yaml
  -f deploy/docker-compose.smoke-test.yaml)

BASE_URL="http://${HELLO_DISTR_HOST}:${HELLO_DISTR_SMOKE_TEST_PORT}"
CURL=(curl --silent --show-error --fail --max-time 10
  --resolve "${HELLO_DISTR_HOST}:${HELLO_DISTR_SMOKE_TEST_PORT}:127.0.0.1")

cleanup() {
  local exit_code=$?
  if [ "$exit_code" -ne 0 ]; then
    echo "Smoke test FAILED, container status and logs:" >&2
    "${COMPOSE[@]}" ps --all >&2 || true
    "${COMPOSE[@]}" logs --no-color >&2 || true
  fi
  if [ "${KEEP_RUNNING:-0}" != "1" ]; then
    "${COMPOSE[@]}" down --volumes --remove-orphans || true
  fi
  exit "$exit_code"
}
trap cleanup EXIT

echo "Building images and starting the stack..."
"${COMPOSE[@]}" up --build --detach --wait --wait-timeout 300

echo "Checking backend health through the proxy..."
"${CURL[@]}" "${BASE_URL}/api/health"
echo

echo "Checking message round trip through the proxy..."
message="smoke test $(date +%s)"
"${CURL[@]}" -X POST -H "Content-Type: application/json" \
  -d "{\"text\": \"${message}\"}" "${BASE_URL}/api/messages" >/dev/null
latest="$("${CURL[@]}" "${BASE_URL}/api/latest-message")"
if [ "$latest" != "$message" ]; then
  echo "Expected latest message '${message}', got '${latest}'" >&2
  exit 1
fi

echo "Checking frontend through the proxy..."
"${CURL[@]}" -o /dev/null "${BASE_URL}/"

echo "Smoke test passed."
