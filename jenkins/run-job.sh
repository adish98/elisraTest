#!/bin/sh
set -eu
job=${1:?usage: run-job JOB [-p NAME=VALUE]}
shift
url=http://localhost:8080/
auth="$JENKINS_HOME/.elisra-cli-auth"
for attempt in $(seq 1 60); do
    if [ -s "$auth" ] && curl -fsS --max-time 3 -o /dev/null "${url}login"; then break; fi
    if [ "$attempt" = 60 ]; then echo "Jenkins readiness timed out" >&2; exit 1; fi
    sleep 3
done
cli=$(mktemp)
trap 'rm -f "$cli"' EXIT
curl -fsS --max-time 30 -o "$cli" "${url}jnlpJars/jenkins-cli.jar"
java -jar "$cli" -s "$url" -auth "@$auth" build "$job" -s -v "$@"
