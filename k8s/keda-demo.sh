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

# rabbitmqadmin runs inside the broker pod, using the credentials from the pod's own environment
rmq() { k exec rabbitmq-0 -- sh -c "rabbitmqadmin -u \"\$RABBITMQ_DEFAULT_USER\" -p \"\$RABBITMQ_DEFAULT_PASS\" $*"; }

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
  rmq list queues name messages
  k get scaledobject,hpa
  k get deploy flask-app nginx-proxy
}

want_flask=$(clamp "$(ceil_div "$COUNT" 5)" 1 5)    # ScaledObject flask-app:   value "5",  max 5
want_nginx=$(clamp "$(ceil_div "$COUNT" 10)" 1 3)   # ScaledObject nginx-proxy: value "10", max 3

echo ">> before"; state
echo ">> publishing $COUNT messages to queue 'tasks'"
k exec rabbitmq-0 -- sh -c "for i in \$(seq 1 $COUNT); do rabbitmqadmin -u \"\$RABBITMQ_DEFAULT_USER\" -p \"\$RABBITMQ_DEFAULT_PASS\" publish exchange=amq.default routing_key=tasks payload=job-\$i >/dev/null; done"
echo ">> scale UP - expecting flask-app=$want_flask, nginx-proxy=$want_nginx"
wait_replicas flask-app "$want_flask" 180
wait_replicas nginx-proxy "$want_nginx" 180
state
echo ">> purging queue 'tasks'"
rmq purge queue name=tasks
echo ">> scale DOWN - expecting 1 replica each"
wait_replicas flask-app 1 240
wait_replicas nginx-proxy 1 240
state
echo ">> KEDA demo finished OK"
