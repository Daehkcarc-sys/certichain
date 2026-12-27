"""Talks to the CertiChain smart contract.

Two back-ends share one interface:
* NodeLedger      -> real contract on Hardhat (local) or Polygon Amoy (testnet), via web3.py
* SimulatedLedger -> same behaviour stored in SQLite, used when no node is running
                     (clearly flagged as "simulated" in every API answer)
"""
from __future__ import annotations

import json
import logging
import secrets
import time
from dataclasses import asdict, dataclass
from pathlib import Path

from sqlmodel import Session, select

from ..config import settings
from ..db import engine
from ..models import SimulatedChainRecord

log = logging.getLogger("certichain.chain")


class ChainError(RuntimeError):
    pass


@dataclass
class ChainReceipt:
    tx_hash: str
    block_number: int
    network: str


@dataclass
class ChainRecord:
    exists: bool
    revoked: bool = False
    issuer: str = ""
    university_name: str = ""
    issuer_active: bool = False
    issued_at: int = 0
    revoke_reason: str = ""

    def to_dict(self) -> dict:
        return asdict(self)


def _to_bytes32(h: str) -> bytes:
    return bytes.fromhex(h[2:] if h.startswith("0x") else h)


class NodeLedger:
    simulated = False

    def __init__(self, rpc_url: str, deployment_file: str, private_key: str = ""):
        from web3 import Web3

        path = Path(deployment_file)
        if not path.exists():
            raise ChainError(
                f"{path.name} not found: deploy the contract first "
                "(cd blockchain && npx hardhat run scripts/deploy.js --network localhost)."
            )
        info = json.loads(path.read_text(encoding="utf-8"))
        self.w3 = Web3(Web3.HTTPProvider(rpc_url, request_kwargs={"timeout": 10}))
        if not self.w3.is_connected():
            raise ChainError(f"No blockchain node at {rpc_url}. Start it with: npx hardhat node")
        self.address = Web3.to_checksum_address(info["address"])
        if self.w3.eth.get_code(self.address) in (b"", b"\x00"):
            raise ChainError(
                "The contract is not on this node (the Hardhat node was restarted?). "
                "Redeploy it and run the seed again."
            )
        self.contract = self.w3.eth.contract(address=self.address, abi=info["abi"])
        self.network = info.get("network", "localhost")
        self.chain_id = int(info.get("chainId", self.w3.eth.chain_id))
        self.universities = {u["code"]: u["address"] for u in info.get("universities", [])}
        self.account = None
        if private_key:
            self.account = self.w3.eth.account.from_key(private_key)

    # -- writes ------------------------------------------------------------
    def _send(self, fn, sender: str) -> ChainReceipt:
        try:
            if self.account is not None:  # public testnet: sign locally
                tx = fn.build_transaction(
                    {
                        "from": self.account.address,
                        "nonce": self.w3.eth.get_transaction_count(self.account.address),
                        "chainId": self.chain_id,
                    }
                )
                signed = self.account.sign_transaction(tx)
                tx_hash = self.w3.eth.send_raw_transaction(signed.raw_transaction)
            else:  # local Hardhat node: accounts are unlocked
                tx_hash = fn.transact({"from": sender})
            receipt = self.w3.eth.wait_for_transaction_receipt(tx_hash, timeout=120)
        except Exception as exc:  # web3 raises many exception types
            raise ChainError(_readable_error(exc)) from exc
        if receipt.status != 1:
            raise ChainError("Transaction reverted")
        return ChainReceipt("0x" + receipt.transactionHash.hex().removeprefix("0x"), receipt.blockNumber, self.network)

    def wallet_for(self, university_code: str) -> str:
        if self.account is not None:
            return self.account.address
        addr = self.universities.get(university_code)
        if not addr:
            raise ChainError(f"University {university_code} is not accredited in the contract")
        return addr

    def issue(self, doc_hash: str, university_code: str) -> ChainReceipt:
        sender = self.wallet_for(university_code)
        return self._send(self.contract.functions.issueDiploma(_to_bytes32(doc_hash)), sender)

    def revoke(self, doc_hash: str, university_code: str, reason: str) -> ChainReceipt:
        sender = self.wallet_for(university_code)
        return self._send(self.contract.functions.revokeDiploma(_to_bytes32(doc_hash), reason), sender)

    # -- reads (free) --------------------------------------------------------
    def verify(self, doc_hash: str) -> ChainRecord:
        try:
            r = self.contract.functions.verify(_to_bytes32(doc_hash)).call()
        except Exception as exc:
            raise ChainError(_readable_error(exc)) from exc
        return ChainRecord(*r)

    def university_stats(self, university_code: str) -> dict:
        """Tâche M2 : compteurs lus dans le contrat (fonction view, donc sans gas)."""
        wallet = self.wallet_for(university_code)
        try:
            _name, active, issued, revoked = self.contract.functions.universityStats(wallet).call()
        except Exception as exc:
            raise ChainError(_readable_error(exc)) from exc
        return {"active": active, "issued": issued, "revoked": revoked}

    def status(self) -> dict:
        return {
            "mode": "node",
            "simulated": False,
            "network": self.network,
            "chainId": self.chain_id,
            "contract": self.address,
            "latestBlock": self.w3.eth.block_number,
            "totalIssued": self.contract.functions.totalIssued().call(),
            "totalRevoked": self.contract.functions.totalRevoked().call(),
        }


class SimulatedLedger:
    """Mimics the contract rules (only one issue per hash, only the issuer revokes)."""

    simulated = True
    network = "simulated"

    def _fake_tx(self) -> str:
        return "0x" + secrets.token_hex(32)

    def wallet_for(self, university_code: str) -> str:
        return "sim:" + university_code

    def issue(self, doc_hash: str, university_code: str) -> ChainReceipt:
        with Session(engine) as s:
            if s.exec(select(SimulatedChainRecord).where(SimulatedChainRecord.document_hash == doc_hash)).first():
                raise ChainError("DiplomaAlreadyIssued")
            block = (s.exec(select(SimulatedChainRecord)).all().__len__()) + 1
            rec = SimulatedChainRecord(
                document_hash=doc_hash,
                issuer=self.wallet_for(university_code),
                issued_at=int(time.time()),
                tx_hash=self._fake_tx(),
                block_number=block,
            )
            s.add(rec)
            s.commit()
            return ChainReceipt(rec.tx_hash, rec.block_number, self.network)

    def revoke(self, doc_hash: str, university_code: str, reason: str) -> ChainReceipt:
        with Session(engine) as s:
            rec = s.exec(select(SimulatedChainRecord).where(SimulatedChainRecord.document_hash == doc_hash)).first()
            if rec is None:
                raise ChainError("DiplomaNotFound")
            if rec.issuer != self.wallet_for(university_code):
                raise ChainError("NotIssuer")
            if rec.revoked:
                raise ChainError("AlreadyRevoked")
            rec.revoked, rec.revoke_reason = True, reason
            s.add(rec)
            s.commit()
            return ChainReceipt(self._fake_tx(), rec.block_number, self.network)

    def verify(self, doc_hash: str) -> ChainRecord:
        from ..models import University

        with Session(engine) as s:
            rec = s.exec(select(SimulatedChainRecord).where(SimulatedChainRecord.document_hash == doc_hash)).first()
            if rec is None:
                return ChainRecord(exists=False)
            code = rec.issuer.removeprefix("sim:")
            uni = s.exec(select(University).where(University.code == code)).first()
            return ChainRecord(True, rec.revoked, rec.issuer, uni.name if uni else code, True, rec.issued_at, rec.revoke_reason)

    def university_stats(self, university_code: str) -> dict:
        """Mêmes compteurs que le contrat, calculés dans la table simulée."""
        with Session(engine) as s:
            rows = s.exec(
                select(SimulatedChainRecord).where(SimulatedChainRecord.issuer == self.wallet_for(university_code))
            ).all()
        return {"active": True, "issued": len(rows), "revoked": sum(1 for r in rows if r.revoked)}

    def status(self) -> dict:
        with Session(engine) as s:
            rows = s.exec(select(SimulatedChainRecord)).all()
        return {
            "mode": "simulated",
            "simulated": True,
            "network": self.network,
            "chainId": 0,
            "contract": None,
            "latestBlock": len(rows),
            "totalIssued": len(rows),
            "totalRevoked": sum(1 for r in rows if r.revoked),
        }


def _readable_error(exc: Exception) -> str:
    text = str(exc)
    for name in (
        "NotAccreditedUniversity",
        "DiplomaAlreadyIssued",
        "DiplomaNotFound",
        "NotIssuer",
        "AlreadyRevoked",
        "EmptyHash",
    ):
        if name in text:
            return name
    return text[:300]


_ledger = None
_ledger_checked_at = 0.0


def get_ledger():
    """Returns the active ledger. In auto mode, retries the node every 15 s."""
    global _ledger, _ledger_checked_at
    mode = settings.chain_mode.lower()
    if mode == "mock":
        if not isinstance(_ledger, SimulatedLedger):
            _ledger = SimulatedLedger()
        return _ledger
    if isinstance(_ledger, NodeLedger):
        try:
            _ledger.w3.eth.block_number
            return _ledger
        except Exception:
            _ledger = None
    if _ledger is not None and time.time() - _ledger_checked_at < 15:
        return _ledger
    _ledger_checked_at = time.time()
    try:
        _ledger = NodeLedger(settings.chain_rpc_url, settings.deployment_file, settings.university_private_key)
        log.info("Connected to blockchain node %s (contract %s)", settings.chain_rpc_url, _ledger.address)
    except ChainError as exc:
        if mode == "node":
            raise
        log.warning("Blockchain node unavailable (%s) -> simulated ledger", exc)
        _ledger = SimulatedLedger()
    return _ledger


def reset_ledger_cache() -> None:
    global _ledger, _ledger_checked_at
    _ledger, _ledger_checked_at = None, 0.0
