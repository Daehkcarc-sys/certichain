"""Core verification logic shared by the API and the public web page."""
from __future__ import annotations

from datetime import datetime, timezone

from fastapi import HTTPException
from sqlmodel import Session, select

from ..config import settings
from ..models import Diploma, University, VerificationLog
from .blockchain import ChainError, get_ledger
from .hashing import build_document, fingerprint

LABELS = {
    "document_integrity": ("Intégrité du document", "Document integrity"),
    "on_chain": ("Empreinte trouvée sur la blockchain", "Fingerprint found on the blockchain"),
    "issuer_accredited": ("Université accréditée", "Accredited university"),
    "not_revoked": ("Diplôme non révoqué", "Diploma not revoked"),
}

VERDICT_TEXT = {
    "authentic": ("Diplôme authentique", "Authentic diploma"),
    "revoked": ("Diplôme révoqué par l'université", "Diploma revoked by the university"),
    "tampered": ("Document falsifié : il ne correspond pas à l'original", "Forged document: it does not match the original"),
    "not_found": ("Aucun diplôme correspondant sur la blockchain", "No matching diploma on the blockchain"),
    "issuer_suspended": ("Université suspendue", "University suspended"),
}


def _check(key: str, ok: bool, lang: str, detail: str = "") -> dict:
    return {"key": key, "ok": ok, "label": LABELS[key][1 if lang == "en" else 0], "detail": detail}


def public_diploma(d: Diploma, u: University) -> dict:
    return {
        "id": d.id,
        "publicId": d.public_id,
        "studentName": d.student_name,
        "title": d.title,
        "level": d.level,
        "field": d.field,
        "specialization": d.specialization,
        "mention": d.mention,
        "gpa": d.gpa,
        "graduationDate": d.graduation_date,
        "issuedAt": d.issued_at,
        "courses": d.courses,
        "projects": d.projects,
        "university": {"code": u.code, "name": u.name, "city": u.city, "color": u.logo_color},
        "documentHash": d.document_hash,
        "txHash": d.tx_hash,
        "blockNumber": d.block_number,
        "network": d.chain_network,
        "revoked": d.revoked,
    }


def _diff(official: dict, submitted: dict, prefix: str = "") -> list[dict]:
    changes = []
    for key in sorted(set(official) | set(submitted)):
        a, b = official.get(key), submitted.get(key)
        path = f"{prefix}{key}"
        if isinstance(a, dict) and isinstance(b, dict):
            changes += _diff(a, b, path + ".")
        elif a != b:
            changes.append({"field": path, "official": a, "submitted": b})
    return changes


def _chain_unreachable(lang: str) -> HTTPException:
    """The node is down: we cannot tell authentic from fake, so say so instead of answering "not found"."""
    return HTTPException(
        503,
        "Blockchain injoignable : vérification impossible pour le moment." if lang == "fr"
        else "Blockchain unreachable: the diploma cannot be checked right now.",
    )


def verify_document_hash(
    session: Session,
    doc_hash: str,
    lang: str = "fr",
    method: str = "hash",
    diploma: Diploma | None = None,
    submitted_document: dict | None = None,
    verifier: str = "",
) -> dict:
    idx = 1 if lang == "en" else 0
    ledger = get_ledger()
    checks: list[dict] = []
    if diploma is None:
        diploma = session.exec(select(Diploma).where(Diploma.document_hash == doc_hash)).first()
    university = session.get(University, diploma.university_id) if diploma else None
    changes: list[dict] = []

    # 1) integrity: does the document still produce the fingerprint that was anchored?
    if diploma is not None and university is not None:
        official_doc = build_document(diploma, university)
        official_hash = fingerprint(official_doc)
        if submitted_document is not None:
            changes = _diff(official_doc, submitted_document) if doc_hash != diploma.document_hash else []
            integrity_ok = doc_hash == diploma.document_hash
        else:
            integrity_ok = official_hash == diploma.document_hash
            doc_hash = diploma.document_hash if integrity_ok else official_hash
        checks.append(_check("document_integrity", integrity_ok, lang, doc_hash))
    else:
        integrity_ok = True

    # 2) blockchain lookup (free read call)
    # In auto mode a dead node silently switches to the (empty) simulated ledger: a diploma anchored
    # on a real network must not be judged there.
    if diploma is not None and ledger.network == "simulated" and diploma.chain_network not in ("", "simulated"):
        raise _chain_unreachable(lang)
    try:
        record = ledger.verify(diploma.document_hash if (diploma and not integrity_ok) else doc_hash)
    except ChainError as exc:
        raise _chain_unreachable(lang) from exc

    if integrity_ok:
        checks.append(_check("on_chain", record.exists, lang))
    else:
        checks.append(_check("on_chain", False, lang, "empreinte absente de la blockchain" if lang == "fr" else "this fingerprint is not on the blockchain"))
    if record.exists:
        checks.append(_check("issuer_accredited", record.issuer_active, lang, record.university_name))
        checks.append(_check("not_revoked", not record.revoked, lang, record.revoke_reason))

    if not integrity_ok:
        verdict = "tampered"
    elif not record.exists:
        verdict = "not_found"
    elif record.revoked:
        verdict = "revoked"
    elif not record.issuer_active:
        verdict = "issuer_suspended"
    else:
        verdict = "authentic"

    explorer = ""
    if diploma and diploma.tx_hash and settings.explorer_tx_url:
        explorer = settings.explorer_tx_url + diploma.tx_hash

    result = {
        "verdict": verdict,
        "verdictText": VERDICT_TEXT[verdict][idx],
        "checks": checks,
        "documentHash": doc_hash,
        "changes": changes,
        "diploma": public_diploma(diploma, university) if (diploma and university and verdict != "not_found") else None,
        "chain": {
            "network": ledger.network,
            "simulated": ledger.simulated,
            "exists": bool(record and record.exists),
            "issuer": record.issuer if record else "",
            "universityName": record.university_name if record else "",
            "issuedAt": record.issued_at if record else 0,
            "revokeReason": record.revoke_reason if record else "",
            "txHash": diploma.tx_hash if diploma else "",
            "blockNumber": diploma.block_number if diploma else 0,
            "explorerUrl": explorer,
        },
        "verifiedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }
    session.add(
        VerificationLog(
            diploma_id=diploma.id if diploma else None,
            document_hash=doc_hash,
            verdict=verdict,
            method=method,
            verifier=verifier,
        )
    )
    session.commit()
    return result
