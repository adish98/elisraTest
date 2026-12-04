#!/bin/sh
set -eu
docker run -d --name "$2" --network "$1" --network-alias docker-proxy \
    --restart unless-stopped --read-only --tmpfs /tmp --user 0:0 --cap-drop ALL \
    --security-opt no-new-privileges --memory 64m --cpus 0.25 --pids-limit 32 \
    -v /var/run/docker.sock:/var/run/docker.sock:ro \
    -e "INVENTORY_CONFIG=$(cat app/socket-proxy.conf)" --entrypoint sh nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03 \
    -ec 'printf "%s\n" "$INVENTORY_CONFIG" > /tmp/inventory.conf; exec nginx -c /tmp/inventory.conf -g "daemon off;"'
