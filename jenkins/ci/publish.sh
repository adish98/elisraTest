#!/bin/sh
set -eu
umask 077
DOCKER_CONFIG=$(mktemp -d)
export DOCKER_CONFIG
trap 'rm -rf "$DOCKER_CONFIG"' EXIT
auth="$DOCKER_CONFIG/config.json"
printf '%s' "$DOCKERHUB_TOKEN" | skopeo login --authfile "$auth" --username "$DOCKERHUB_LOGIN" --password-stdin docker.io
publish() {
    skopeo copy --all --preserve-digests --dest-authfile "$auth" oci:artifact "docker://docker.io/$IMAGE:$1"
}
publish "$IMAGE_TAG"
publish "$BUILD_NUMBER"
if [ "$GITHUB_BRANCH" = main ] && [ "$(git rev-parse refs/remotes/origin/main)" = "$REVISION" ]; then
    publish latest
fi
