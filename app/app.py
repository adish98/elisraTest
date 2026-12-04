"""elisra-flask-app - a small Flask web app that lists the containers running on the local Docker engine.

Endpoints
  GET /                -> JSON: hostname, the source-IP headers this request carried, running containers
  GET /api/containers  -> JSON: running containers only (HTTP 503 if the Docker engine is unreachable)
  GET /healthz         -> JSON: liveness/readiness probe, never touches Docker
"""
import os
import socket

import docker
from flask import Flask, jsonify, request

app = Flask(__name__)


def list_running_containers():
    """Running containers of the engine at DOCKER_HOST (default unix:///var/run/docker.sock)."""
    client = docker.APIClient(base_url=os.environ.get("DOCKER_HOST", "unix:///var/run/docker.sock"), timeout=5)
    try:
        return [
            {
                "id": c["Id"][:12],
                "name": c["Names"][0].lstrip("/"),
                "image": c["Image"],
                "status": c["State"],
            }
            for c in client.containers()
        ]
    finally:
        client.close()


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


@app.get("/api/containers")
def api_containers():
    try:
        containers = list_running_containers()
    except docker.errors.DockerException:
        app.logger.exception("Docker inventory request failed")
        return jsonify(error="docker engine unreachable"), 503
    return jsonify(count=len(containers), containers=containers)


@app.get("/")
def index():
    body = {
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
    return jsonify(body)


if __name__ == "__main__":  # local debugging only; the image runs gunicorn
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "5000")))
