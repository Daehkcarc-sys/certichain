from types import SimpleNamespace

import pytest

from app.services.hashing import build_document, canonical_json, fingerprint, normalize_hash


def _diploma(**kw):
    base = dict(public_id="CC-2026-ENSI-0001", student_name="Amine Essid", student_email="a@x.tn", title="Ingénieur",
                level="Ingénieur", field="GL", specialization="", mention="Très Bien", gpa=16.4, graduation_date="2026-07-10",
                courses=[{"name": "Mobile", "grade": 18, "credits": 4}], projects=["CertiChain"], issued_at="2026-07-15", salt="00" * 16)
    base.update(kw)
    return SimpleNamespace(**base)


UNI = SimpleNamespace(code="ENSI", name="ENSI")


def test_fingerprint_is_deterministic_and_order_independent():
    doc = build_document(_diploma(), UNI)
    shuffled = dict(reversed(list(doc.items())))
    assert fingerprint(doc) == fingerprint(shuffled)
    assert fingerprint(doc).startswith("0x") and len(fingerprint(doc)) == 66


def test_one_character_changes_everything():
    a = fingerprint(build_document(_diploma(), UNI))
    b = fingerprint(build_document(_diploma(mention="Très bien"), UNI))
    assert a != b
    # avalanche effect: about half of the hex digits differ
    assert sum(x != y for x, y in zip(a[2:], b[2:])) > 40


def test_salt_hides_guessable_content():
    assert fingerprint(build_document(_diploma(salt="aa" * 16), UNI)) != fingerprint(build_document(_diploma(), UNI))


def test_canonical_json_is_compact_and_keeps_accents():
    assert canonical_json({"b": 1, "a": "é"}) == '{"a":"é","b":1}'


def test_normalize_hash():
    assert normalize_hash("AB" * 32) == "0x" + "ab" * 32
    with pytest.raises(ValueError):
        normalize_hash("0x1234")
