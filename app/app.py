import os
import socket

import docker
from flask import Flask, request

app = Flask(__name__)


def list_running_containers() -> list[dict[str, str]]:
    client = docker.APIClient(base_url=os.environ.get("DOCKER_HOST", "unix:///var/run/docker.sock"), timeout=5)
    try:
        containers = []
        for c in client.containers(filters={"status": "running"}):
            containers.append({
                "id": c["Id"][:12],
                "name": c["Names"][0].lstrip("/"),
                "image": c["Image"],
                "status": c["State"],
            })
        return containers
    finally:
        client.close()


@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/api/containers")
def api_containers() -> dict[str, object] | tuple[dict[str, str], int]:
    try:
        containers = list_running_containers()
    except docker.errors.DockerException:
        app.logger.exception("Docker inventory request failed")
        return {"error": "docker engine unreachable"}, 503
    return {"count": len(containers), "containers": containers}


@app.get("/")
def index() -> dict[str, object]:
    body: dict[str, object] = {
        "app": "elisra-flask-app",
        "hostname": socket.gethostname(),
        "request": {
            "remote_addr": request.remote_addr,
            "x_real_ip": request.headers.get("X-Real-IP"),
            "x_forwarded_for": request.headers.get("X-Forwarded-For"),
        },
    }
    try:
        body["containers"] = list_running_containers()
        body["docker_engine"] = "reachable"
    except docker.errors.DockerException:
        app.logger.exception("Docker inventory request failed")
        body["containers"] = []
        body["docker_engine"] = "unreachable"
    return body


if __name__ == "__main__":  # local debugging only; the image runs gunicorn
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "5000")))
