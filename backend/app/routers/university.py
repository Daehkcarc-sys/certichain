from datetime import date

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlmodel import Session, func, select

from ..db import get_session
from ..models import Diploma, University, User, VerificationLog
from ..security import require_role
from ..services.blockchain import ChainError, get_ledger
from ..services.hashing import build_document, fingerprint, new_salt
from ..services.verification import public_diploma

router = APIRouter(prefix="/api/university", tags=["university"])
uni_only = require_role("university")


class CourseIn(BaseModel):
    name: str
    grade: float | None = Field(default=None, ge=0, le=20)
    credits: int | None = None


class DiplomaIn(BaseModel):
    student_name: str = Field(min_length=3)
    student_email: str
    title: str
    level: str = "Ingénieur"
    field: str
    specialization: str = ""
    mention: str = ""
    gpa: float = Field(default=0, ge=0, le=20)
    graduation_date: str  # YYYY-MM-DD
    courses: list[CourseIn] = []
    projects: list[str] = []


class RevokeIn(BaseModel):
    reason: str = Field(min_length=3)


def _uni(user: User, session: Session) -> University:
    uni = session.get(University, user.university_id)
    if uni is None:
        raise HTTPException(400, "No university linked to this account")
    return uni


def next_public_id(session: Session, uni: University, year: str) -> str:
    count = session.exec(select(func.count()).select_from(Diploma).where(Diploma.university_id == uni.id)).one()
    return f"CC-{year}-{uni.code}-{count + 1:04d}"


def issue(session: Session, uni: University, data: DiplomaIn) -> Diploma:
    """Create the diploma, compute its SHA-256 fingerprint and anchor it on the chain."""
    email = data.student_email.strip().lower()
    student = session.exec(select(User).where(User.email == email, User.role == "student")).first()
    year = data.graduation_date[:4]
    d = Diploma(
        public_id=next_public_id(session, uni, year),
        university_id=uni.id,
        student_id=student.id if student else None,
        student_name=data.student_name.strip(),
        student_email=email,
        title=data.title,
        level=data.level,
        field=data.field,
        specialization=data.specialization,
        mention=data.mention,
        gpa=round(data.gpa, 2),
        graduation_date=data.graduation_date,
        courses=[c.model_dump() for c in data.courses],
        projects=data.projects,
        salt=new_salt(),
        issued_at=date.today().isoformat(),
        document_hash="",
    )
    d.document_hash = fingerprint(build_document(d, uni))
    try:
        receipt = get_ledger().issue(d.document_hash, uni.code)
    except ChainError as exc:
        raise HTTPException(502, f"Blockchain: {exc}")
    d.tx_hash, d.block_number, d.chain_network = receipt.tx_hash, receipt.block_number, receipt.network
    session.add(d)
    session.commit()
    session.refresh(d)
    return d


@router.get("/stats")
def stats(user: User = Depends(uni_only), session: Session = Depends(get_session)):
    uni = _uni(user, session)
    ds = session.exec(select(Diploma).where(Diploma.university_id == uni.id)).all()
    ids = [d.id for d in ds]
    logs = session.exec(select(VerificationLog).where(VerificationLog.diploma_id.in_(ids)).order_by(VerificationLog.created_at.desc())).all() if ids else []
    by_id = {d.id: d for d in ds}
    return {
        "university": {"code": uni.code, "name": uni.name, "wallet": uni.wallet_address},
        "issued": len(ds),
        "revoked": sum(1 for d in ds if d.revoked),
        "verifications": len(logs),
        "chain": get_ledger().status(),
        "recentVerifications": [
            {
                "diploma": by_id[l.diploma_id].public_id,
                "student": by_id[l.diploma_id].student_name,
                "verdict": l.verdict,
                "method": l.method,
                "at": l.created_at.isoformat(timespec="seconds") + "Z",
            }
            for l in logs[:8]
        ],
    }


@router.get("/diplomas")
def list_diplomas(q: str = "", user: User = Depends(uni_only), session: Session = Depends(get_session)):
    uni = _uni(user, session)
    ds = session.exec(select(Diploma).where(Diploma.university_id == uni.id).order_by(Diploma.id.desc())).all()
    if q:
        ql = q.lower()
        ds = [d for d in ds if ql in d.student_name.lower() or ql in d.public_id.lower() or ql in d.field.lower()]
    return [public_diploma(d, uni) for d in ds]


@router.post("/diplomas", status_code=201)
def create_diploma(body: DiplomaIn, user: User = Depends(uni_only), session: Session = Depends(get_session)):
    uni = _uni(user, session)
    d = issue(session, uni, body)
    return public_diploma(d, uni)


@router.post("/diplomas/{diploma_id}/revoke")
def revoke(diploma_id: int, body: RevokeIn, user: User = Depends(uni_only), session: Session = Depends(get_session)):
    uni = _uni(user, session)
    d = session.get(Diploma, diploma_id)
    if d is None or d.university_id != uni.id:
        raise HTTPException(404, "Diploma not found")
    if d.revoked:
        raise HTTPException(409, "Already revoked")
    try:
        get_ledger().revoke(d.document_hash, uni.code, body.reason)
    except ChainError as exc:
        raise HTTPException(502, f"Blockchain: {exc}")
    d.revoked, d.revoke_reason = True, body.reason
    session.add(d)
    session.commit()
    return public_diploma(d, uni)
