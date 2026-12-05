#!/usr/bin/env bash
# Part 4: kind cluster + KEDA (Helm) + RabbitMQ + flask-app + nginx-proxy + KEDA ScaledObjects.
# Usage (from the repo root):  bash k8s/deploy.sh [COMMIT_SHA]
set -euo pipefail
export MSYS_NO_PATHCONV=1                  # Git Bash on Windows: do not rewrite /paths in arguments
cd "$(dirname "$0")"                       # -> k8s/
CLUSTER="${KIND_CLUSTER:-elisra}"
CONTEXT="${KUBE_CONTEXT:-kind-$CLUSTER}"
KEDA_VERSION="${KEDA_VERSION:-2.21.1}"
k() { kubectl --context "$CONTEXT" "$@"; }

tag=${1:-$(git rev-parse HEAD)}
[[ "$tag" =~ ^[0-9a-f]{40}$ ]] || { echo 'Expected a full Git commit SHA' >&2; exit 1; }

if grep -q '<DOCKERHUB_USERNAME>' manifests/*.yaml; then
  echo "ERROR: replace <DOCKERHUB_USERNAME> in k8s/manifests/*.yaml with your Docker Hub user first" >&2
  exit 1
fi

echo ">> 1/4 kind cluster '$CLUSTER'"
if ! kind get clusters 2>/dev/null | tr -d '\r' | grep -qx "$CLUSTER"; then
  kind create cluster --name "$CLUSTER" --config kind-config.yaml --wait 180s
fi
k get nodes

echo ">> 2/4 KEDA $KEDA_VERSION (Helm chart kedacore/keda)"
helm repo add kedacore https://kedacore.github.io/charts >/dev/null 2>&1 || true
helm repo update kedacore
helm upgrade --install keda kedacore/keda --version "$KEDA_VERSION" --kube-context "$CONTEXT" \
  --namespace keda --create-namespace --wait --timeout 10m

echo ">> 3/4 RabbitMQ (queue) + flask-app + nginx-proxy"
for f in 00-namespace 10-rabbitmq 11-rabbitmq-declare-queue; do
  k apply -f "manifests/$f.yaml"
done
sed "s/:RELEASE_TAG/:$tag/g" manifests/20-flask-app.yaml | k apply -f -
sed "s/:RELEASE_TAG/:$tag/g" manifests/30-nginx-proxy.yaml | k apply -f -
k -n elisra rollout status statefulset/rabbitmq --timeout=300s
k -n elisra wait --for=condition=complete job/rabbitmq-declare-queue --timeout=300s
k -n elisra rollout status deployment/flask-app --timeout=300s
k -n elisra rollout status deployment/nginx-proxy --timeout=300s

echo ">> 4/4 KEDA ScaledObjects for both applications (applied after the queue exists)"
k apply -f manifests/40-keda-scaling.yaml
k -n elisra wait --for=condition=Ready scaledobject/flask-app scaledobject/nginx-proxy --timeout=180s
k -n elisra get scaledobject,hpa,pods
echo "DONE - app: http://127.0.0.1:8088/   scaling demo: bash k8s/keda-demo.sh"
