"""Database tables (SQLite through SQLModel / SQLAlchemy)."""
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import JSON, Column
from sqlmodel import Field, SQLModel


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


class University(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    code: str = Field(index=True, unique=True)
    name: str
    city: str = ""
    wallet_address: str = ""
    logo_color: str = "#1B3A6B"


class User(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    email: str = Field(index=True, unique=True)
    full_name: str
    role: str  # university | student | company
    password_hash: str
    university_id: Optional[int] = Field(default=None, foreign_key="university.id")
    company_name: str = ""
    headline: str = ""
    city: str = ""
    open_to_work: bool = True  # student agrees to appear in recruiter searches
    created_at: datetime = Field(default_factory=utcnow)


class Diploma(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    public_id: str = Field(index=True, unique=True)  # CC-2026-ENSI-0001
    university_id: int = Field(foreign_key="university.id")
    student_id: Optional[int] = Field(default=None, foreign_key="user.id")
    student_name: str
    student_email: str = Field(index=True)
    title: str
    level: str
    field: str
    specialization: str = ""
    mention: str = ""
    gpa: float = 0.0
    graduation_date: str
    courses: list = Field(default_factory=list, sa_column=Column(JSON))
    projects: list = Field(default_factory=list, sa_column=Column(JSON))
    salt: str
    issued_at: str  # ISO date written in the signed document
    document_hash: str = Field(index=True)  # 0x + 64 hex (SHA-256)
    tx_hash: str = ""
    block_number: int = 0
    chain_network: str = ""
    revoked: bool = False
    revoke_reason: str = ""
    ai_analysis: Optional[dict] = Field(default=None, sa_column=Column(JSON))
    created_at: datetime = Field(default_factory=utcnow)


class ShareLink(SQLModel, table=True):
    """A link (and QR code) the student creates to share one diploma."""

    id: Optional[int] = Field(default=None, primary_key=True)
    token: str = Field(index=True, unique=True)
    diploma_id: int = Field(foreign_key="diploma.id")
    label: str = ""
    expires_at: datetime
    views: int = 0
    revoked: bool = False
    created_at: datetime = Field(default_factory=utcnow)


class VerificationLog(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    diploma_id: Optional[int] = Field(default=None, foreign_key="diploma.id")
    document_hash: str = ""
    verdict: str
    method: str  # qr | hash | document
    verifier: str = ""
    created_at: datetime = Field(default_factory=utcnow)


class SimulatedChainRecord(SQLModel, table=True):
    """Used only when no blockchain node is reachable (offline demo / tests)."""

    id: Optional[int] = Field(default=None, primary_key=True)
    document_hash: str = Field(index=True, unique=True)
    issuer: str
    issued_at: int
    revoked: bool = False
    revoke_reason: str = ""
    tx_hash: str
    block_number: int
