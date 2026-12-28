from types import SimpleNamespace

from app.services import llm


def _diploma():
    return SimpleNamespace(student_name="Lina Mansour", title="Ingénieur", field="Sécurité", specialization="Cybersécurité",
                           mention="Bien", gpa=15.2, graduation_date="2026-07-10",
                           courses=[{"name": "Cryptographie appliquée", "grade": 17}, {"name": "Machine Learning", "grade": 14}],
                           projects=["IDS par machine learning"])


UNI = SimpleNamespace(name="ENSI", code="ENSI")


class FakeProvider:
    name = "fake-llama"

    def __init__(self, answer=None, fail=False):
        self.answer, self.fail = answer, fail

    def chat_json(self, system, user):
        if self.fail:
            raise llm.LLMUnavailable("down")
        return self.answer

    def embed(self, texts):
        return None


def test_llm_answer_is_used_and_normalised(monkeypatch):
    answer = {"summary": "Profil cybersécurité solide.", "skills": [{"name": "Cryptography", "category": "???", "level": "expert"}],
              "jobTitles": ["Analyste SOC"], "highlights": ["Crypto 17/20"]}
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider(answer))
    r = llm.analyze_diploma(_diploma(), UNI, "fr")
    assert r["provider"] == "fake-llama"
    assert r["skills"][0]["category"] == "cybersecurity"  # mapped by the taxonomy
    assert r["skills"][0]["level"] == "intermediate"  # unknown level replaced
    assert r["categories"][0]["key"] == "cybersecurity"  # scores stay grounded in grades


def test_fallback_when_llm_down(monkeypatch):
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider(fail=True))
    r = llm.analyze_diploma(_diploma(), UNI, "en")
    assert r["provider"] == "rules" and "fallbackReason" in r
    assert r["summary"].startswith("Lina Mansour holds")


def test_query_understanding_without_llm(monkeypatch):
    monkeypatch.setattr(llm, "get_provider", lambda: None)
    c = llm.parse_query("Data scientists de l'ENSI diplômés en 2026 avec mention très bien")
    assert c["categories"] == ["data"] and c["universities"] == ["ENSI"]
    assert c["graduationYear"] == 2026 and c["minGrade"] == 16


def test_query_understanding_with_llm(monkeypatch):
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider({"skills": ["pentest", "deep learning"], "categories": []}))
    c = llm.parse_query("quelqu'un pour sécuriser nos modèles")
    assert set(c["categories"]) == {"cybersecurity", "ai"}


def test_llm_cannot_invent_a_university_filter(monkeypatch):
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider({"skills": [], "universities": ["ENSI", "UNC", "MIT", None]}))
    assert llm.parse_query("master en business intelligence")["universities"] == []
    assert llm.parse_query("data analyst de l'université de Carthage")["universities"] == ["UNC"]
    assert llm.parse_query("data analyst de l'ENSI")["universities"] == ["ENSI"]


def test_malformed_llm_answer_falls_back_to_rules(monkeypatch):
    # small local models sometimes answer null for a list: that must not become a 500
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider({"summary": "ok", "skills": None, "jobTitles": None}))
    r = llm.analyze_diploma(_diploma(), UNI, "fr")
    assert r["summary"] == "ok" and r["jobTitles"] == []
    monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider(["not", "a", "dict"]))
    assert llm.analyze_diploma(_diploma(), UNI, "fr")["provider"] == "rules"


def test_fallback_summary_is_not_cached(client, monkeypatch):  # client seeds the DB
    """A timeout must not become the diploma's permanent summary."""
    from sqlmodel import Session, select

    from app.db import engine
    from app.models import Diploma
    from app.routers.ai import _summary

    with Session(engine) as s:
        d = s.exec(select(Diploma)).first()
        d.ai_analysis = None
        monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider(fail=True))
        assert _summary(s, d, "en", refresh=False)["provider"] == "rules"
        assert not (d.ai_analysis or {}).get("en")
        monkeypatch.setattr(llm, "get_provider", lambda: FakeProvider({"summary": "ok", "skills": []}))
        assert _summary(s, d, "en", refresh=False)["provider"] == "fake-llama"
        assert s.get(Diploma, d.id).ai_analysis["en"]["summary"] == "ok"
