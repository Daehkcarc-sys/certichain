from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlmodel import Session, select

from ..db import get_session
from ..models import University, User
from ..security import create_token, current_user, verify_password

router = APIRouter(prefix="/api/auth", tags=["auth"])


class LoginIn(BaseModel):
    email: str
    password: str


def user_out(user: User, session: Session) -> dict:
    uni = session.get(University, user.university_id) if user.university_id else None
    return {
        "id": user.id,
        "email": user.email,
        "fullName": user.full_name,
        "role": user.role,
        "companyName": user.company_name,
        "headline": user.headline,
        "city": user.city,
        "openToWork": user.open_to_work,
        "university": {"id": uni.id, "code": uni.code, "name": uni.name, "color": uni.logo_color} if uni else None,
    }


@router.post("/login")
def login(body: LoginIn, session: Session = Depends(get_session)):
    user = session.exec(select(User).where(User.email == body.email.strip().lower())).first()
    if not user or not verify_password(body.password, user.password_hash):
        raise HTTPException(401, "Email ou mot de passe incorrect / Wrong email or password")
    return {"token": create_token(user), "user": user_out(user, session)}


@router.get("/me")
def me(user: User = Depends(current_user), session: Session = Depends(get_session)):
    return user_out(user, session)


@router.get("/demo-accounts")
def demo_accounts():
    """Shown on the login screen to make the demo easy (password: demo1234)."""
    return [
        {"role": "university", "email": "registrar@ensi.certichain.tn", "label": "ENSI (université)"},
        {"role": "student", "email": "amine.essid@ensi.certichain.tn", "label": "Amine Essid (étudiant)"},
        {"role": "company", "email": "talent@novatech.certichain.tn", "label": "NovaTech RH (entreprise)"},
    ]
