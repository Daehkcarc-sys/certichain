"""Natural-language candidate search over VERIFIED diplomas only.

Pipeline:
1. understand the request  -> skill categories, university, year, minimum grade (LLM or rules)
2. keep candidates whose diploma is on the blockchain and not revoked
3. score = 75 % skill coverage (grounded in grades) + 25 % text similarity
   (Ollama embeddings when available, otherwise TF-IDF cosine)
4. explain each match with the courses that prove it
"""
from __future__ import annotations

import math
import re
from collections import Counter

from . import llm
from . import skills_taxonomy as tax

STOPWORDS = set(
    """le la les un une des de du et en a au aux pour par sur avec dans ou ayant ont des candidats candidat
    trouver cherche recherche profil profils competences competence etudiant etudiants qui sont
    the a an and or of in on for with to find looking candidates candidate skills skill who has have
    students student profile profiles show me""".split()
)


def _tokens(text: str) -> list[str]:
    return [t for t in re.findall(r"[a-z0-9+#]+", tax.strip_accents(text)) if len(t) > 1 and t not in STOPWORDS]


def _tfidf_cosine(query: str, docs: list[str]) -> list[float]:
    tokenized = [_tokens(d) for d in docs]
    q_tokens = _tokens(query)
    n = len(docs) + 1
    df: Counter = Counter()
    for toks in tokenized + [q_tokens]:
        df.update(set(toks))
    idf = {t: math.log((n + 1) / (c + 1)) + 1 for t, c in df.items()}

    def vec(toks: list[str]) -> dict[str, float]:
        tf = Counter(toks)
        return {t: (1 + math.log(c)) * idf[t] for t, c in tf.items()}

    qv = vec(q_tokens)
    qn = math.sqrt(sum(v * v for v in qv.values())) or 1.0
    out = []
    for toks in tokenized:
        dv = vec(toks)
        dn = math.sqrt(sum(v * v for v in dv.values())) or 1.0
        out.append(sum(qv.get(t, 0) * w for t, w in dv.items()) / (qn * dn))
    return out


def _cosine(a: list[float], b: list[float]) -> float:
    dot = sum(x * y for x, y in zip(a, b))
    na = math.sqrt(sum(x * x for x in a)) or 1.0
    nb = math.sqrt(sum(y * y for y in b)) or 1.0
    return dot / (na * nb)


def candidate_text(diplomas: list) -> str:
    parts = []
    for d in diplomas:
        parts += [d.title, d.field, d.specialization or "", " ".join(d.projects or [])]
        parts += [c["name"] for c in d.courses or []]
    return " ".join(parts)


def rank(query: str, candidates: list[dict], lang: str = "fr", limit: int = 10) -> dict:
    """candidates: [{"user": User, "diplomas": [Diploma], "university": {...}}]"""
    criteria = llm.parse_query(query)
    wanted = criteria["categories"]
    expanded_query = query + " " + " ".join(criteria["keywords"]) + " " + " ".join(
        tax.label(c, "fr") + " " + tax.label(c, "en") for c in wanted
    )

    # filters
    pool = []
    for cand in candidates:
        ds = cand["diplomas"]
        if criteria["universities"]:
            ds = [d for d in ds if cand["universities"][d.id] in criteria["universities"]]
        if criteria["graduationYear"]:
            ds = [d for d in ds if (d.graduation_date or "").startswith(str(criteria["graduationYear"]))]
        if criteria["minGrade"]:
            ds = [d for d in ds if (d.gpa or 0) >= criteria["minGrade"]]
        if ds:
            pool.append({**cand, "diplomas": ds})
    if not pool:
        return {"criteria": _public_criteria(criteria, lang), "results": [], "similarity": "none"}

    texts = [candidate_text(c["diplomas"]) for c in pool]
    sims = None
    method = "tfidf"
    vectors = llm.embed([expanded_query] + texts) if llm.get_provider() is not None else None
    if vectors and len(vectors) == len(texts) + 1:
        sims = [max(0.0, _cosine(vectors[0], v)) for v in vectors[1:]]
        method = "embeddings"
    if sims is None:
        sims = _tfidf_cosine(expanded_query, texts)
    top_sim = max(sims) or 1.0

    results = []
    for cand, sim in zip(pool, sims):
        merged: dict[str, dict] = {}
        for d in cand["diplomas"]:
            for c in llm.rule_based_profile(d)["categories"]:
                if c["key"] not in merged or c["score"] > merged[c["key"]]["score"]:
                    merged[c["key"]] = c
        norm_sim = sim / top_sim
        if wanted:
            matched = [merged[k] for k in wanted if k in merged]
            if not matched:
                continue
            coverage = sum(m["score"] for m in matched) / len(wanted)
            score = 0.75 * coverage + 0.25 * norm_sim
        else:
            matched = sorted(merged.values(), key=lambda c: -c["score"])[:3]
            if sim <= 0:
                continue
            score = norm_sim
        best = max(cand["diplomas"], key=lambda d: d.gpa or 0)
        explanation = _explain(matched, wanted, lang)
        results.append(
            {
                "studentId": cand["user"].id,
                "name": cand["user"].full_name,
                "email": cand["user"].email,
                "headline": cand["user"].headline,
                "city": cand["user"].city,
                "score": round(score * 100),
                "matchedCount": len([m for m in matched if m["key"] in wanted]) if wanted else 0,
                "wantedCount": len(wanted),
                "matched": [
                    {"key": m["key"], "label": tax.label(m["key"], lang), "score": round(m["score"] * 100), "evidence": m["evidence"]}
                    for m in matched
                ],
                "explanation": explanation,
                "diploma": {
                    "id": best.id,
                    "publicId": best.public_id,
                    "title": best.title,
                    "university": cand["universityNames"][best.id],
                    "graduationDate": best.graduation_date,
                    "mention": best.mention,
                    "gpa": best.gpa,
                },
                "verified": True,
            }
        )
    results.sort(key=lambda r: (-r["score"], r["name"]))
    return {"criteria": _public_criteria(criteria, lang), "results": results[:limit], "similarity": method}


def _explain(matched: list[dict], wanted: list[str], lang: str) -> str:
    if not matched:
        return ""
    bits = [f"{tax.label(m['key'], lang)} ({m['evidence'][0]})" for m in matched]
    if wanted:
        n = len([m for m in matched if m["key"] in wanted])
        if lang == "en":
            return f"Matches {n}/{len(wanted)} requested skills: " + "; ".join(bits)
        return f"Correspond à {n}/{len(wanted)} compétences demandées : " + " ; ".join(bits)
    return ("Related profile: " if lang == "en" else "Profil proche : ") + "; ".join(bits)


def _public_criteria(c: dict, lang: str) -> dict:
    return {
        "skills": [{"key": k, "label": tax.label(k, lang)} for k in c["categories"]],
        "universities": c["universities"],
        "minGrade": c["minGrade"],
        "graduationYear": c["graduationYear"],
        "understoodBy": c["provider"],
    }
