import pytest
from flask.testing import FlaskClient

from app import create_app
from app.config import Config


class TestConfig(Config):
    TESTING = True
    SQLALCHEMY_DATABASE_URI = "sqlite:///:memory:"


@pytest.fixture
def client() -> FlaskClient:
    flask_app = create_app(TestConfig)
    return flask_app.test_client()


def test_health_and_ready(client: FlaskClient) -> None:
    assert client.get("/health").status_code == 200
    ready_res = client.get("/ready")
    assert ready_res.status_code == 200
    assert ready_res.get_json()["database"] == "connected"


def test_tasks_crud(client: FlaskClient) -> None:
    create_res = client.post(
        "/api/tasks",
        json={"title": "Verify kind deployment"}
    )
    assert create_res.status_code == 201
    assert create_res.get_json()["title"] == "Verify kind deployment"

    list_res = client.get("/api/tasks")
    assert list_res.status_code == 200
    assert len(list_res.get_json()) == 1


def test_simulate_endpoints(client: FlaskClient) -> None:
    res = client.get("/api/simulate?delay_ms=1&error_rate=0")
    assert res.status_code == 200
    assert res.get_json()["status"] == "ok"
