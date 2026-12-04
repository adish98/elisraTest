#!/bin/sh
set -eu
name="flask-smoke-$BUILD_NUMBER"
net="elisra-smoke-$BUILD_NUMBER"
proxy="$net-proxy"
docker network create --internal "$net"
cleanup() {
    docker rm -f "$name" "$proxy" >/dev/null 2>&1 || :
    docker network rm "$net" >/dev/null
}
trap cleanup EXIT
sh jenkins/ci/socket-proxy.sh "$net" "$proxy"
docker run -d --name "$name" --network "$net" --label org.elisra.inventory=true \
    --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges \
    --memory 256m --cpus 0.5 --pids-limit 100 -e DOCKER_HOST=tcp://docker-proxy:2375 "$IMAGE:$IMAGE_TAG"
for attempt in $(seq 1 30); do
    if docker exec "$name" python -c 'import json,urllib.request; print(json.load(urllib.request.urlopen("http://127.0.0.1:5000/api/containers",timeout=3))["containers"])' | grep -F "$name"; then exit 0; fi
    sleep 1
done
docker logs "$name"
docker logs "$proxy"
exit 1
