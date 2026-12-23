from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlmodel import Session, select

from ..db import get_session
from ..models import Diploma, University, User
from ..security import current_user, require_role
from ..services import llm, search
from ..services.blockchain import ChainError, get_ledger
from ..services.hashing import build_document, fingerprint
from .verify import resolve_share

router = APIRouter(prefix="/api/ai", tags=["AI"])


class SearchIn(BaseModel):
    query: str = Field(min_length=3, max_length=300)
    lang: str = "fr"
    limit: int = Field(default=10, ge=1, le=50)


def _summary(session: Session, d: Diploma, lang: str, refresh: bool) -> dict:
    cache = d.ai_analysis or {}
    if not refresh and lang in cache:
        return cache[lang]
    uni = session.get(University, d.university_id)
    analysis = llm.analyze_diploma(d, uni, lang)
    if analysis.get("fallbackReason"):  # LLM down or timed out: answer, but retry the LLM next time
        return analysis
    d.ai_analysis = {**cache, lang: analysis}  # new dict so SQLAlchemy sees the change
    session.add(d)
    session.commit()
    return analysis


@router.get("/diplomas/{diploma_id}/summary")
def diploma_summary(
    diploma_id: int,
    lang: str = "fr",
    refresh: bool = False,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
):
    d = session.get(Diploma, diploma_id)
    if d is None:
        raise HTTPException(404, "Diploma not found")
    allowed = (
        (user.role == "student" and (d.student_id == user.id or d.student_email == user.email))
        or (user.role == "university" and d.university_id == user.university_id)
        or (user.role == "company" and _student_visible(session, d))
    )
    if not allowed:
        raise HTTPException(403, "Not allowed")
    return _summary(session, d, lang, refresh)


@router.get("/share/{token}/summary")
def shared_summary(token: str, lang: str = "fr", session: Session = Depends(get_session)):
    """A company that scanned a QR code can read the AI summary of that diploma."""
    _, d = resolve_share(session, token)
    return _summary(session, d, lang, False)


@router.post("/search")
def candidate_search(body: SearchIn, user: User = Depends(require_role("company", "university")), session: Session = Depends(get_session)):
    students = session.exec(select(User).where(User.role == "student", User.open_to_work == True)).all()  # noqa: E712
    unis = {u.id: u for u in session.exec(select(University)).all()}
    ledger = get_ledger()
    candidates = []
    for s in students:
        ds = session.exec(select(Diploma).where(Diploma.student_id == s.id, Diploma.revoked == False)).all()  # noqa: E712
        verified = []
        for d in ds:
            try:
                rec = ledger.verify(d.document_hash)
            except ChainError:
                continue
            intact = fingerprint(build_document(d, unis[d.university_id])) == d.document_hash
            if intact and rec.exists and not rec.revoked and rec.issuer_active:
                verified.append(d)  # only skills backed by the blockchain are searchable
        if verified:
            candidates.append(
                {
                    "user": s,
                    "diplomas": verified,
                    "universities": {d.id: unis[d.university_id].code for d in verified},
                    "universityNames": {d.id: unis[d.university_id].name for d in verified},
                }
            )
    out = search.rank(body.query, candidates, body.lang, body.limit)
    out["query"] = body.query
    out["searchedProfiles"] = len(candidates)
    return out


@router.get("/examples")
def examples(lang: str = "fr"):
    if lang == "en":
        return [
            "Find candidates with skills in artificial intelligence and cybersecurity",
            "Mobile developers who know Flutter, graduated in 2027",
            "Blockchain and web profiles from ENSI",
            "Data science graduates with very good grades",
        ]
    return [
        "Trouver les candidats ayant des compétences en intelligence artificielle et en cybersécurité",
        "Développeurs mobiles Flutter diplômés en 2027",
        "Profils blockchain et développement web de l'ENSI",
        "Diplômés en science des données avec mention très bien",
    ]


def _student_visible(session: Session, d: Diploma) -> bool:
    if d.student_id is None:
        return False
    s = session.get(User, d.student_id)
    return bool(s and s.open_to_work)
