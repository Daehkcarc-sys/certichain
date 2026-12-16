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
