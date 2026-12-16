import html

from fastapi import APIRouter, Depends, Request
from fastapi.responses import HTMLResponse
from sqlmodel import Session, func, select

from ..db import get_session
from ..models import Diploma, User, VerificationLog
from ..services import llm
from ..services.blockchain import ChainError, get_ledger
from ..services.verification import verify_document_hash
from .verify import resolve_share

router = APIRouter(tags=["system"])


@router.get("/api/health")
def health():
    return {"status": "ok"}


@router.get("/api/system/status")
def status(session: Session = Depends(get_session)):
    try:
        chain = get_ledger().status()
    except ChainError as exc:
        chain = {"mode": "error", "error": str(exc)}
    return {
        "chain": chain,
        "llm": llm.provider_status(),
        "counts": {
            "diplomas": session.exec(select(func.count()).select_from(Diploma)).one(),
            "students": session.exec(select(func.count()).select_from(User).where(User.role == "student")).one(),
            "verifications": session.exec(select(func.count()).select_from(VerificationLog)).one(),
        },
    }


PAGE = """<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>CertiChain - {title}</title>
<style>
body{{margin:0;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#F4F1EA;color:#0B1F3A}}
.wrap{{max-width:520px;margin:0 auto;padding:28px 18px}}
.brand{{font-weight:800;letter-spacing:.5px;font-size:15px;opacity:.75}}
.card{{background:#fff;border-radius:20px;padding:24px;margin-top:16px;box-shadow:0 10px 30px rgba(11,31,58,.08)}}
.badge{{display:inline-block;padding:8px 14px;border-radius:999px;font-weight:700;color:#fff;background:{color}}}
h1{{font-size:22px;margin:14px 0 4px}} .muted{{color:#5B6B82;font-size:14px}}
.row{{display:flex;justify-content:space-between;border-top:1px solid #EEE;padding:10px 0;font-size:14px;gap:12px}}
.ok{{color:#0E9F6E}} .ko{{color:#C2410C}} code{{font-size:11px;word-break:break-all;color:#5B6B82}}
a.btn{{display:block;text-align:center;margin-top:18px;padding:14px;border-radius:14px;background:#0B1F3A;color:#fff;text-decoration:none;font-weight:700}}
</style></head><body><div class="wrap"><div class="brand">CERTICHAIN</div>
<div class="card"><span class="badge">{verdict}</span>{body}</div>
<a class="btn" href="certichain://app/v/{token}">Ouvrir dans l'application CertiChain</a>
<p class="muted" style="text-align:center;margin-top:14px">Vérifié le {at} · réseau {network}</p></div></body></html>"""

COLORS = {"authentic": "#0E9F6E", "revoked": "#B91C1C", "tampered": "#C2410C", "not_found": "#6B7280", "issuer_suspended": "#B45309"}


@router.get("/v/{token}", response_class=HTMLResponse)
def public_page(token: str, request: Request, session: Session = Depends(get_session)):
    """Opened by any phone camera that scans the QR code, even without the app."""
    try:
        link, d = resolve_share(session, token)
    except Exception as exc:  # expired / unknown
        detail = getattr(exc, "detail", "Lien invalide")
        return HTMLResponse(PAGE.format(title="lien", color="#6B7280", verdict="Lien invalide", token=html.escape(token),
                                        body=f"<p class='muted'>{html.escape(str(detail))}</p>", at="-", network="-"), status_code=404)
    link.views += 1
    session.add(link)
    r = verify_document_hash(session, d.document_hash, "fr", "qr", diploma=d, verifier="web")
    dip = r["diploma"] or {}
    rows = "".join(
        f"<div class='row'><span>{html.escape(c['label'])}</span><span class='{'ok' if c['ok'] else 'ko'}'>{'✔' if c['ok'] else '✘'}</span></div>"
        for c in r["checks"]
    )
    body = (
        f"<h1>{html.escape(dip.get('studentName', ''))}</h1>"
        f"<div class='muted'>{html.escape(dip.get('title', ''))}<br>{html.escape((dip.get('university') or {}).get('name', ''))} · {html.escape(dip.get('graduationDate', ''))}</div>"
        f"<div style='margin-top:14px'>{rows}</div>"
        f"<div class='row'><span>Empreinte SHA-256</span></div><code>{html.escape(r['documentHash'])}</code>"
    )
    return HTMLResponse(
        PAGE.format(
            title=html.escape(dip.get("studentName", "")),
            color=COLORS[r["verdict"]],
            verdict=html.escape(r["verdictText"]),
            body=body,
            token=html.escape(token),
            at=r["verifiedAt"].replace("T", " "),
            network=html.escape(r["chain"]["network"] + (" (simulé)" if r["chain"]["simulated"] else "")),
        )
    )
