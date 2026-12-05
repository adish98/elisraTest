#!/bin/sh
set -eu
url="http://127.0.0.1:$HOST_PORT/"
test "$(docker port nginx-proxy 8080/tcp)" = "127.0.0.1:$HOST_PORT"
test -z "$(docker port flask-app)"
test -z "$(docker port elisra-docker-proxy)"
# A client-provided header must be overwritten at this outermost proxy.
docker run --rm --network host curlimages/curl:latest@sha256:3fb7e13e5d179a845c97d78204f3f1064d1907037f26a3ebf91710571151fd93 \
    --retry 12 --retry-all-errors --retry-delay 1 --max-time 5 -fsS \
    -H 'X-Forwarded-For: 192.0.2.123' "$url" > response.json
jq -e '.docker_engine == "reachable" and
    (.request.x_real_ip | type == "string" and length > 0) and
    .request.x_forwarded_for == .request.x_real_ip and
    .request.x_forwarded_for != "192.0.2.123" and
    any(.containers[]; .name == "flask-app") and any(.containers[]; .name == "nginx-proxy") and
    any(.containers[]; .name == "jenkins")' response.json
# The Jenkins container is not part of the pair, so seeing it proves the app lists the whole engine.
echo "Verified the release through $url"
