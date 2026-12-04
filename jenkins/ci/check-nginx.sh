#!/bin/sh
set -eu
base=$(awk '/^FROM / {print $2; exit}' nginx/Dockerfile)
docker run --rm --entrypoint cat "$base" /etc/nginx/conf.d/default.conf > original.conf
diff -u original.conf nginx/templates/default.conf.template || [ "$?" = 1 ]
docker run --rm --add-host flask-app:127.0.0.1 "$IMAGE:$IMAGE_TAG" nginx -T > rendered.conf
grep -F 'proxy_pass http://flask-app:5000;' rendered.conf
grep -E 'X-Real-IP +\$remote_addr;' rendered.conf
grep -E 'X-Forwarded-For +\$remote_addr;' rendered.conf
