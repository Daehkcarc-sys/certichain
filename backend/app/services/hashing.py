"""Builds the official diploma document and its SHA-256 fingerprint.

The *document* is the JSON credential the student receives. Its fingerprint
(hash) is what goes on the blockchain. Anyone holding the document can recompute
the hash and compare it with the chain: if one character changed, the hash changes
completely (avalanche effect), so forgery is detected.
"""
import hashlib
import json
import secrets
from typing import Any

SCHEMA = "certichain/diploma/v1"


def new_salt() -> str:
    # The random salt makes the hash impossible to guess from public facts
    # (name + degree + year), which protects the student's privacy on a public chain.
    return secrets.token_hex(16)


def fmt_number(value: Any, decimals: int = 2) -> str | None:
    if value is None or value == "":
        return None
    return f"{float(value):.{decimals}f}"


def build_document(diploma: Any, university: Any) -> dict:
    """The exact content that is signed/hashed. Order does not matter (keys are sorted)."""
    return {
        "schema": SCHEMA,
        "id": diploma.public_id,
        "university": {"code": university.code, "name": university.name},
        "student": {"fullName": diploma.student_name, "email": diploma.student_email},
        "degree": {
            "title": diploma.title,
            "level": diploma.level,
            "field": diploma.field,
            "specialization": diploma.specialization,
            "mention": diploma.mention,
            # Numbers are written as fixed strings ("16.42") so every language
            # (Python, Dart VM, Dart web/JavaScript) serialises them identically.
            "gpa": fmt_number(diploma.gpa),
            "graduationDate": diploma.graduation_date,
        },
        "courses": [
            {"name": c["name"], "grade": fmt_number(c.get("grade")), "credits": fmt_number(c.get("credits"), 0)}
            for c in (diploma.courses or [])
        ],
        "projects": list(diploma.projects or []),
        "issuedAt": diploma.issued_at,
        "salt": diploma.salt,
    }


def canonical_json(document: dict) -> str:
    """Deterministic serialisation: sorted keys, no spaces, UTF-8."""
    return json.dumps(document, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def fingerprint(document: dict) -> str:
    digest = hashlib.sha256(canonical_json(document).encode("utf-8")).hexdigest()
    return "0x" + digest


def normalize_hash(value: str) -> str:
    v = value.strip().lower()
    if not v.startswith("0x"):
        v = "0x" + v
    if len(v) != 66 or any(c not in "0123456789abcdef" for c in v[2:]):
        raise ValueError("A diploma hash is 64 hexadecimal characters (SHA-256).")
    return v
