#!/bin/sh
set -eu
# Send only app sources to the test container. Its daemon runs outside Jenkins.
tar -C app -cf - . | docker run --rm -i python:3.12-alpine@sha256:c5ba3deef00c7758561a0f03c26f44f10589263d40e732b8748e0d1f38f6dd89 sh -ec '
    mkdir /tmp/tests && cd /tmp/tests && tar xf -
    pip install --disable-pip-version-check --require-hashes -r requirements.txt
    pip install --disable-pip-version-check ruff==0.17.6 pytest==9.2.0
    ruff check .
    python -m pytest -q
'
