# Elisra DevOps assignment

Jenkins (configured entirely as code) builds two images from this repository:
- a Flask service that lists the running containers of the local Docker engine;
- an nginx reverse proxy in front of it.

Jenkins tests and scans both images, publishes them to Docker Hub tagged with the Git commit SHA, and verifies a request through the proxy. A local Kubernetes cluster (kind) runs the same images next to RabbitMQ. KEDA scales both deployments up and down with the depth of a RabbitMQ queue.

Images: [adish12/elisra-flask-app](https://hub.docker.com/r/adish12/elisra-flask-app) · [adish12/elisra-nginx-proxy](https://hub.docker.com/r/adish12/elisra-nginx-proxy). The assignment text is in [INSTRUCTIONS.md](INSTRUCTIONS.md).

```
                        GitHub (this repository)
                                 |  cloned by seed-job and by every pipeline run
                                 v
+----------------------- Windows host / Docker Desktop -------------------------+
|  jenkins container (UI on 127.0.0.1:8080, drives the host Docker engine)      |
|    seed-job ............ runs jenkins/jobs.groovy (Job DSL) -> creates the jobs |
|    release ............. one commit SHA -> 01 + 02 in parallel -> 03          |
|    01-build-flask-app .. hadolint, ruff, pytest, build, smoke, Trivy, push    |
|    02-build-nginx-proxy  hadolint, build, diff vs default config, Trivy, push |
|    03-run-and-verify ... pull both images (same SHA), run on network elisra-net |
|        flask-app ----> elisra-docker-proxy (read-only, GET-only socket proxy)  |
|        nginx-proxy :8080 -> 127.0.0.1:8090 ONLY -> request -> verify           |
|                                                                               |
|  kind cluster "elisra" (Kubernetes 1.35), kubectl context kind-elisra         |
|    ns keda   : KEDA operator + metrics API (Helm chart 2.21.1)                |
|    ns elisra : rabbitmq-v4-0 (RabbitMQ 4, queue "tasks")                       |
|                flask-app   <- KEDA ScaledObject: 5 msgs/pod, 1..5 pods        |
|                nginx-proxy <- KEDA ScaledObject: 10 msgs/pod, 1..3 pods       |
|                nginx-proxy NodePort 30080 -> 127.0.0.1:8088                   |
+-------------------------------------------------------------------------------+
```

## Repository layout

```
INSTRUCTIONS.md          the assignment
app/                     Flask service (app.py, tests, Dockerfile, hashed requirements, socket-proxy.conf)
nginx/                   reverse proxy (Dockerfile, templates/default.conf.template)
jenkins/                 Jenkins image, JCasC (casc.yaml), Job DSL (jobs.groovy), pipelines/, ci/ scripts,
                         docker-compose.yml, prepare-secrets.ps1, .env.example
k8s/                     kind-config.yaml, deploy.sh, keda-demo.sh, manifests/
docs/evidence/           console logs of the latest successful runs
.github/dependabot.yml   weekly base-image and pip updates
```

## Requirement → implementation

| Requirement | Implementation |
|---|---|
| Jenkins Groovy file that creates jobs (Job DSL) | `jenkins/jobs.groovy`, run by `seed-job`. `seed-job` itself is defined as code in `jenkins/casc.yaml`. |
| 1. Pipeline job pulls from GitHub, builds and pushes to Docker Hub | `01-build-flask-app`: checks out the commit from GitHub, runs lint and unit tests, builds, smoke-tests and scans the image, then pushes `adish12/elisra-flask-app:<commit SHA>`. |
| 1. Flask app talks to the local Docker engine and lists running containers | `app/app.py` lists every running container through a read-only socket proxy (`app/socket-proxy.conf`). The proxy allows only `GET /containers/json` and `GET /version`; any other method is rejected with 405 and any other path with 403. |
| 2. Default nginx Dockerfile, modified | `nginx/Dockerfile` starts from the default unprivileged nginx image (`nginxinc/nginx-unprivileged`, non-root, port 8080) and replaces its default server block with `templates/default.conf.template`. Job 02 prints a `diff` against the image's default config. |
| 2. `proxy_pass` to the first container | `proxy_pass http://${UPSTREAM_HOST}:${UPSTREAM_PORT};` → `flask-app:5000` |
| 2. Inject the source IP into the request headers | `X-Real-IP $remote_addr` and `X-Forwarded-For $remote_addr`. nginx is the outermost proxy, so it overwrites any header the client sent. |
| 2. Push to Docker Hub | `02-build-nginx-proxy` pushes `adish12/elisra-nginx-proxy:<commit SHA>` after the scan. |
| 3. Run both containers | `03-run-and-verify` runs `flask-app` (no published port) and `nginx-proxy` on network `elisra-net`, and checks that both images carry the same commit SHA. |
| 3. Expose nginx only on the local Jenkins machine | `-p 127.0.0.1:8090:8080`, asserted with `docker port`. |
| 3. Send a request, verify, finish successfully | `jenkins/ci/verify.sh` sends a request with a forged `X-Forwarded-For` through `127.0.0.1:8090`, then checks: the header was overwritten with the real source IP, the Docker engine was reachable, and the list contains the pair **and** the Jenkins container (proof that the whole engine is listed). |
| 4. K8s cluster with an application | kind cluster `elisra` running `flask-app` and `nginx-proxy` at the released commit SHA. |
| 4. Third-party queue application | RabbitMQ 4 StatefulSet with a generated password; queue `tasks` (durable, TTL 10 min, max 1000 messages). |
| 4. KEDA | Helm chart `kedacore/keda` 2.21.1 in namespace `keda`. |
| 4. KEDA on both containers, scale up and down | Two ScaledObjects with a RabbitMQ `QueueLength` trigger. `k8s/keda-demo.sh` scales 1→5 and 1→3, then back to 1. |

## How to run

Prerequisites: Docker Desktop, Git Bash, kind, kubectl, Helm, `jq` and `openssl`. Run the commands from the repository root.

### Jenkins

1. Create `jenkins/.env` from `jenkins/.env.example`. It holds non-secret settings only: Docker Hub username, GitHub repository URL, branch.
2. Store the secrets as Compose secret files under `jenkins/secrets/`, which is Git-ignored. In PowerShell:
   ```powershell
   powershell -File jenkins\prepare-secrets.ps1
   ```
   It asks for the Docker Hub access token (Read & Write) and the Jenkins admin password, and writes them to `jenkins/secrets/`.
3. Start Jenkins and run the release:
   ```bash
   docker compose -f jenkins/docker-compose.yml up -d --build
   docker exec jenkins run-job seed-job
   docker exec jenkins run-job release
   ```

`release` builds jobs 01 and 02 from one commit, then runs job 03 with that commit's full SHA. Job 03 can also be run on its own for an already-published commit: `docker exec jenkins run-job 03-run-and-verify -p IMAGE_TAG=<40-character SHA>`.

Job 03 leaves the pair running. Links: [Jenkins](http://127.0.0.1:8080/) (user `admin`) · [application](http://127.0.0.1:8090/)

### Kubernetes

Deploy a commit whose `release` succeeded, because both images must exist on Docker Hub with that SHA:

```bash
bash k8s/deploy.sh <40-character commit SHA>
bash k8s/keda-demo.sh 50
```

`deploy.sh` does the following:
1. Creates the kind cluster if needed.
2. Installs KEDA.
3. Generates the RabbitMQ secret on the first run.
4. Deploys RabbitMQ, the two applications, the NetworkPolicies and the disruption budgets.
5. Applies the KEDA objects last.

On clusters created before the RabbitMQ 4 upgrade, it also cuts over from the old 3.13 broker and removes it.

The demo:
1. publishes 50 messages to `tasks`;
2. waits for both deployments to scale up;
3. purges the queue;
4. waits for both to return to one pod.

Creating the cluster selects the `kind-elisra` kubectl context. Link: [application in Kubernetes](http://127.0.0.1:8088/)

## Security and hardening

- **Secrets:** the Docker Hub token and the admin password are Compose secret files that JCasC reads from `/run/secrets`. They are not environment variables, so builds and `docker inspect` cannot see them. The Jenkins CLI uses a generated API token stored with mode 600.
- **Publishing:** each push uses a temporary Docker config directory that is deleted afterwards. Images are tagged with the full commit SHA, and job 03 deploys exactly that SHA.
- **Supply chain:**
  - base images are pinned by digest;
  - Python dependencies are locked with hashes;
  - Jenkins plugins are pinned;
  - Trivy fails the build on fixable High or Critical vulnerabilities;
  - Dependabot proposes updates weekly.
- **Containers:** both images run as non-root with health checks. Job 03 runs them read-only, with all capabilities dropped, `no-new-privileges` and resource limits.
- **nginx:**
  - `server_tokens off`;
  - security headers;
  - request size and timeout limits;
  - requests whose Host header is not `localhost` or `127.0.0.1` get the connection closed (444).
- **Kubernetes:**
  - the namespace enforces Pod Security `baseline` and warns and audits on `restricted`, and every pod passes `restricted`;
  - no service-account tokens are mounted;
  - startup, readiness and liveness probes;
  - PodDisruptionBudgets;
  - KEDA `fallback`;
  - `externalTrafficPolicy: Local`.

## Design notes and trade-offs

- **"Both containers"** means the Flask and nginx deployments. Each has its own ScaledObject on the same queue (5 and 10 messages per pod). Nothing consumes the queue: the demo publishes and purges messages to show scaling in both directions. A production design would scale a worker that consumes the queue, and scale the web tier on CPU or request rate.
- **Jenkins runs as root with the host Docker socket**, and builds run on the controller (1 executor). That is acceptable for a local single-user demo. A production setup would use ephemeral agents and rootless builds.
- **Job DSL script security is off.** The seed job only processes this repository's own `jobs.groovy`. Anyone who can push to `main` can therefore run code in Jenkins, so protect the branch.
- **The Flask app needs the Docker engine** (requirement 1). It reaches it only through the GET-only proxy, never through the socket directly.
- **In Kubernetes, the Flask pods have no Docker engine** (the kind nodes run containerd), so `/` reports `docker_engine: unreachable` and still serves the request.
- **NetworkPolicies are declared but not enforced on this kind cluster:** kind's default network plugin (kindnet) did not block traffic in testing. Use Calico or Cilium (`networking.disableDefaultCNI: true` in `kind-config.yaml`) to enforce them.
- **cgroup v1:** the kind kubelet sets `failCgroupV1: false`, so Kubernetes 1.35 starts on the cgroup v1 Docker Desktop host.
- **No SCM trigger:** Jenkins listens only on localhost, so GitHub webhooks cannot reach it. Releases are started manually with `run-job release`.

## Evidence

| Log | Observed result |
|---|---|
| [seed-job](docs/evidence/seed-job.log) | Created `release`, `01-build-flask-app`, `02-build-nginx-proxy` and `03-run-and-verify`. |
| [release](docs/evidence/release.log) | Built, scanned and verified commit `bbb566ca4357…`. All three downstream jobs succeeded. |
| [01-build-flask-app](docs/evidence/01-build-flask-app.log) | Lint, 4 unit tests, smoke test through the socket proxy, Trivy gate and push. |
| [02-build-nginx-proxy](docs/evidence/02-build-nginx-proxy.log) | Lint, the diff against the default config, `nginx -T` checks, Trivy gate and push. |
| [03-run-and-verify](docs/evidence/03-run-and-verify.log) | Loopback-only binding, forged `X-Forwarded-For` overwritten, the whole engine listed. |
| [k8s-deploy](docs/evidence/k8s-deploy.log) | Deployed the released SHA and removed the old 3.13 broker. Both ScaledObjects reached Ready. |
| [keda-demo](docs/evidence/keda-demo.log) | 50 messages: flask-app 1→5 and nginx-proxy 1→3. After the purge, both returned to 1. |

## Cleanup

```bash
docker compose -f jenkins/docker-compose.yml down        # add -v to delete the Jenkins data volume
sh jenkins/ci/cleanup-pair.sh                             # job 03 containers and networks
kind delete cluster --name elisra
```
