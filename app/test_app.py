from unittest.mock import Mock

import docker

import app as service


def test_health():
    response = service.app.test_client().get("/healthz")
    assert response.status_code == 200
    assert response.json == {"status": "ok"}


def test_inventory_requests_running_containers(monkeypatch):
    engine = Mock()
    engine.containers.return_value = []
    monkeypatch.setattr(docker, "APIClient", Mock(return_value=engine))

    response = service.app.test_client().get("/api/containers")

    assert response.json == {"count": 0, "containers": []}
    engine.containers.assert_called_once_with(filters={"status": "running"})


def test_root(monkeypatch):
    monkeypatch.setattr(service, "list_running_containers", list)
    response = service.app.test_client().get("/")
    assert response.status_code == 200
    assert response.json["docker_engine"] == "reachable"


def test_engine_down(monkeypatch):
    def unavailable():
        raise docker.errors.DockerException("private detail")

    monkeypatch.setattr(service, "list_running_containers", unavailable)
    client = service.app.test_client()
    assert client.get("/api/containers").status_code == 503
    assert client.get("/").json["docker_engine"] == "unreachable"
    assert b"private detail" not in client.get("/api/containers").data
