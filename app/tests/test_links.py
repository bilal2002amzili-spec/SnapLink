from concurrent.futures import ThreadPoolExecutor

import pytest

from snaplink import main


def create(client, url="https://example.com/page?q=1"):
    response = client.post("/links", json={"url": url})
    assert response.status_code == 201
    return response.json()


def clicks(client, code):
    return client.get(f"/links/{code}/stats").json()["clicks"]


@pytest.mark.parametrize("url", ["http://example.com/", "https://example.com/a?b=c#d"])
def test_create_link(client, url):
    link = create(client, url)
    assert len(link["code"]) == 8
    assert link["short_url"] == f"https://snap.test/{link['code']}"
    assert link["url"] == url


@pytest.mark.parametrize(
    "url",
    [
        "javascript:alert(1)",
        "ftp://example.com/file",
        "file:///etc/passwd",
        "data:text/html,test",
        "example.com",
        "",
    ],
)
def test_reject_other_urls(client, url):
    assert client.post("/links", json={"url": url}).status_code == 422


def test_redirect_counts_clicks(client):
    link = create(client)
    for _ in range(3):
        response = client.get(f"/{link['code']}")
        assert response.status_code == 302
        assert response.headers["location"] == "https://example.com/page?q=1"
        assert response.headers["cache-control"] == "no-store"
    assert clicks(client, link["code"]) == 3


def test_concurrent_clicks_are_all_counted(client):
    code = create(client)["code"]
    with ThreadPoolExecutor(10) as pool:
        statuses = list(
            pool.map(lambda _: client.get(f"/{code}").status_code, range(50))
        )
    assert statuses == [302] * 50
    assert clicks(client, code) == 50


def test_stats(client):
    link = create(client)
    response = client.get(f"/links/{link['code']}/stats")
    assert response.status_code == 200
    stats = response.json()
    assert stats.pop("created_at")
    assert stats == {"code": link["code"], "url": link["url"], "clicks": 0}


@pytest.mark.parametrize("code", ["AAAAAAAA", "court", "favicon.ico", "%00"])
def test_unknown_code(client, code):
    assert client.get(f"/{code}").status_code == 404
    assert client.get(f"/links/{code}/stats").status_code == 404


def test_code_collision_is_retried(client, monkeypatch):
    codes = iter(["AAAAAAAA", "AAAAAAAA", "BBBBBBBB"])
    monkeypatch.setattr(main, "generate_code", lambda: next(codes))
    assert create(client)["code"] == "AAAAAAAA"
    assert create(client)["code"] == "BBBBBBBB"


def test_too_many_collisions(client, monkeypatch):
    monkeypatch.setattr(main, "generate_code", lambda: "AAAAAAAA")
    create(client)
    response = client.post("/links", json={"url": "https://example.com"})
    assert response.status_code == 503
