"""Tâche M1 (Maryem) - statistiques de vérification pour le tableau de bord université.

GET /api/university/insights?days=14
  - days        : une entrée par jour (date, total et nombre par verdict)
  - byMethod    : combien de vérifications par QR, par empreinte, par document
  - topDiplomas : les 5 diplômes les plus vérifiés
  - onChain     : diplômes émis / révoqués selon le smart contract (tâche M2),
                  ou null si la blockchain est injoignable
"""
from collections import Counter
from datetime import datetime, time, timedelta, timezone

from fastapi import APIRouter, Depends, Query
from sqlmodel import Session, select

from ..db import get_session
from ..models import Diploma, User, VerificationLog
from ..services.blockchain import ChainError, get_ledger
from .university import _uni, uni_only

router = APIRouter(prefix="/api/university", tags=["university"])

VERDICTS = ("authentic", "tampered", "revoked", "not_found", "issuer_suspended")


def _on_chain(code: str) -> dict | None:
    """Les statistiques SQL restent utiles même si le nœud est arrêté : on ne renvoie pas d'erreur."""
    try:
        return get_ledger().university_stats(code)
    except ChainError:
        return None


@router.get("/insights")
def insights(
    days: int = Query(14, ge=1, le=90),
    user: User = Depends(uni_only),
    session: Session = Depends(get_session),
):
    uni = _uni(user, session)
    diplomas = {d.id: d for d in session.exec(select(Diploma).where(Diploma.university_id == uni.id)).all()}
    today = datetime.now(timezone.utc).date()
    start = today - timedelta(days=days - 1)

    per_day = {start + timedelta(days=i): Counter() for i in range(days)}
    logs = []
    if diplomas:
        # created_at is stored as naive UTC: filter the period in SQL, not in Python
        since = datetime.combine(start, time.min)
        logs = session.exec(
            select(VerificationLog).where(
                VerificationLog.diploma_id.in_(list(diplomas)), VerificationLog.created_at >= since
            )
        ).all()
    logs = [l for l in logs if l.created_at.date() in per_day]  # ignore clock skew past "today"
    for l in logs:
        per_day[l.created_at.date()][l.verdict] += 1

    top = Counter(l.diploma_id for l in logs).most_common(5)
    return {
        "from": start.isoformat(),
        "to": today.isoformat(),
        "total": len(logs),
        "days": [
            {"date": d.isoformat(), "total": sum(c.values()), **{v: c.get(v, 0) for v in VERDICTS}}
            for d, c in per_day.items()
        ],
        "byMethod": dict(Counter(l.method for l in logs)),
        "topDiplomas": [
            {"publicId": diplomas[i].public_id, "student": diplomas[i].student_name, "count": n} for i, n in top
        ],
        "onChain": _on_chain(uni.code),
    }
