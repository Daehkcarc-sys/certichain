"""Runs against a real Hardhat node if one is running (npx hardhat node + deploy). Skipped otherwise."""
import secrets

import pytest

from app.config import settings
from app.services.blockchain import ChainError, NodeLedger


@pytest.fixture(scope="module")
def ledger():
    try:
        return NodeLedger("http://127.0.0.1:8545", settings.deployment_file)
    except ChainError as exc:
        pytest.skip(f"no local blockchain: {exc}")


def test_issue_verify_revoke_on_real_chain(ledger):
    h = "0x" + secrets.token_hex(32)
    assert ledger.verify(h).exists is False
    receipt = ledger.issue(h, "ENSI")
    assert receipt.tx_hash.startswith("0x") and receipt.block_number > 0
    rec = ledger.verify(h)
    assert rec.exists and not rec.revoked and rec.university_name.startswith("ENSI")
    with pytest.raises(ChainError, match="DiplomaAlreadyIssued"):
        ledger.issue(h, "ENSI")
    with pytest.raises(ChainError, match="NotIssuer"):
        ledger.revoke(h, "UNC", "not mine")
    ledger.revoke(h, "ENSI", "test")
    assert ledger.verify(h).revoked
