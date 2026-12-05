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

echo ">> 1/4 kind cluster '$CLUSTER'"
if ! kind get clusters 2>/dev/null | tr -d '\r' | grep -qx "$CLUSTER"; then
  kind create cluster --name "$CLUSTER" --config kind-config.yaml --wait 180s
fi
k get nodes

echo ">> 2/4 KEDA $KEDA_VERSION (Helm chart kedacore/keda)"
helm repo add kedacore https://kedacore.github.io/charts --force-update
helm repo update kedacore
helm upgrade --install keda kedacore/keda --version "$KEDA_VERSION" --kube-context "$CONTEXT" \
  --namespace keda --create-namespace --wait --timeout 10m

echo ">> 3/4 RabbitMQ (queue) + flask-app + nginx-proxy"
k apply -f manifests/00-namespace.yaml
n() { k -n elisra "$@"; }

# Clusters created before the RabbitMQ 4 upgrade still run the 3.13 broker "rabbitmq".
# Cut over only when its queue is idle; the old objects are removed once rabbitmq-v4 is up.
legacy=$(n get pod rabbitmq-0 --ignore-not-found -o name)
if [ -n "$legacy" ]; then
  queues=$(n exec rabbitmq-0 -- rabbitmqctl -q list_queues --no-table-headers name messages consumers | tr -d '\r')
  [[ "$queues" =~ ^tasks[[:space:]]+0[[:space:]]+0$ ]] || { echo 'Migrate active legacy queues before cutover' >&2; exit 1; }
fi
if [ -z "$(n get secret rabbitmq-v4-auth --ignore-not-found -o name)" ]; then
  openssl rand -hex 32 | jq -Rs '{
    apiVersion:"v1",kind:"Secret",metadata:{name:"rabbitmq-v4-auth"},
    stringData:{username:"elisra",password:rtrimstr("\n"),host:"amqp://rabbitmq-v4.elisra.svc.cluster.local:5672/"}
  }' | n create -f -
fi
k apply -f manifests/10-rabbitmq.yaml
n rollout status statefulset/rabbitmq-v4 --timeout=300s
if [ -n "$legacy" ]; then
  echo ">> removing the replaced RabbitMQ 3.13 broker and its demo secrets"
  n delete statefulset/rabbitmq service/rabbitmq service/rabbitmq-headless \
    secret/rabbitmq-credentials secret/rabbitmq-keda --ignore-not-found --wait=true
  n delete pvc/data-rabbitmq-0 --ignore-not-found
fi
n delete job rabbitmq-declare-queue --ignore-not-found --wait=true
k apply -f manifests/11-rabbitmq-declare-queue.yaml
sed "s/:RELEASE_TAG/:$tag/g" manifests/20-flask-app.yaml | k apply -f -
sed "s/:RELEASE_TAG/:$tag/g" manifests/30-nginx-proxy.yaml | k apply -f -
k apply -f manifests/50-network-policy.yaml
k apply -f manifests/60-disruption-budgets.yaml
k -n elisra wait --for=condition=complete job/rabbitmq-declare-queue --timeout=300s
k -n elisra rollout status deployment/flask-app --timeout=300s
k -n elisra rollout status deployment/nginx-proxy --timeout=300s

echo ">> 4/4 KEDA ScaledObjects for both applications (applied after the queue exists)"
k apply -f manifests/40-keda-scaling.yaml
k -n elisra wait --for=condition=Ready scaledobject/flask-app scaledobject/nginx-proxy --timeout=180s
k -n elisra get scaledobject,hpa,pods
echo "DONE - app: http://127.0.0.1:8088/   scaling demo: bash k8s/keda-demo.sh"
