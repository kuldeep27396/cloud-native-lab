from tests.conftest import client


def test_healthz():
    assert client.get("/healthz").status_code == 200


def test_readyz_with_sqlite():
    assert client.get("/readyz").status_code == 200


def test_version_fields():
    data = client.get("/version").json()
    assert {"app", "version", "commit", "hostname"} <= data.keys()


def test_incident_crud():
    r = client.post("/incidents", json={"title": "db latency", "severity": "sev2"})
    assert r.status_code == 201
    inc = r.json()
    assert inc["status"] == "open"

    assert client.get(f"/incidents/{inc['id']}").json()["title"] == "db latency"

    r = client.patch(f"/incidents/{inc['id']}", json={"status": "mitigated"})
    assert r.json()["status"] == "mitigated"

    listed = client.get("/incidents").json()
    assert any(i["id"] == inc["id"] for i in listed)


def test_incident_validation():
    assert client.post("/incidents", json={"title": "", "severity": "sev9"}).status_code == 422


def test_missing_incident_404():
    assert client.get("/incidents/9999").status_code == 404


def test_metrics_exposed():
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert "incidents_created_total" in body


def test_summary_without_inference_is_503():
    r = client.post("/incidents", json={"title": "needs summary"})
    inc = r.json()
    s = client.post(f"/incidents/{inc['id']}/summary")
    assert s.status_code == 503
