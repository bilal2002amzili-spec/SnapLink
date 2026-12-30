import os
from pathlib import Path

import pytest

# Variable distincte de DATABASE_URL : les tests vident la base.
if "TEST_DATABASE_URL" not in os.environ:
    pytest.exit("TEST_DATABASE_URL doit désigner une base PostgreSQL de test", 2)
os.environ["DATABASE_URL"] = os.environ["TEST_DATABASE_URL"]
os.environ["PUBLIC_URL"] = "https://snap.test"
os.environ["LOG_LEVEL"] = "INFO"

from alembic import command  # noqa: E402
from alembic.config import Config  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import delete  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from snaplink.db import Link, engine  # noqa: E402
from snaplink.main import app  # noqa: E402


@pytest.fixture(scope="session")
def alembic_config():
    return Config(Path(__file__).parents[1] / "alembic.ini")


@pytest.fixture(scope="session", autouse=True)
def database(alembic_config):
    command.upgrade(alembic_config, "head")
    yield
    engine.dispose()


@pytest.fixture(autouse=True)
def empty_links(database):
    with Session(engine) as session:
        session.execute(delete(Link))
        session.commit()


@pytest.fixture
def client():
    with TestClient(
        app, follow_redirects=False, raise_server_exceptions=False
    ) as test_client:
        yield test_client
        app.dependency_overrides.clear()
