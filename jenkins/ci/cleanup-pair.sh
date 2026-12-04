#!/bin/sh
set -eu
for container in nginx-proxy flask-app elisra-docker-proxy; do
    if docker container inspect "$container" >/dev/null 2>&1; then docker rm -f "$container"; fi
done
for net in elisra-net elisra-sock; do
    if docker network inspect "$net" >/dev/null 2>&1; then docker network rm "$net"; fi
done
