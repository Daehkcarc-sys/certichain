from conftest import login

UNI = "registrar@ensi.certichain.tn"


def test_insights_counts_new_verifications(client):
    h = login(client, UNI)
    before = client.get("/api/university/insights?days=7", headers=h).json()
    assert len(before["days"]) == 7

    # a public verification by fingerprint is logged for ENSI
    d = client.get("/api/university/diplomas", headers=h).json()[0]
    client.get(f"/api/verify/hash/{d['documentHash']}")

    after = client.get("/api/university/insights?days=7", headers=h).json()
    assert after["total"] == before["total"] + 1
    assert after["days"][-1]["authentic"] >= 1
    assert after["byMethod"].get("hash", 0) >= 1
    assert after["topDiplomas"][0]["count"] >= 1


def test_insights_rejects_bad_input_and_other_roles(client):
    assert client.get("/api/university/insights?days=0", headers=login(client, UNI)).status_code == 422
    student = login(client, "amine.essid@ensi.certichain.tn")
    assert client.get("/api/university/insights", headers=student).status_code == 403


def test_insights_on_chain_counters_follow_the_ledger(client):
    h = login(client, UNI)
    before = client.get("/api/university/insights", headers=h).json()["onChain"]
    assert before["active"] is True

    d = client.post("/api/university/diplomas", headers=h, json={
        "student_name": "Test Compteur", "student_email": "compteur@ensi.certichain.tn", "title": "Certificat test",
        "field": "Informatique", "gpa": 12, "graduation_date": "2026-07-10",
    }).json()
    issued = client.get("/api/university/insights", headers=h).json()["onChain"]
    assert issued["issued"] == before["issued"] + 1 and issued["revoked"] == before["revoked"]

    client.post(f"/api/university/diplomas/{d['id']}/revoke", headers=h, json={"reason": "test"})
    revoked = client.get("/api/university/insights", headers=h).json()["onChain"]
    assert revoked["issued"] == issued["issued"] and revoked["revoked"] == before["revoked"] + 1


def test_insights_still_answers_when_the_chain_is_down(client, monkeypatch):
    from app.routers import insights
    from app.services.blockchain import ChainError

    def down():
        raise ChainError("node down")

    monkeypatch.setattr(insights, "get_ledger", down)
    r = client.get("/api/university/insights", headers=login(client, UNI))
    assert r.status_code == 200 and r.json()["onChain"] is None and len(r.json()["days"]) == 14
