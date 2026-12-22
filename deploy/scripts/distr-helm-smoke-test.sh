#!/usr/bin/env bash
set -euo pipefail

# Build all hello-distr images from source, install the Helm chart into a
# local kind cluster and check that the whole stack actually works.
#
# Usage:
#   ./deploy/scripts/distr-helm-smoke-test.sh
#
# Requires: docker, kind, helm, kubectl (all pinned in mise.toml)
#
# Environment:
#   KIND_CLUSTER_NAME  name of the kind cluster (default: hello-distr-smoke-test)
#   KEEP_RUNNING=1     do not delete the kind cluster after the test
#
# Exit code: 0 if all checks pass, 1 otherwise. Cluster state and logs are printed on failure.

cd "$(dirname "$0")/../.."

CLUSTER="${KIND_CLUSTER_NAME:-hello-distr-smoke-test}"
RELEASE="hello-distr"
NAMESPACE="hello-distr"
HOST="hello-distr.local"
LOCAL_PORT=18080
SERVICES=(backend frontend proxy jobs)
KUBECONFIG_FILE="$(mktemp)"
export KUBECONFIG="$KUBECONFIG_FILE"
SMOKE_MESSAGE_FILE="$(mktemp)"
export SMOKE_MESSAGE_FILE
PORT_FORWARD_PID=""

HELM_ARGS=(upgrade --install "$RELEASE" deploy/charts/hello-distr
  --namespace "$NAMESPACE" --create-namespace
  --set "config.host=${HOST}"
  --wait --timeout 5m)
for service in "${SERVICES[@]}"; do
  HELM_ARGS+=(
    --set "${service}.image.repository=hello-distr/${service}"
    --set "${service}.image.tag=smoke-test"
    --set "${service}.image.pullPolicy=Never")
done

cleanup() {
  local exit_code=$?
  [ -n "$PORT_FORWARD_PID" ] && kill "$PORT_FORWARD_PID" 2>/dev/null || true
  if [ "$exit_code" -ne 0 ]; then
    echo "Helm smoke test FAILED, cluster state and logs:" >&2
    kubectl --namespace "$NAMESPACE" get all,pvc,secrets >&2 || true
    kubectl --namespace "$NAMESPACE" get events --sort-by=.lastTimestamp >&2 || true
    kubectl --namespace "$NAMESPACE" logs --all-containers --prefix --tail=200 \
      --selector "app.kubernetes.io/instance=${RELEASE}" >&2 || true
  fi
  if [ "${KEEP_RUNNING:-0}" != "1" ]; then
    kind delete cluster --name "$CLUSTER" || true
  fi
  rm -f "$KUBECONFIG_FILE" "$SMOKE_MESSAGE_FILE"
  exit "$exit_code"
}
trap cleanup EXIT

echo "Building images..."
for service in "${SERVICES[@]}"; do
  docker build --quiet --tag "hello-distr/${service}:smoke-test" "$service"
done

clusters="$(kind get clusters)"
if ! grep -qx "$CLUSTER" <<<"$clusters"; then
  kind create cluster --name "$CLUSTER" --wait 2m
else
  kind export kubeconfig --name "$CLUSTER"
fi

echo "Loading images into kind..."
for service in "${SERVICES[@]}"; do
  kind load docker-image --name "$CLUSTER" "hello-distr/${service}:smoke-test"
done

echo "Installing the Helm chart..."
helm "${HELM_ARGS[@]}"
helm test "$RELEASE" --namespace "$NAMESPACE" --logs

start_port_forward() {
  [ -n "$PORT_FORWARD_PID" ] && kill "$PORT_FORWARD_PID" 2>/dev/null || true
  kubectl --namespace "$NAMESPACE" port-forward "svc/${RELEASE}-proxy" "${LOCAL_PORT}:80" >/dev/null &
  PORT_FORWARD_PID=$!
  for _ in $(seq 50); do
    (exec 3<>"/dev/tcp/127.0.0.1/${LOCAL_PORT}") 2>/dev/null && return 0
    sleep 0.2
  done
  echo "port-forward to ${RELEASE}-proxy did not become ready" >&2
  return 1
}

start_port_forward
./deploy/scripts/distr-smoke-checks.sh "http://127.0.0.1:${LOCAL_PORT}" "$HOST"

echo "Upgrading the release and restarting PostgreSQL to check that credentials and data persist..."
password_before="$(kubectl --namespace "$NAMESPACE" get secret "${RELEASE}-postgresql" -o jsonpath='{.data.password}')"
helm "${HELM_ARGS[@]}"
password_after="$(kubectl --namespace "$NAMESPACE" get secret "${RELEASE}-postgresql" -o jsonpath='{.data.password}')"
if [ "$password_before" != "$password_after" ]; then
  echo "PostgreSQL password changed during helm upgrade" >&2
  exit 1
fi
kubectl --namespace "$NAMESPACE" rollout restart "statefulset/${RELEASE}-postgresql"
kubectl --namespace "$NAMESPACE" rollout status "statefulset/${RELEASE}-postgresql" --timeout 3m

start_port_forward
./deploy/scripts/distr-smoke-checks.sh "http://127.0.0.1:${LOCAL_PORT}" "$HOST"

echo "Helm smoke test passed."
