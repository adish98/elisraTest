#!/usr/bin/env bash
# KEDA demo: publish messages to RabbitMQ -> flask-app and nginx-proxy scale UP;
# purge the queue -> both scale back DOWN to 1 replica.
# Usage (from the repo root):  bash k8s/keda-demo.sh [messages]      (default: 50)
set -euo pipefail
export MSYS_NO_PATHCONV=1                  # Git Bash on Windows: do not rewrite /paths in arguments
CONTEXT="${KUBE_CONTEXT:-kind-elisra}"
NS=elisra
COUNT="${1:-50}"
k() { kubectl --context "$CONTEXT" -n "$NS" "$@"; }

[[ "$COUNT" =~ ^[1-9][0-9]{0,2}$|^1000$ ]] || { echo 'Specify 1..1000 messages' >&2; exit 1; }
cd "$(dirname "$0")"
# Reuse the queue declaration Job's restricted pod, network label and secret references.
client=$(k create --dry-run=client -f manifests/11-rabbitmq-declare-queue.yaml -o json |
  jq '{apiVersion:"v1",kind:"Pod",metadata:{generateName:"keda-demo-",labels:.spec.template.metadata.labels},spec:.spec.template.spec}
    | .spec.containers[0].command=["sleep","1200"] | del(.spec.containers[0].args)' |
  k create -f - -o name | tr -d '\r')
trap 'k delete "$client" --wait=false' EXIT
k wait --for=condition=Ready "$client" --timeout=120s
queue_depth() { k exec rabbitmq-v4-0 -- rabbitmqctl -q list_queues --no-table-headers name messages | awk '$1 == "tasks" {print $2}' | tr -d '\r'; }

ceil_div() { echo $(( ($1 + $2 - 1) / $2 )); }
clamp() { local v=$1 lo=$2 hi=$3; (( v < lo )) && v=$lo; (( v > hi )) && v=$hi; echo "$v"; }

wait_replicas() {   # wait_replicas <deployment> <expected-ready-replicas> <timeout-seconds>
  local deploy=$1 want=$2 timeout=$3 waited=0 ready
  while :; do
    ready=$(k get deploy "$deploy" -o jsonpath='{.status.readyReplicas}' | tr -d '\r')
    ready=${ready:-0}
    if [ "$ready" = "$want" ]; then echo "   $deploy: $ready/$want ready after ${waited}s"; return 0; fi
    if [ "$waited" -ge "$timeout" ]; then echo "!! $deploy: $ready ready, expected $want (timeout ${timeout}s)"; k get hpa; return 1; fi
    sleep 5; waited=$((waited + 5))
  done
}

state() {
  echo "tasks messages: $(queue_depth)"
  k get scaledobject,hpa
  k get deploy flask-app nginx-proxy
}

want_flask=$(clamp "$(ceil_div "$COUNT" 5)" 1 5)    # ScaledObject flask-app:   value "5",  max 5
want_nginx=$(clamp "$(ceil_div "$COUNT" 10)" 1 3)   # ScaledObject nginx-proxy: value "10", max 3

test "$(queue_depth)" = 0 || { echo "Demo requires an empty tasks queue" >&2; exit 1; }
echo ">> before"; state
echo ">> publishing $COUNT messages to queue 'tasks'"
k exec -i "$client" -- sh -s -- "$COUNT" <<'PUBLISH'
set -eu
for i in $(seq 1 "$1"); do
  result=$(curl -fsS --max-time 5 -u "$username:$password" -H 'Content-Type: application/json' \
    --data "{\"properties\":{},\"routing_key\":\"tasks\",\"payload\":\"job-$i\",\"payload_encoding\":\"string\"}" \
    'http://rabbitmq-v4:15672/api/exchanges/%2F/amq.default/publish')
  echo "$result" | grep -q '"routed":true'
done
PUBLISH
echo ">> scale UP - expecting flask-app=$want_flask, nginx-proxy=$want_nginx"
wait_replicas flask-app "$want_flask" 180
wait_replicas nginx-proxy "$want_nginx" 180
state
echo ">> purging queue 'tasks'"
k exec "$client" -- sh -ec 'curl -fsS --max-time 10 -u "$username:$password" -X DELETE "http://rabbitmq-v4:15672/api/queues/%2F/tasks/contents"'
echo ">> scale DOWN - expecting 1 replica each"
wait_replicas flask-app 1 240
wait_replicas nginx-proxy 1 240
state
echo ">> KEDA demo finished OK"
