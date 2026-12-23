from datetime import timedelta

from conftest import login
from sqlmodel import Session, select

STUDENT = "amine.essid@ensi.certichain.tn"
UNI = "registrar@ensi.certichain.tn"
COMPANY = "talent@novatech.certichain.tn"


def _hash_of(client, email):
    from app.db import engine
    from app.models import Diploma

    with Session(engine) as s:
        return s.exec(select(Diploma).where(Diploma.student_email == email)).first().document_hash


def test_login_and_roles(client):
    assert client.post("/api/auth/login", json={"email": STUDENT, "password": "bad"}).status_code == 401
    h = login(client, STUDENT)
    assert client.get("/api/auth/me", headers=h).json()["role"] == "student"
    assert client.get("/api/university/stats", headers=h).status_code == 403
    assert client.get("/api/student/diplomas").status_code == 401


def test_issue_share_verify_revoke(client):
    uh = login(client, UNI)
    body = {
        "student_name": "Test Student", "student_email": STUDENT, "title": "Certificat Flutter", "level": "Certificat",
        "field": "Mobile", "gpa": 15, "graduation_date": "2026-12-01",
        "courses": [{"name": "Flutter avancé", "grade": 15, "credits": 2}], "projects": [],
    }
    r = client.post("/api/university/diplomas", json=body, headers=uh)
    assert r.status_code == 201, r.text
    dip = r.json()
    assert dip["documentHash"].startswith("0x") and dip["txHash"]

    sh = login(client, STUDENT)
    share = client.post(f"/api/student/diplomas/{dip['id']}/share", json={"days": 3}, headers=sh).json()
    assert share["url"].endswith("/v/" + share["token"]) and share["qrPngBase64"]

    v = client.get(f"/api/verify/share/{share['token']}?lang=en").json()
    assert v["verdict"] == "authentic"
    assert all(c["ok"] for c in v["checks"])
    assert v["chain"]["simulated"] is True

    assert client.post(f"/api/university/diplomas/{dip['id']}/revoke", json={"reason": "Erreur de saisie"}, headers=uh).status_code == 200
    v = client.get(f"/api/verify/share/{share['token']}").json()
    assert v["verdict"] == "revoked"
    assert v["chain"]["revokeReason"] == "Erreur de saisie"

    # the public web page works for phones without the app
    page = client.get(f"/v/{share['token']}")
    assert page.status_code == 200 and "révoqué" in page.text


def test_tampered_database_record_is_detected(client):
    r = client.get(f"/api/verify/hash/{_hash_of(client, 'omar.gharbi@unc.certichain.tn')}").json()
    assert r["verdict"] == "tampered"


def test_revoked_seed_diploma(client):
    r = client.get(f"/api/verify/hash/{_hash_of(client, 'mehdi.jlassi@ists.certichain.tn')}").json()
    assert r["verdict"] == "revoked"


def test_unknown_hash(client):
    assert client.get("/api/verify/hash/" + "ab" * 32).json()["verdict"] == "not_found"
    assert client.get("/api/verify/hash/xyz").status_code == 422


def test_forged_document_shows_the_changed_field(client):
    sh = login(client, "maryem.jawedi@ensi.certichain.tn")
    dip_id = client.get("/api/student/diplomas", headers=sh).json()[0]["id"]
    doc = client.get(f"/api/student/diplomas/{dip_id}/document", headers=sh).json()
    assert client.post("/api/verify/document", json=doc).json()["verdict"] == "authentic"
    doc["degree"]["gpa"] = "19.50"
    r = client.post("/api/verify/document", json=doc).json()
    assert r["verdict"] == "tampered"
    assert r["changes"] == [{"field": "degree.gpa", "official": "16.90", "submitted": "19.50"}]


def test_expired_share_link(client):
    from app.db import engine
    from app.models import ShareLink, utcnow

    sh = login(client, STUDENT)
    dip_id = client.get("/api/student/diplomas", headers=sh).json()[0]["id"]
    token = client.post(f"/api/student/diplomas/{dip_id}/share", json={"days": 1}, headers=sh).json()["token"]
    with Session(engine) as s:
        link = s.exec(select(ShareLink).where(ShareLink.token == token)).first()
        link.expires_at = utcnow() - timedelta(minutes=1)
        s.add(link)
        s.commit()
    assert client.get(f"/api/verify/share/{token}").status_code == 410


def test_ai_summary_rules_fallback(client):
    ch = login(client, COMPANY)
    sh = login(client, "maryem.jawedi@ensi.certichain.tn")
    dip_id = client.get("/api/student/diplomas", headers=sh).json()[0]["id"]
    s = client.get(f"/api/ai/diplomas/{dip_id}/summary?lang=en", headers=ch).json()
    assert s["provider"] == "rules"
    assert s["categories"][0]["key"] == "ai"
    assert "Maryem Jawedi" in s["summary"]


def test_natural_language_search(client):
    ch = login(client, COMPANY)
    q = "Trouver les candidats ayant des compétences en intelligence artificielle et en cybersécurité"
    r = client.post("/api/ai/search", json={"query": q}, headers=ch).json()
    assert [s["key"] for s in r["criteria"]["skills"]] == ["ai", "cybersecurity"]
    names = [x["name"] for x in r["results"]]
    assert set(names[:2]) == {"Maryem Jawedi", "Lina Mansour"}  # the AI profile and the security profile lead
    assert "Omar Gharbi" not in names and "Mehdi Jlassi" not in names  # forged / revoked are never proposed
    assert client.post("/api/ai/search", json={"query": q}, headers=login(client, STUDENT)).status_code == 403


def test_search_filters_year_and_university(client):
    ch = login(client, COMPANY)
    r = client.post("/api/ai/search", json={"query": "Profils blockchain de l'ENSI"}, headers=ch).json()
    assert r["criteria"]["universities"] == ["ENSI"]
    assert {x["name"] for x in r["results"]} == {"Amine Essid"}


def test_chain_down_is_not_reported_as_fake(client, monkeypatch):
    from app.services.blockchain import ChainError, get_ledger

    def down(*_):
        raise ChainError("node unreachable")

    monkeypatch.setattr(get_ledger(), "verify", down)
    r = client.get("/api/verify/hash/0x" + "ab" * 32)
    assert r.status_code == 503 and "injoignable" in r.json()["detail"]


def test_fallback_ledger_does_not_judge_real_chain_diplomas(client):
    from sqlmodel import Session, select

    from app.db import engine
    from app.models import Diploma

    with Session(engine) as s:
        d = s.exec(select(Diploma)).first()
        h, network = d.document_hash, d.chain_network
        d.chain_network = "localhost"  # pretend it was anchored on the real node, now down
        s.add(d)
        s.commit()
    try:
        assert client.get(f"/api/verify/hash/{h}").status_code == 503
    finally:
        with Session(engine) as s:
            d = s.exec(select(Diploma).where(Diploma.document_hash == h)).first()
            d.chain_network = network
            s.add(d)
            s.commit()
