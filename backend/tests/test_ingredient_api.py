import json

import httpx
import mongomock
import pytest
from fastapi.testclient import TestClient

import ingredient_api
from account_api import app, database
from ingredient_api import DISCLAIMER


@pytest.fixture
def api_scanner(monkeypatch):
    db = mongomock.MongoClient(tz_aware=True).scanner_test
    app.dependency_overrides[database] = lambda: db
    monkeypatch.setenv("GROQ_API_KEY", "groq-test-key")
    monkeypatch.setenv("GEMINI_API_KEY", "gemini-test-key")
    monkeypatch.delenv("GROQ_MODEL", raising=False)
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    client = TestClient(app)
    try:
        token = client.post("/auth/guest", json={"key": "a" * 43}).json()["access_token"]
        yield client, {"Authorization": f"Bearer {token}"}, db
    finally:
        client.close()
        app.dependency_overrides.clear()


@pytest.fixture
def provider_transport(monkeypatch):
    requests = []
    responses = iter(())
    client_class = httpx.Client

    def send(request):
        requests.append(request)
        reply = next(responses)
        if isinstance(reply, Exception):
            raise reply
        return reply

    def install(*replies):
        nonlocal responses
        responses = iter(replies)
        monkeypatch.setattr(ingredient_api.httpx, "Client",
                            lambda: client_class(transport=httpx.MockTransport(send)))
        return requests

    return install


def groq_result(names):
    return httpx.Response(200, json={
        "choices": [{"finish_reason": "stop",
                     "message": {"role": "assistant", "content": json.dumps({"names": names})}}],
    })


def gemini_result(indices=(0,)):
    return httpx.Response(200, json={"candidates": [{
        "finishReason": "STOP",
        "content": {"parts": [{"text": json.dumps({
            "items": [{"index": index, "category": "whole_food", "note": "Listed grain ingredient."}
                      for index in indices],
            "summary": "The label lists oats.",
            "limitations": ["Amounts are unknown."],
        })}]},
    }]})


def scan(client, headers, text="Ingredients: oats"):
    return client.post("/extract_ingredients", headers=headers, json={"text": text})


def test_two_stage_guest_review_sends_only_extracted_names_to_gemini(api_scanner, provider_transport):
    client, headers, db = api_scanner
    requests = provider_transport(groq_result(["oats"]), gemini_result())

    result = scan(client, headers, "Brand text. Ingredients: oats")

    assert result.status_code == 200, result.text
    assert result.json() == {
        "ingredients": [{"name": "oats", "category": "whole_food", "note": "Listed grain ingredient."}],
        "summary": "The label lists oats.",
        "limitations": ["Amounts are unknown."],
        "source": "groq_gemini",
        "disclaimer": DISCLAIMER,
    }
    groq, gemini = requests
    groq_body, gemini_body = json.loads(groq.content), json.loads(gemini.content)
    assert groq.url == "https://api.groq.com/openai/v1/chat/completions"
    assert groq.headers["Authorization"] == "Bearer groq-test-key"
    assert groq_body["model"] == "qwen/qwen3.8-27b"
    assert groq_body["messages"][1] == {"role": "user", "content": "Brand text. Ingredients: oats"}
    assert groq_body["response_format"]["type"] == "json_schema"
    assert groq_body["response_format"]["json_schema"]["strict"] is True
    assert gemini.url == (
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-lite:generateContent"
    )
    assert gemini.headers["x-goog-api-key"] == "gemini-test-key"
    assert "Authorization" not in gemini.headers
    assert json.loads(gemini_body["contents"][0]["parts"][0]["text"]) == [{"index": 0, "name": "oats"}]
    assert gemini_body["generationConfig"]["responseMimeType"] == "application/json"
    assert "dailyLogs" not in db.users.find_one()


def test_groq_schema_rejection_retries_with_json_object(api_scanner, provider_transport):
    client, headers, _ = api_scanner
    requests = provider_transport(httpx.Response(400), groq_result(["oats"]), gemini_result())

    assert scan(client, headers).status_code == 200
    assert json.loads(requests[1].content)["response_format"] == {"type": "json_object"}


@pytest.mark.parametrize("key", ["GROQ_API_KEY", "GEMINI_API_KEY"])
def test_auth_validation_and_both_required_keys(api_scanner, monkeypatch, key):
    client, headers, _ = api_scanner
    assert scan(client, {}).status_code == 401
    for text in ("", "   ", "x" * 20001):
        assert scan(client, headers, text).status_code == 422
    status = client.get("/food/status").json()
    assert status["version"] == 2
    assert status["analysis_configured"] is True
    assert status["providers_configured"] == {"groq": True, "gemini": True}
    monkeypatch.delenv(key)
    assert client.get("/food/status").json()["analysis_configured"] is False
    assert scan(client, headers).status_code == 503
    assert client.get("/health").status_code == 200


@pytest.mark.parametrize(
    "names, expected_status",
    [([], 422), (["added sugar"], 503), (["oat"], 503), (["salt", "oats"], 503)],
)
def test_unreadable_or_ungrounded_extraction_stops_before_gemini(
    api_scanner, provider_transport, names, expected_status,
):
    client, headers, _ = api_scanner
    requests = provider_transport(groq_result(names))
    assert scan(client, headers, "Ingredients: oats, salt").status_code == expected_status
    assert len(requests) == 1


@pytest.mark.parametrize("indices", [(), (1,), (0, 0)])
def test_gemini_cannot_omit_or_add_ingredients(api_scanner, provider_transport, indices):
    client, headers, _ = api_scanner
    provider_transport(groq_result(["oats"]), gemini_result(indices))
    result = scan(client, headers)
    assert result.status_code == 503
    assert result.headers["X-FemWise-AI-Stage"] == "gemini"


@pytest.mark.parametrize("failure", [httpx.ReadTimeout("Timed out"), httpx.Response(503)])
def test_gemini_retries_transient_failure_without_repeating_groq(api_scanner, provider_transport, failure):
    client, headers, _ = api_scanner
    requests = provider_transport(groq_result(["oats"]), failure, gemini_result())
    assert scan(client, headers).status_code == 200
    assert [request.url.host for request in requests] == [
        "api.groq.com", "generativelanguage.googleapis.com", "generativelanguage.googleapis.com",
    ]
    assert requests[1].content == requests[2].content


def test_gemini_stops_after_one_retry(api_scanner, provider_transport):
    client, headers, _ = api_scanner
    requests = provider_transport(groq_result(["oats"]), httpx.Response(503), httpx.Response(503))
    result = scan(client, headers)
    assert result.status_code == 503
    assert result.headers["X-FemWise-AI-Stage"] == "gemini"
    assert len(requests) == 3


@pytest.mark.parametrize("stage, status, reason", [
    ("groq", 401, "ai_key_rejected"), ("gemini", 429, "ai_rate_limited")
])
def test_provider_errors_hide_credentials_and_label(api_scanner, provider_transport, stage, status, reason):
    client, headers, _ = api_scanner
    failure = httpx.Response(status, text="private label groq-test-key gemini-test-key")
    previous = [groq_result(["oats"])] if stage == "gemini" else []
    provider_transport(*previous, failure)
    result = scan(client, headers, "private label. Ingredients: oats")
    assert result.status_code == 503
    assert result.headers["X-FemWise-Error"] == reason
    assert result.headers["X-FemWise-AI-Stage"] == stage
    assert "test-key" not in result.text and "private label" not in result.text


def test_scans_share_mongodb_rate_limit(api_scanner, provider_transport, monkeypatch):
    client, headers, _ = api_scanner
    monkeypatch.setenv("AUTH_RATE_LIMIT", "2")
    requests = provider_transport(groq_result(["oats"]), gemini_result(),
                                  groq_result(["oats"]), gemini_result())
    assert scan(client, headers).status_code == 200
    assert scan(client, headers).status_code == 200
    assert scan(client, headers).status_code == 429
    assert len(requests) == 4
