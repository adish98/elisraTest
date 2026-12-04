#!/bin/sh
set -eu
builder=elisra-ci
if ! docker buildx inspect "$builder" >/dev/null 2>&1; then
    docker buildx create --name "$builder" --driver docker-container \
        --driver-opt image=moby/buildkit:buildx-stable-1@sha256:baf6138eb8c37644800c7c913fba051e840ebb9ba13eaf92d92ef9a1712d0b4c
fi
docker buildx build --builder "$builder" --pull --platform linux/amd64 \
    --label "org.opencontainers.image.revision=$REVISION" \
    --label "org.opencontainers.image.source=$GITHUB_REPO_URL" \
    --sbom=true --provenance=mode=max -t "$IMAGE:$IMAGE_TAG" \
    --output type=oci,dest=artifact,tar=false "$COMPONENT"
# Load the runnable manifest into the classic Docker engine for smoke testing.
skopeo --override-os linux --override-arch amd64 copy oci:artifact "docker-daemon:$IMAGE:$IMAGE_TAG"
