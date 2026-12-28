"""Free LLM layer: Llama through Ollama (local) or any OpenAI-compatible API,
with a deterministic rule-based fallback so the app always answers (even offline).
"""
from __future__ import annotations

import json
import logging
import re
from typing import Any

import httpx

from ..config import settings
from . import skills_taxonomy as tax

log = logging.getLogger("certichain.llm")


class LLMUnavailable(RuntimeError):
    pass


# ---------------------------------------------------------------------------
# Providers
# ---------------------------------------------------------------------------
class OllamaProvider:
    def __init__(self) -> None:
        self.name = f"ollama:{settings.ollama_model}"

    def chat_json(self, system: str, user: str) -> dict:
        try:
            r = httpx.post(
                f"{settings.ollama_url}/api/chat",
                json={
                    "model": settings.ollama_model,
                    "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
                    "stream": False,
                    "format": "json",
                    "options": {"temperature": 0.2},
                },
                timeout=settings.llm_timeout_seconds,
            )
            r.raise_for_status()
            return _parse_json(r.json()["message"]["content"])
        except (httpx.HTTPError, KeyError, ValueError) as exc:
            raise LLMUnavailable(f"Ollama: {exc}") from exc

    def embed(self, texts: list[str]) -> list[list[float]] | None:
        try:
            r = httpx.post(
                f"{settings.ollama_url}/api/embed",
                json={"model": settings.ollama_embed_model, "input": texts},
                timeout=settings.llm_timeout_seconds,
            )
            r.raise_for_status()
            return r.json()["embeddings"]
        except (httpx.HTTPError, KeyError, ValueError):
            return None


class OpenAICompatibleProvider:
    """Groq (free tier, Llama models), OpenRouter, LM Studio, OpenAI... same protocol."""

    def __init__(self) -> None:
        self.name = f"openai-compatible:{settings.openai_model}"

    def chat_json(self, system: str, user: str) -> dict:
        if not settings.openai_api_key and "localhost" not in settings.openai_base_url:
            raise LLMUnavailable("OPENAI_API_KEY is empty")
        try:
            r = httpx.post(
                f"{settings.openai_base_url.rstrip('/')}/chat/completions",
                headers={"Authorization": f"Bearer {settings.openai_api_key}"},
                json={
                    "model": settings.openai_model,
                    "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
                    "temperature": 0.2,
                    "response_format": {"type": "json_object"},
                },
                timeout=settings.llm_timeout_seconds,
            )
            r.raise_for_status()
            return _parse_json(r.json()["choices"][0]["message"]["content"])
        except (httpx.HTTPError, KeyError, IndexError, ValueError) as exc:
            raise LLMUnavailable(f"OpenAI-compatible API: {exc}") from exc

    def embed(self, texts: list[str]) -> list[list[float]] | None:
        return None  # many free endpoints have no embeddings: TF-IDF is used instead


def get_provider():
    p = settings.llm_provider.lower()
    if p == "ollama":
        return OllamaProvider()
    if p in ("openai", "groq", "openai-compatible"):
        return OpenAICompatibleProvider()
    return None  # "rules"


def _parse_json(content: str) -> dict:
    content = content.strip()
    m = re.search(r"\{.*\}", content, re.S)
    if not m:
        raise ValueError("no JSON object in model answer")
    data = json.loads(m.group(0))
    if not isinstance(data, dict):
        raise ValueError("model answer is not a JSON object")
    return data


# ---------------------------------------------------------------------------
# Diploma analysis
# ---------------------------------------------------------------------------
JOB_TITLES = {
    "ai": ("Ingénieur(e) IA / Machine Learning", "AI / Machine Learning engineer"),
    "data": ("Data scientist / Data analyst", "Data scientist / Data analyst"),
    "cybersecurity": ("Analyste en cybersécurité", "Cybersecurity analyst"),
    "blockchain": ("Développeur(se) blockchain", "Blockchain developer"),
    "mobile": ("Développeur(se) mobile", "Mobile developer"),
    "web": ("Développeur(se) full stack", "Full-stack developer"),
    "cloud_devops": ("Ingénieur(e) DevOps / Cloud", "DevOps / Cloud engineer"),
    "networks": ("Ingénieur(e) réseaux et télécoms", "Network & telecom engineer"),
    "software_engineering": ("Ingénieur(e) logiciel", "Software engineer"),
    "databases": ("Administrateur(rice) de bases de données", "Database engineer"),
    "embedded_iot": ("Ingénieur(e) systèmes embarqués / IoT", "Embedded / IoT engineer"),
    "management": ("Chef(fe) de projet", "Project manager"),
    "math_optimization": ("Ingénieur(e) en optimisation", "Optimisation engineer"),
}

LEVELS = {"advanced": ("avancé", "advanced"), "intermediate": ("intermédiaire", "intermediate"), "foundation": ("notions", "foundation")}


def fmt_grade(grade) -> str:
    g = float(grade)
    return str(int(g)) if g.is_integer() else f"{g:g}"


def _level_from_grade(grade: float | None) -> str:
    if grade is None:
        return "intermediate"
    if grade >= 15.5:
        return "advanced"
    if grade >= 12:
        return "intermediate"
    return "foundation"


def rule_based_profile(diploma: Any) -> dict:
    """Grounded skill profile computed only from grades, course names and projects."""
    per_cat: dict[str, list[tuple[float, str]]] = {}
    skills: list[dict] = []
    for c in diploma.courses or []:
        grade = c.get("grade")
        for cat in tax.detect(c["name"]):
            score = (float(grade) / 20.0) if grade is not None else 0.6
            per_cat.setdefault(cat, []).append((score, f"{c['name']} ({fmt_grade(grade)}/20)" if grade is not None else c["name"]))
            skills.append({"name": c["name"], "category": cat, "level": _level_from_grade(grade), "evidence": f"{fmt_grade(grade)}/20" if grade is not None else ""})
    for project in diploma.projects or []:
        for cat in tax.detect(project):
            per_cat.setdefault(cat, []).append((0.75, f"« {project} »"))
    for cat in tax.detect(" ".join([diploma.field or "", diploma.specialization or ""])):
        per_cat.setdefault(cat, []).append((0.72, diploma.specialization or diploma.field))
    categories = []
    for cat, items in per_cat.items():
        best = sorted(items, key=lambda x: -x[0])
        score = sum(s for s, _ in best[:3]) / min(len(best), 3)
        score = min(1.0, score + 0.04 * (len(items) - 1))  # breadth bonus
        categories.append({"key": cat, "score": round(score, 3), "evidence": [e for _, e in best[:3]]})
    categories.sort(key=lambda c: -c["score"])
    return {"categories": categories, "skills": skills}


def _rule_summary(diploma: Any, university: Any, profile: dict, lang: str) -> str:
    cats = profile["categories"]
    top = [tax.label(c["key"], lang) for c in cats[:3]]
    graded = [c for c in diploma.courses or [] if c.get("grade") is not None]
    best = max(graded, key=lambda c: c["grade"]) if graded else None
    year = (diploma.graduation_date or "")[:4]
    first_name = diploma.student_name.split()[0]
    spec = f" ({diploma.specialization})" if diploma.specialization else ""
    if lang == "en":
        parts = [f"{diploma.student_name} holds a {diploma.title}{spec} from {university.name} ({year})"
                 + (f", with distinction “{diploma.mention}”." if diploma.mention else ".")]
        if top:
            parts.append(f"The transcript shows a strong profile in {_join(top, 'and')}.")
        if best:
            parts.append(f"Best result: {best['name']} ({fmt_grade(best['grade'])}/20).")
        if diploma.projects:
            parts.append(f"Hands-on experience through the project “{diploma.projects[0]}”.")
        return " ".join(parts)
    parts = [f"{diploma.student_name} est titulaire du {diploma.title}{spec} délivré par {university.name} en {year}"
             + (f", mention {diploma.mention}." if diploma.mention else ".")]
    if top:
        parts.append(f"Son relevé montre un profil solide en {_join([t.lower() for t in top], 'et')}.")
    if best:
        parts.append(f"Meilleur résultat : {best['name']} ({fmt_grade(best['grade'])}/20).")
    if diploma.projects:
        parts.append(f"{first_name} a une expérience pratique grâce au projet « {diploma.projects[0]} ».")
    return " ".join(parts)


def _join(items: list[str], word: str) -> str:
    if len(items) <= 1:
        return "".join(items)
    return ", ".join(items[:-1]) + f" {word} " + items[-1]


SYSTEM_ANALYSIS = """You are an HR analyst working on VERIFIED academic diplomas.
Use only facts present in the diploma JSON. Never invent courses, grades or experience.
Answer with ONE JSON object and nothing else:
{"summary": "3 to 4 sentences for a recruiter",
 "skills": [{"name": "...", "category": "<one of: %s>", "level": "advanced|intermediate|foundation", "evidence": "course or project that proves it"}],
 "jobTitles": ["2 or 3 suitable job titles"],
 "highlights": ["2 or 3 short strengths"]}
Grades are out of 20 (>=16 excellent, >=14 good, >=12 fair)."""


def analyze_diploma(diploma: Any, university: Any, lang: str = "fr") -> dict:
    lang = "en" if lang == "en" else "fr"
    profile = rule_based_profile(diploma)
    result: dict = {
        "language": lang,
        "categories": [
            {**c, "label": tax.label(c["key"], lang)} for c in profile["categories"]
        ],
    }
    provider = get_provider()
    if provider is not None:
        doc = {
            "university": university.name,
            "title": diploma.title,
            "field": diploma.field,
            "specialization": diploma.specialization,
            "mention": diploma.mention,
            "gpa": diploma.gpa,
            "courses": diploma.courses,
            "projects": diploma.projects,
        }
        user = (
            f"Write everything in {'English' if lang == 'en' else 'French'}.\n"
            f"Diploma of {diploma.student_name}:\n{json.dumps(doc, ensure_ascii=False)}"
        )
        try:
            data = provider.chat_json(SYSTEM_ANALYSIS % ", ".join(tax.TAXONOMY), user)
            skills = []
            for s in (data.get("skills") or [])[:15]:
                if not isinstance(s, dict) or not s.get("name"):
                    continue
                cat = s.get("category") if s.get("category") in tax.TAXONOMY else tax.to_category(str(s["name"]))
                level = s.get("level") if s.get("level") in LEVELS else "intermediate"
                skills.append({"name": str(s["name"]), "category": cat, "level": level, "evidence": str(s.get("evidence", ""))})
            summary = str(data.get("summary", "")).strip()
            if not summary:
                raise LLMUnavailable("empty summary")
            result.update(
                provider=provider.name,
                summary=summary,
                skills=skills or profile["skills"],
                jobTitles=[str(j) for j in (data.get("jobTitles") or [])][:3],
                highlights=[str(h) for h in (data.get("highlights") or [])][:3],
            )
            _decorate_skills(result, lang)
            return result
        except (LLMUnavailable, TypeError, ValueError, AttributeError) as exc:  # down or malformed answer
            log.warning("LLM unavailable, using rule-based analysis: %s", exc)
            result["fallbackReason"] = str(exc)[:200]

    idx = 1 if lang == "en" else 0
    result.update(
        provider="rules",
        summary=_rule_summary(diploma, university, profile, lang),
        skills=profile["skills"],
        jobTitles=[JOB_TITLES[c["key"]][idx] for c in profile["categories"][:3] if c["key"] in JOB_TITLES],
        highlights=[f"{tax.label(c['key'], lang)} : {c['evidence'][0]}" if lang == "fr" else f"{tax.label(c['key'], lang)}: {c['evidence'][0]}"
                    for c in profile["categories"][:3]],
    )
    _decorate_skills(result, lang)
    return result


def _decorate_skills(result: dict, lang: str) -> None:
    idx = 1 if lang == "en" else 0
    for s in result["skills"]:
        s["categoryLabel"] = tax.label(s["category"], lang) if s.get("category") else ""
        s["levelLabel"] = LEVELS.get(s.get("level", ""), ("", ""))[idx]


# ---------------------------------------------------------------------------
# Natural-language query understanding
# ---------------------------------------------------------------------------
SYSTEM_QUERY = """You turn a recruiter's request (French or English) into search criteria.
Answer with ONE JSON object:
{"skills": ["skill names asked for"], "categories": ["subset of: %s"], "universities": ["codes if named: ENSI, UNC, ISTS, ESSTHS"], "minGrade": null or number out of 20, "graduationYear": null or year}"""

MENTION_WORDS = {
    "tres bien": 16, "very good": 16, "excellent": 16, "with honors": 15, "with honours": 15,
    "bien": 14, "good grades": 14, "assez bien": 12,
}

# A university suggested by the LLM is kept only if the query contains its code or one of these words
UNIVERSITY_WORDS = {"ENSI": "manouba", "UNC": "carthage", "ISTS": "sousse", "ESSTHS": "hammam sousse"}


def parse_query(query: str) -> dict:
    norm = tax.strip_accents(query)
    detected = tax.detect(query)
    criteria: dict = {
        "categories": list(detected.keys()),
        "keywords": [k for ks in detected.values() for k in ks],
        "universities": [u for u in UNIVERSITY_WORDS if re.search(rf"\b{u.lower()}\b", norm)],
        "minGrade": None,
        "graduationYear": None,
        "provider": "rules",
    }
    year = re.search(r"\b(20[0-4]\d)\b", norm)
    if year:
        criteria["graduationYear"] = int(year.group(1))
    for word, grade in sorted(MENTION_WORDS.items(), key=lambda kv: -len(kv[0])):
        if re.search(rf"\b(mention )?{word}\b", norm):
            criteria["minGrade"] = grade
            break

    provider = get_provider()
    if provider is not None:
        try:
            data = provider.chat_json(SYSTEM_QUERY % ", ".join(tax.TAXONOMY), query)
            cats = set(criteria["categories"])
            for c in data.get("categories", []) or []:
                if c in tax.TAXONOMY:
                    cats.add(c)
            for s in data.get("skills", []) or []:
                c = tax.to_category(str(s))
                if c:
                    cats.add(c)
                criteria["keywords"].append(str(s).lower())
            criteria["categories"] = sorted(cats, key=lambda c: criteria["categories"].index(c) if c in criteria["categories"] else 99)
            for u in data.get("universities", []) or []:
                code = str(u).upper()
                # small models also list universities nobody asked for, which would hide good candidates
                if UNIVERSITY_WORDS.get(code, "\0") in norm and code not in criteria["universities"]:
                    criteria["universities"].append(code)
            if criteria["minGrade"] is None and isinstance(data.get("minGrade"), (int, float)):
                criteria["minGrade"] = float(data["minGrade"])
            if criteria["graduationYear"] is None and isinstance(data.get("graduationYear"), int):
                criteria["graduationYear"] = data["graduationYear"]
            criteria["provider"] = provider.name
        except (LLMUnavailable, TypeError, ValueError, AttributeError) as exc:  # down or malformed answer
            log.info("Query parsing without LLM: %s", exc)
    return criteria


def embed(texts: list[str]) -> list[list[float]] | None:
    provider = get_provider()
    if provider is None:
        return None
    return provider.embed(texts)


def provider_status() -> dict:
    provider = get_provider()
    if provider is None:
        return {"provider": "rules", "reachable": True}
    if isinstance(provider, OllamaProvider):
        try:
            r = httpx.get(f"{settings.ollama_url}/api/tags", timeout=3)
            models = [m["name"] for m in r.json().get("models", [])]
            return {"provider": provider.name, "reachable": True, "models": models}
        except Exception:
            return {"provider": provider.name, "reachable": False, "fallback": "rules"}
    return {"provider": provider.name, "reachable": bool(settings.openai_api_key), "fallback": "rules"}
