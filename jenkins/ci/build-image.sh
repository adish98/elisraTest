#!/bin/sh
set -eu

docker build --pull --platform linux/amd64 -t "$IMAGE:$IMAGE_TAG" "$COMPONENT"
