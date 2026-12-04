#!/bin/sh
set -eu
app="$DOCKERHUB_USERNAME/elisra-flask-app:$IMAGE_TAG"
nginx="$DOCKERHUB_USERNAME/elisra-nginx-proxy:$IMAGE_TAG"
for image in "$app" "$nginx"; do
    docker pull "$image"
    revision=$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")
    test "$(printf '%.12s' "$revision")" = "$IMAGE_TAG"
done
docker pull nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
sh jenkins/ci/cleanup-pair.sh
touch .pair-started
docker network create elisra-net
docker network create --internal elisra-sock
sh jenkins/ci/socket-proxy.sh elisra-sock elisra-docker-proxy
run_service() {
    docker run -d --restart unless-stopped --label org.elisra.inventory=true \
        --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges \
        --memory 256m --cpus 0.5 --pids-limit 100 "$@"
}
run_service --name flask-app --network elisra-net -e DOCKER_HOST=tcp://docker-proxy:2375 "$app"
docker network connect elisra-sock flask-app
run_service --name nginx-proxy --network elisra-net -p "127.0.0.1:$HOST_PORT:8080" "$nginx"
