#!/bin/sh
set -eu
image=nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
socket_gid=$(docker run --rm --user 101:101 --cap-drop ALL --read-only \
    -v /var/run/docker.sock:/var/run/docker.sock:ro --entrypoint stat "$image" -c %g /var/run/docker.sock)
docker run -d --name "$2" --network "$1" --network-alias docker-proxy \
    --restart unless-stopped --read-only --tmpfs /tmp:uid=101,gid=101 \
    --user 101:101 --group-add "$socket_gid" --cap-drop ALL \
    --security-opt no-new-privileges --memory 64m --cpus 0.25 --pids-limit 32 \
    -v /var/run/docker.sock:/var/run/docker.sock:ro \
    -e "INVENTORY_CONFIG=$(cat app/socket-proxy.conf)" --entrypoint sh "$image" \
    -ec 'printf "%s\n" "$INVENTORY_CONFIG" > /tmp/inventory.conf; exec nginx -c /tmp/inventory.conf -g "daemon off;"'
