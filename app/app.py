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
    client = docker.from_env(timeout=5)
    try:
        return [
            {
                "id": c.short_id,
                "name": c.name,
                "image": c.attrs.get("Config", {}).get("Image", ""),
                "status": c.status,
            }
            for c in client.containers.list(ignore_removed=True)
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
    except Exception as exc:  # socket missing, permission denied, engine down, ...
        return jsonify(error="docker engine unreachable", detail=str(exc)), 503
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
    except Exception as exc:  # e.g. in Kubernetes, where no Docker socket is mounted
        body["containers"] = []
        body["docker_engine"] = f"unreachable: {exc}"
    return jsonify(body)


if __name__ == "__main__":  # local debugging only; the image runs gunicorn
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "5000")))
