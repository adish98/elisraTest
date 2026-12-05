#!/bin/sh
set -eu
# Send only app sources to the test container. Its daemon runs outside Jenkins.
tar -C app -cf - . | docker run --rm -i python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016 sh -ec '
    mkdir /tmp/tests && cd /tmp/tests && tar xf -
    pip install --disable-pip-version-check --require-hashes -r requirements.lock -r requirements.txt
    pip install --disable-pip-version-check ruff==0.17.6 pytest==9.2.0
    ruff check .
    python -m pytest -q
'
