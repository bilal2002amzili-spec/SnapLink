import json
import logging
import sys

import pytest
from alembic import command
from prometheus_client import REGISTRY
from sqlalchemy import create_engine, inspect
from sqlalchemy.orm import Session

from snaplink.db import engine, get_session
from snaplink.logs import JsonFormatter
from snaplink.main import app


@pytest.fixture
def broken_database(client):
    # Port 1 : aucune base n'y écoute, la connexion échoue réellement.
    broken = create_engine(
        "postgresql+psycopg://127.0.0.1:1/none", connect_args={"connect_timeout": 1}
    )

    def session():
        with Session(broken) as broken_session:
            yield broken_session

    app.dependency_overrides[get_session] = session


def sample(name, **labels):
    return REGISTRY.get_sample_value(name, labels) or 0


def test_index(client):
    response = client.get("/")
    assert response.status_code == 200
    assert "<form" in response.text


def test_health(client):
    assert client.get("/health/live").status_code == 200
    assert client.get("/health/ready").status_code == 200


def test_version_is_exposed(client):
    assert client.get("/health/live").json()["version"] == "dev"


def test_health_without_database(client, broken_database):
    assert client.get("/health/live").status_code == 200
    assert client.get("/health/ready").status_code == 503


def test_metrics_use_route_template(client):
    labels = {"method": "GET", "route": "/{code}"}
    requests = sample("snaplink_http_requests_total", status="404", **labels)
    latency = sample("snaplink_http_request_duration_seconds_count", **labels)

    client.get("/AAAAAAAA")

    assert (
        sample("snaplink_http_requests_total", status="404", **labels) == requests + 1
    )
    assert (
        sample("snaplink_http_request_duration_seconds_count", **labels) == latency + 1
    )

    response = client.get("/metrics")
    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/plain")
    assert "snaplink_http_requests_total" in response.text
    assert "AAAAAAAA" not in response.text


def test_metrics_are_hidden_behind_the_ingress(client):
    response = client.get("/metrics", headers={"X-Forwarded-Host": "snap.test"})
    assert response.status_code == 404


def test_errors_are_counted(client, broken_database):
    labels = {"method": "GET", "route": "/{code}"}
    before = sample("snaplink_http_errors_total", **labels)
    assert client.get("/AAAAAAAA").status_code == 500
    assert sample("snaplink_http_errors_total", **labels) == before + 1


def test_unknown_paths_and_methods_share_one_series(client):
    labels = {"method": "OTHER", "route": "unmatched", "status": "404"}
    before = sample("snaplink_http_requests_total", **labels)
    client.request("BREW", "/a/b/c")
    assert sample("snaplink_http_requests_total", **labels) == before + 1


def test_request_log(client, caplog):
    client.get("/health/live")
    record = next(r for r in caplog.records if r.name == "snaplink.access")
    entry = json.loads(JsonFormatter().format(record))
    assert entry["level"] == "INFO"
    assert entry["path"] == "/health/live"
    assert entry["status"] == 200
    assert entry["duration_ms"] >= 0


def test_exception_log_is_one_json_line():
    try:
        raise ValueError("oups")
    except ValueError:
        record = logging.LogRecord(
            "test", logging.ERROR, __file__, 1, "échec", None, sys.exc_info()
        )
    line = JsonFormatter().format(record)
    assert "\n" not in line
    assert "ValueError: oups" in json.loads(line)["exception"]


def test_migrations(alembic_config):
    command.check(alembic_config)  # le modèle et les migrations concordent
    command.downgrade(alembic_config, "base")
    assert not inspect(engine).has_table("links")
    command.upgrade(alembic_config, "head")
    assert inspect(engine).has_table("links")
