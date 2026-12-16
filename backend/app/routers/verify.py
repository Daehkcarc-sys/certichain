from fastapi import APIRouter, Body, Depends, HTTPException, Query
from fastapi.responses import Response
from sqlmodel import Session, select

from ..db import get_session
from ..models import Diploma, ShareLink, utcnow
from ..services.hashing import fingerprint, normalize_hash
from ..services.qr import qr_png
from ..services.verification import verify_document_hash

router = APIRouter(prefix="/api/verify", tags=["verification (public)"])


def resolve_share(session: Session, token: str) -> tuple[ShareLink, Diploma]:
    link = session.exec(select(ShareLink).where(ShareLink.token == token)).first()
    if link is None:
        raise HTTPException(404, "Lien inconnu / Unknown link")
    if link.revoked or link.expires_at < utcnow():
        raise HTTPException(410, "Ce lien a expiré ou a été désactivé par l'étudiant / This link expired or was disabled by the student")
    d = session.get(Diploma, link.diploma_id)
    return link, d


@router.get("/share/{token}")
def verify_share(token: str, lang: str = "fr", verifier: str = "", session: Session = Depends(get_session)):
    """What the app calls after scanning a student's QR code."""
    link, d = resolve_share(session, token)
    link.views += 1
    session.add(link)
    return verify_document_hash(session, d.document_hash, lang, "qr", diploma=d, verifier=verifier)


@router.get("/hash/{doc_hash}")
def verify_hash(doc_hash: str, lang: str = "fr", session: Session = Depends(get_session)):
    try:
        h = normalize_hash(doc_hash)
    except ValueError as exc:
        raise HTTPException(422, str(exc))
    result = verify_document_hash(session, h, lang, "hash")
    if result["diploma"]:  # hash only: hide the transcript, keep the essentials
        keep = ("publicId", "studentName", "title", "university", "graduationDate", "mention", "documentHash", "txHash", "blockNumber", "network", "revoked")
        result["diploma"] = {k: result["diploma"][k] for k in keep}
    return result


@router.post("/document")
def verify_document(document: dict = Body(...), lang: str = Query("fr"), session: Session = Depends(get_session)):
    """Verify a JSON credential file: recompute its fingerprint and compare with the chain."""
    h = fingerprint(document)
    d = session.exec(select(Diploma).where(Diploma.document_hash == h)).first()
    if d is None and isinstance(document.get("id"), str):
        d = session.exec(select(Diploma).where(Diploma.public_id == document["id"])).first()
    return verify_document_hash(session, h, lang, "document", diploma=d, submitted_document=document)


@router.get("/qr.png")
def qr(data: str = Query(..., max_length=500)):
    return Response(qr_png(data), media_type="image/png")
