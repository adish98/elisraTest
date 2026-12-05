# Elisra DevOps assignment

## Overview

Jenkins builds a Flask container inventory service and its nginx reverse proxy from this repository, publishes the images, and verifies a request through the proxy. A local Kubernetes cluster runs the same images and scales both deployments against the number of messages waiting in RabbitMQ. [Flask image](https://hub.docker.com/r/adish12/elisra-flask-app) · [nginx image](https://hub.docker.com/r/adish12/elisra-nginx-proxy)

```
                         GitHub repo (public)  <-- you push here
                                 |  git clone (seed-job and every pipeline run)
                                 v
+----------------------- Windows host / Docker Desktop ------------------------+
|  jenkins container (UI on 127.0.0.1:8080, uses the host Docker engine)       |
|    seed-job ............ runs jenkins/jobs.groovy (Job DSL) -> creates 01-03 |
|    01-build-flask-app .. build + smoke test + push -> Docker Hub             |
|    02-build-nginx-proxy  diff vs default nginx + build + validate + push     |
|    03-run-and-verify ... pull both images and run them on network elisra-net:|
|         flask-app   (port 5000, NOT published)                               |
|         nginx-proxy (port 80 -> 127.0.0.1:8090 ONLY) -> request -> verify    |
|                                                                              |
|  kind cluster "elisra" (Kubernetes 1.35), kubectl context kind-elisra        |
|    ns keda   : KEDA operator + metrics API (Helm chart 2.21.1)               |
|    ns elisra : rabbitmq-0 (3rd-party queue, queue "tasks")                   |
|                flask-app   <- KEDA ScaledObject: 5 msgs/pod, 1..5 pods       |
|                nginx-proxy <- KEDA ScaledObject: 10 msgs/pod, 1..3 pods      |
|                nginx-proxy NodePort 30080 -> 127.0.0.1:8088                  |
+------------------------------------------------------------------------------+
```

## Repository layout

```
.gitattributes
.gitignore
INSTRUCTIONS.md                 (the assignment, already in place)
README.md                       (Phase 7)
app/       app.py  requirements.txt  Dockerfile  .dockerignore
nginx/     Dockerfile  templates/default.conf.template
jenkins/   Dockerfile  plugins.txt  run-job.sh  casc.yaml  jobs.groovy
           docker-compose.yml  .env.example  (.env: local only, git-ignored)
           pipelines/01-build-flask-app.Jenkinsfile
           pipelines/02-build-nginx-proxy.Jenkinsfile
           pipelines/03-run-and-verify.Jenkinsfile
k8s/       kind-config.yaml  deploy.sh  keda-demo.sh
           manifests/00-namespace.yaml  10-rabbitmq.yaml  11-rabbitmq-declare-queue.yaml
                     20-flask-app.yaml  30-nginx-proxy.yaml  40-keda-scaling.yaml
docs/evidence/                  (Phase 7: logs of the successful runs)
```

## Requirement → implementation

| Requirement (INSTRUCTIONS.md) | Implementation |
|---|---|
| Jenkins Groovy file that creates jobs (Job DSL plugin) | `jenkins/jobs.groovy`, run by `seed-job`. `seed-job` itself is defined as code in `jenkins/casc.yaml`. |
| 1. Pipeline job pulls from GitHub, builds and pushes to Docker Hub | `01-build-flask-app`: SCM checkout from GitHub, `docker build`, smoke test, image tagged with the full Git commit SHA |
| 1. Flask app talks to the local Docker engine and lists running containers | `app/app.py` uses the Docker SDK over `/var/run/docker.sock`: `/api/containers` and `/` |
| 2. Default Nginx Dockerfile, modified | `nginx/Dockerfile` (`FROM nginx:stable-alpine`, default server block removed, template added). Job 02 prints a `diff` against the default config. |
| 2. `proxy_pass` to the first container | `proxy_pass http://${UPSTREAM_HOST}:${UPSTREAM_PORT};` → `flask-app:5000` |
| 2. Inject source IP into request headers | `X-Real-IP $remote_addr`, `X-Forwarded-For $proxy_add_x_forwarded_for`. Job 02 asserts both lines. |
| 2. Push to Docker Hub | `02-build-nginx-proxy`, stage "Push to Docker Hub" |
| 3. Run both containers | `03-run-and-verify`: `flask-app` (unpublished) and `nginx-proxy` on network `elisra-net` |
| 3. Expose nginx only on the local Jenkins machine | `-p 127.0.0.1:8090:80`, asserted with `docker port` |
| 3. Send a request, verify, finish successfully | `curl` through `127.0.0.1:8090`, then `jq -e` checks: headers injected, both containers listed. Build result SUCCESS. |
| 4. K8s cluster with at least one application | kind cluster `elisra` running `flask-app` and `nginx-proxy` |
| 4. Any third-party queue application | RabbitMQ 3.13 StatefulSet, queue `tasks` |
| 4. KEDA | Helm chart `kedacore/keda` 2.21.1 in namespace `keda` |
| 4. KEDA on both containers, scale up and down | Two ScaledObjects (rabbitmq `QueueLength` trigger). `k8s/keda-demo.sh` shows 1→5/1→3 and back to 1. |

## How to run

Run the commands from the repository root in Git Bash on Windows with Docker Desktop running. The Kubernetes deployment uses kind, kubectl and Helm.

### Jenkins

On first setup, copy the example and edit the local file.

```bash
cp jenkins/.env.example jenkins/.env
```

In `jenkins/.env`, set `GITHUB_REPO_URL=https://github.com/adish98/elisraTest.git`, `GITHUB_BRANCH=main`, a local alphanumeric admin password, your Docker Hub username and its Read & Write token. The seed job and all pipelines read the files pushed to GitHub.

```bash
docker compose -f jenkins/docker-compose.yml up -d --build
docker exec jenkins run-job seed-job
docker exec jenkins run-job release
```

Sign in to Jenkins as `admin` using the password in the local file. Job 03 leaves the verified application running. [Jenkins](http://127.0.0.1:8080/) · [Docker application](http://127.0.0.1:8090/)

### Kubernetes

Both images use the same full Git commit SHA. Deploy after the release job for that commit succeeds. The manifests pull the public `adish12` images. To run a fork's images, set the image references in `20-flask-app.yaml` and `30-nginx-proxy.yaml` to the namespace used by its Jenkins jobs.

```bash
bash k8s/deploy.sh "$(git rev-parse HEAD)"
bash k8s/keda-demo.sh 50
```

The demo puts 50 messages on the `tasks` queue, waits for both deployments to scale up, purges the queue, and waits for both to return to one ready pod. Creating the cluster selects the `kind-elisra` kubectl context. [Kubernetes application](http://127.0.0.1:8088/)

## Design notes and interpretations

- “Both containers” means Flask and nginx. Each deployment has its own KEDA ScaledObject. Flask targets five queued messages per pod with a maximum of five pods. nginx targets ten messages per pod with a maximum of three. Both keep one replica for an empty queue.
- Jenkins runs in Docker with the host engine socket mounted. Job 03 checks that nginx is bound to `127.0.0.1:8090` and sends its request from the Docker host's network namespace. nginx sets `X-Real-IP` and appends the source address to `X-Forwarded-For`. Flask echoes both values so the job can verify the request.
- The kind nodes use containerd. Flask pods have no Docker socket mounted, so the root endpoint reports `docker_engine: unreachable` while serving the request normally.
- The kind kubelet configuration sets `failCgroupV1: false` so Kubernetes 1.35 can start on the cgroup v1 Docker Desktop host.
- Access to the Docker socket grants root-equivalent control over the host engine. The RabbitMQ credentials in the manifests are for this local demo. Keep the Docker Hub token in the Git-ignored `jenkins/.env` file, which supplies the Jenkins credential at startup.

## Evidence

| Check | Observed result |
|---|---|
| [Seed job](docs/evidence/seed-job.log) | Build #1 created all three pipeline jobs. |
| [Flask pipeline](docs/evidence/01-build-flask-app.log) | Build #1 verified container discovery and pushed tags `1` and `latest`. |
| [nginx pipeline](docs/evidence/02-build-nginx-proxy.log) | Build #1 compared and validated the proxy configuration and pushed both tags. |
| [End-to-end request](docs/evidence/03-run-and-verify.log) | Build #1 verified the loopback binding, both source-IP headers, and both container names. |
| [Cluster deployment](docs/evidence/k8s-deploy.log) | RabbitMQ declared the queue and both KEDA ScaledObjects reached Ready. |
| [Scaling demo](docs/evidence/keda-demo.log) | With 50 messages, Flask scaled from 1 to 5 ready pods and nginx from 1 to 3. After the purge, both returned to 1. |

## Cleanup

Run from the repository root. Add `-v` to the Compose command to delete the Jenkins data volume as well.

```bash
docker compose -f jenkins/docker-compose.yml down
docker rm -f nginx-proxy flask-app
docker network rm elisra-net
kind delete cluster --name elisra
```
