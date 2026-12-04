FROM docker:cli@sha256:4e60c31615e83523afbb59773b25d055c0da9edcd5f80a4c6a6eebad49de1a25 AS cli
FROM aquasec/trivy:latest@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 AS scanner
FROM hadolint/hadolint:latest-alpine@sha256:a1d49ae1a4e83c1dbad26b8c1ad7588c8bd1e04f4866b34ad3cac50335198552 AS lint
FROM jenkins/jenkins:lts-jdk25@sha256:4d85f6cf5a8939647921564952d12a5a761f32a3bc520c2f4e5c3cafa7ea660f
USER 0:0
RUN apt-get update \
 && apt-get install -y --no-install-recommends jq=1.7.1-6+deb13u4 skopeo=1.18.0+ds1-1+b5 \
 && rm -rf /var/lib/apt/lists/*
COPY --from=cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=cli /usr/local/libexec/docker/cli-plugins/docker-buildx /usr/local/libexec/docker/cli-plugins/docker-buildx
COPY --from=scanner /usr/local/bin/trivy /usr/local/bin/trivy
COPY --from=lint /bin/hadolint /usr/local/bin/hadolint
COPY --chmod=0755 run-job.sh /usr/local/bin/run-job
USER 1000:1000
COPY --chown=jenkins:jenkins plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --latest=false --plugin-file /usr/share/jenkins/ref/plugins.txt
COPY --chown=jenkins:jenkins cli-token.groovy /usr/share/jenkins/ref/init.groovy.d/cli-token.groovy
COPY --chown=jenkins:jenkins casc.yaml /var/jenkins_conf/casc.yaml
ENV CASC_JENKINS_CONFIG=/var/jenkins_conf/casc.yaml \
    JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
