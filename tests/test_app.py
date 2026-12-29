from datetime import datetime

import pytest

import app as notes


@pytest.fixture
def client():
    return notes.app.test_client()


def test_health_ok(client, monkeypatch):
    monkeypatch.setattr(notes, "run", lambda *_: [(1,)])
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json()["database"] == "ok"


def test_health_reports_database_failure_without_details(client, monkeypatch):
    def fail(*_):
        raise RuntimeError("login failed for sqladminuser")

    monkeypatch.setattr(notes, "run", fail)
    response = client.get("/health")
    assert response.status_code == 503
    assert "sqladminuser" not in response.get_data(as_text=True)


def test_list_notes(client, monkeypatch):
    row = (1, "hello", datetime(2026, 1, 2, 3, 4, 5))
    monkeypatch.setattr(notes, "run", lambda *_: [row])
    assert client.get("/notes").get_json() == [
        {"id": 1, "body": "hello", "created_at": "2026-01-02T03:04:05"}
    ]


def test_add_note_passes_input_as_a_parameter(client, monkeypatch):
    calls = []

    def fake_run(sql, params=()):
        calls.append((sql, params))
        return [(7, params[0], datetime(2026, 1, 1))]

    monkeypatch.setattr(notes, "run", fake_run)
    text = "'); DROP TABLE dbo.notes; --"
    response = client.post("/notes", json={"body": text})
    assert response.status_code == 201
    assert calls[0][1] == (text,)
    assert text not in calls[0][0]


@pytest.mark.parametrize("payload", [{}, {"body": ""}, {"body": "x" * 501}, {"body": 5}, ["x"]])
def test_add_note_rejects_bad_input(client, payload):
    assert client.post("/notes", json=payload).status_code == 400
