#!/bin/sh
# run-job <job-name> [-p KEY=VALUE ...]
# Triggers a Jenkins job through the Jenkins CLI, streams its console log and
# exits non-zero when the build does not end with SUCCESS.
set -eu
JOB="${1:?usage: run-job <job-name> [-p KEY=VALUE ...]}"
shift
URL="http://localhost:8080/"
CLI="/tmp/jenkins-cli.jar"
until curl -fsS -o /dev/null "${URL}login"; do
  echo "waiting for Jenkins to be ready..."
  sleep 3
done
[ -s "$CLI" ] || curl -fsSL -o "$CLI" "${URL}jnlpJars/jenkins-cli.jar"
exec java -jar "$CLI" -s "$URL" -auth "admin:${JENKINS_ADMIN_PASSWORD}" build "$JOB" -s -v "$@"
