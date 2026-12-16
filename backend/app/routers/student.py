import base64
import secrets
from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field
from sqlmodel import Session, or_, select

from ..config import settings
from ..db import get_session
from ..models import Diploma, ShareLink, University, User, VerificationLog, utcnow
from ..security import require_role
from ..services.hashing import build_document
from ..services.qr import qr_png
from ..services.verification import public_diploma

router = APIRouter(prefix="/api/student", tags=["student"])
student_only = require_role("student")


class ShareIn(BaseModel):
    days: int = Field(default=30, ge=1, le=365)
    label: str = ""


class ProfileIn(BaseModel):
    open_to_work: bool | None = None
    headline: str | None = None
    city: str | None = None


def base_url(request: Request) -> str:
    return (settings.public_base_url or str(request.base_url)).rstrip("/")


def share_url(request: Request, token: str) -> str:
    return f"{base_url(request)}/v/{token}"


def _own(session: Session, user: User, diploma_id: int) -> Diploma:
    d = session.get(Diploma, diploma_id)
    if d is None or (d.student_id != user.id and d.student_email != user.email):
        raise HTTPException(404, "Diploma not found")
    return d


@router.get("/diplomas")
def my_diplomas(user: User = Depends(student_only), session: Session = Depends(get_session)):
    ds = session.exec(
        select(Diploma).where(or_(Diploma.student_id == user.id, Diploma.student_email == user.email)).order_by(Diploma.graduation_date.desc())
    ).all()
    out = []
    for d in ds:
        uni = session.get(University, d.university_id)
        item = public_diploma(d, uni)
        item["verificationCount"] = len(session.exec(select(VerificationLog).where(VerificationLog.diploma_id == d.id)).all())
        out.append(item)
    return out


@router.get("/diplomas/{diploma_id}/document")
def document(diploma_id: int, user: User = Depends(student_only), session: Session = Depends(get_session)):
    """The official JSON credential: the student can keep it and give it to employers."""
    d = _own(session, user, diploma_id)
    return build_document(d, session.get(University, d.university_id))


@router.post("/diplomas/{diploma_id}/share")
def create_share(diploma_id: int, body: ShareIn, request: Request, user: User = Depends(student_only), session: Session = Depends(get_session)):
    d = _own(session, user, diploma_id)
    link = ShareLink(
        token=secrets.token_urlsafe(9),
        diploma_id=d.id,
        label=body.label,
        expires_at=utcnow() + timedelta(days=body.days),
    )
    session.add(link)
    session.commit()
    url = share_url(request, link.token)
    return {
        "token": link.token,
        "url": url,
        "label": link.label,
        "expiresAt": link.expires_at.isoformat(timespec="seconds") + "Z",
        "qrPngBase64": base64.b64encode(qr_png(url)).decode(),
    }


@router.get("/shares")
def list_shares(request: Request, user: User = Depends(student_only), session: Session = Depends(get_session)):
    ds = session.exec(select(Diploma).where(or_(Diploma.student_id == user.id, Diploma.student_email == user.email))).all()
    by_id = {d.id: d for d in ds}
    links = session.exec(select(ShareLink).where(ShareLink.diploma_id.in_(list(by_id))).order_by(ShareLink.created_at.desc())).all() if by_id else []
    now = utcnow()
    return [
        {
            "token": l.token,
            "url": share_url(request, l.token),
            "label": l.label,
            "diploma": by_id[l.diploma_id].public_id,
            "diplomaTitle": by_id[l.diploma_id].title,
            "views": l.views,
            "expiresAt": l.expires_at.isoformat(timespec="seconds") + "Z",
            "active": (not l.revoked) and l.expires_at > now,
        }
        for l in links
    ]


@router.delete("/shares/{token}")
def revoke_share(token: str, user: User = Depends(student_only), session: Session = Depends(get_session)):
    link = session.exec(select(ShareLink).where(ShareLink.token == token)).first()
    if link is None:
        raise HTTPException(404, "Unknown link")
    _own(session, user, link.diploma_id)
    link.revoked = True
    session.add(link)
    session.commit()
    return {"ok": True}


@router.patch("/profile")
def update_profile(body: ProfileIn, user: User = Depends(student_only), session: Session = Depends(get_session)):
    if body.open_to_work is not None:
        user.open_to_work = body.open_to_work
    if body.headline is not None:
        user.headline = body.headline[:120]
    if body.city is not None:
        user.city = body.city[:60]
    session.add(user)
    session.commit()
    return {"openToWork": user.open_to_work, "headline": user.headline, "city": user.city}
