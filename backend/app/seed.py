"""Fills the database with demo universities, students, a company and diplomas,
and anchors every diploma on the blockchain.

    python -m app.seed            # reset the database and seed
    python -m app.seed --keep     # only add what is missing

All demo passwords are: demo1234
"""
import json
import sys
from pathlib import Path

from sqlmodel import Session, SQLModel, select

from .config import settings
from .db import engine
from .models import Diploma, University, User
from .routers.university import CourseIn, DiplomaIn, issue
from .security import hash_password
from .services.blockchain import get_ledger, reset_ledger_cache

PASSWORD = "demo1234"

UNIVERSITIES = [
    {"code": "ENSI", "name": "ENSI - Université de la Manouba", "city": "La Manouba", "color": "#1B3A6B", "email": "registrar@ensi.certichain.tn"},
    {"code": "UNC", "name": "Université Numérique de Carthage", "city": "Carthage", "color": "#7A2E3A", "email": "registrar@unc.certichain.tn"},
    {"code": "ISTS", "name": "Institut Supérieur des Technologies de Sousse", "city": "Sousse", "color": "#1F5E4A", "email": "registrar@ists.certichain.tn"},
]

ING = "Diplôme National d'Ingénieur en Informatique"
MASTER = "Master de Recherche"
LIC = "Licence Nationale"

# (name, email, headline, city, university, diploma fields)
STUDENTS = [
    ("Amine Essid", "amine.essid", "Futur ingénieur logiciel, passionné de mobile et de blockchain", "Tunis", "ENSI",
     dict(title=ING, level="Ingénieur", field="Génie logiciel", specialization="Ingénierie des systèmes distribués", mention="Très Bien", gpa=16.4,
          graduation_date="2026-07-10",
          courses=[("Développement mobile (Android, Flutter)", 18), ("Blockchain et smart contracts", 17.5), ("Génie logiciel et UML", 16),
                   ("Bases de données avancées", 15.5), ("Cloud computing et Docker", 15), ("Machine Learning", 14.5), ("Sécurité des réseaux", 13)],
          projects=["CertiChain : vérification de diplômes sur blockchain avec Flutter et FastAPI"])),
    ("Maryem Jawedi", "maryem.jawedi", "Data & IA, intéressée par le traitement automatique du langage", "Ariana", "ENSI",
     dict(title=ING, level="Ingénieur", field="Intelligence artificielle", specialization="Data science et IA", mention="Très Bien", gpa=16.9,
          graduation_date="2026-07-10",
          courses=[("Machine Learning", 18.5), ("Deep Learning et réseaux de neurones", 18), ("Traitement automatique du langage (NLP)", 17),
                   ("Statistique et analyse de données", 16.5), ("Big Data avec Spark", 15.5), ("Cryptographie appliquée", 15), ("Génie logiciel et UML", 14)],
          projects=["Chatbot RH multilingue basé sur un LLM open source (Llama)"])),
    ("Lina Mansour", "lina.mansour", "Ingénieure cybersécurité, CTF player", "Tunis", "ENSI",
     dict(title=ING, level="Ingénieur", field="Sécurité des systèmes d'information", specialization="Cybersécurité", mention="Bien", gpa=15.2,
          graduation_date="2026-07-10",
          courses=[("Sécurité des réseaux", 17.5), ("Cryptographie appliquée", 17), ("Tests d'intrusion (pentest)", 16.5), ("Forensic et réponse aux incidents", 15),
                   ("Machine Learning", 14), ("Administration réseau et Cisco", 14.5), ("Technologies web", 13)],
          projects=["Détection d'intrusions réseau par machine learning"])),
    ("Youssef Ben Salah", "youssef.bensalah", "Développeur full stack JavaScript", "Sfax", "UNC",
     dict(title=LIC, level="Licence", field="Informatique de gestion", specialization="Développement web", mention="Bien", gpa=14.6,
          graduation_date="2025-06-30",
          courses=[("Technologies web (HTML, CSS, JavaScript)", 17), ("Framework React", 16.5), ("API REST avec Node.js", 15.5),
                   ("Bases de données SQL", 14), ("Gestion de projet agile (Scrum)", 13.5)],
          projects=["Plateforme e-commerce React / Node.js"])),
    ("Sarra Trabelsi", "sarra.trabelsi", "Ingénieure IA et vision par ordinateur", "Sousse", "ISTS",
     dict(title=ING, level="Ingénieur", field="Informatique industrielle", specialization="Systèmes intelligents", mention="Très Bien", gpa=17.1,
          graduation_date="2026-07-05",
          courses=[("Vision par ordinateur", 18.5), ("Deep Learning", 17.5), ("Systèmes embarqués", 16), ("Internet des objets (IoT)", 16),
                   ("Sécurité informatique", 15.5), ("Recherche opérationnelle", 14)],
          projects=["Détection de défauts industriels par deep learning sur Raspberry Pi"])),
    ("Omar Gharbi", "omar.gharbi", "Ingénieur réseaux et cloud", "Bizerte", "UNC",
     dict(title=ING, level="Ingénieur", field="Réseaux et télécommunications", specialization="Cloud et virtualisation", mention="Assez Bien", gpa=13.4,
          graduation_date="2025-07-01",
          courses=[("Administration réseau et Cisco", 15), ("Cloud computing (AWS)", 14.5), ("Docker et Kubernetes", 14), ("Réseaux mobiles 5G", 13),
                   ("Sécurité des réseaux", 12.5)],
          projects=["Migration d'une infrastructure vers Kubernetes"])),
    ("Nour El Houda Chaabane", "nour.chaabane", "Développeuse mobile Flutter", "Monastir", "ISTS",
     dict(title=LIC, level="Licence", field="Génie logiciel", specialization="Développement mobile", mention="Très Bien", gpa=16.2,
          graduation_date="2026-06-28",
          courses=[("Développement mobile Flutter", 18), ("Programmation Android (Kotlin)", 17), ("Bases de données (SQLite, Firebase)", 15.5),
                   ("Design UX/UI", 16), ("Génie logiciel et UML", 14.5)],
          projects=["Application mobile de covoiturage étudiant en Flutter"])),
    ("Aziz Hammami", "aziz.hammami", "Chercheur en sécurité et blockchain", "Tunis", "ENSI",
     dict(title=MASTER, level="Master", field="Sécurité informatique", specialization="Blockchain et cryptographie", mention="Bien", gpa=15.0,
          graduation_date="2025-12-15",
          courses=[("Cryptographie avancée", 17), ("Blockchain et smart contracts", 16.5), ("Sécurité des systèmes", 15), ("Machine Learning pour la cybersécurité", 15),
                   ("Méthodologie de recherche", 13)],
          projects=["Audit de sécurité de smart contracts Solidity"])),
    ("Ines Karray", "ines.karray", "Data analyst, Power BI", "Sfax", "UNC",
     dict(title=MASTER, level="Master", field="Science des données", specialization="Business intelligence", mention="Bien", gpa=14.8,
          graduation_date="2026-01-20",
          courses=[("Statistique et analyse de données", 16.5), ("Business intelligence et Power BI", 16), ("Entrepôts de données", 15),
                   ("Machine Learning", 14), ("Gestion de projet", 13.5)],
          projects=["Tableau de bord des ventes avec Power BI"])),
    ("Mehdi Jlassi", "mehdi.jlassi", "Ingénieur systèmes embarqués", "Sousse", "ISTS",
     dict(title=ING, level="Ingénieur", field="Électronique et informatique", specialization="Systèmes embarqués", mention="Passable", gpa=11.6,
          graduation_date="2024-07-01",
          courses=[("Systèmes embarqués temps réel", 13), ("Microcontrôleurs et Arduino", 12.5), ("Internet des objets (IoT)", 12),
                   ("Programmation C++", 11.5)],
          projects=["Station météo connectée IoT"])),
]

COMPANY = ("NovaTech RH", "talent@novatech.certichain.tn", "Responsable recrutement - NovaTech")


def run(reset: bool = True) -> None:
    if reset:
        SQLModel.metadata.drop_all(engine)
    SQLModel.metadata.create_all(engine)
    reset_ledger_cache()
    ledger = get_ledger()
    print(f"Ledger: {ledger.network}{' (SIMULATED - start `npx hardhat node` for a real chain)' if ledger.simulated else ''}")

    wallets = {}
    dep = Path(settings.deployment_file)
    if dep.exists():
        wallets = {u["code"]: u["address"] for u in json.loads(dep.read_text(encoding="utf-8")).get("universities", [])}

    with Session(engine) as s:
        unis = {}
        for u in UNIVERSITIES:
            uni = s.exec(select(University).where(University.code == u["code"])).first()
            if uni is None:
                uni = University(code=u["code"], name=u["name"], city=u["city"], logo_color=u["color"], wallet_address=wallets.get(u["code"], ""))
                s.add(uni)
                s.commit()
                s.refresh(uni)
                s.add(User(email=u["email"], full_name=f"Service des diplômes {u['code']}", role="university", password_hash=hash_password(PASSWORD), university_id=uni.id))
            unis[u["code"]] = uni
        if not s.exec(select(User).where(User.email == COMPANY[1])).first():
            s.add(User(email=COMPANY[1], full_name="Sonia Ferchichi", role="company", company_name=COMPANY[0], headline=COMPANY[2], password_hash=hash_password(PASSWORD)))
        s.commit()

        for name, handle, headline, city, code, dip in STUDENTS:
            email = f"{handle}@{code.lower()}.certichain.tn"
            if s.exec(select(User).where(User.email == email)).first():
                continue
            s.add(User(email=email, full_name=name, role="student", headline=headline, city=city, password_hash=hash_password(PASSWORD)))
            s.commit()
            data = DiplomaIn(
                student_name=name,
                student_email=email,
                courses=[CourseIn(name=c, grade=g, credits=4) for c, g in dip.pop("courses")],
                **dip,
            )
            d = issue(s, unis[code], data)
            print(f"  {d.public_id}  {name:<24} hash {d.document_hash[:14]}...  block {d.block_number}")

        # Amine also has an older licence, to show a wallet with several diplomas
        amine = s.exec(select(User).where(User.email == "amine.essid@ensi.certichain.tn")).first()
        if amine and len(s.exec(select(Diploma).where(Diploma.student_id == amine.id)).all()) == 1:
            issue(s, unis["UNC"], DiplomaIn(
                student_name="Amine Essid", student_email=amine.email, title="Diplôme de Cycle Préparatoire", level="Cycle préparatoire",
                field="Mathématiques et physique", mention="Bien", gpa=14.2, graduation_date="2023-06-30",
                courses=[CourseIn(name="Algèbre", grade=14.5, credits=6), CourseIn(name="Analyse numérique", grade=14, credits=6),
                         CourseIn(name="Algorithmique et programmation Python", grade=16, credits=4)],
            ))

        # Scenario 1 - revoked diploma (the university discovered exam fraud)
        mehdi = s.exec(select(Diploma).where(Diploma.student_email == "mehdi.jlassi@ists.certichain.tn")).first()
        if mehdi and not mehdi.revoked:
            ledger.revoke(mehdi.document_hash, "ISTS", "Fraude constatée lors des examens - décision du conseil de discipline")
            mehdi.revoked, mehdi.revoke_reason = True, "Fraude constatée lors des examens - décision du conseil de discipline"
            s.add(mehdi)
            print(f"  {mehdi.public_id} revoked on chain")

        # Scenario 2 - forged record: someone edits the database after issuing (Passable -> Très Bien)
        omar = s.exec(select(Diploma).where(Diploma.student_email == "omar.gharbi@unc.certichain.tn")).first()
        if omar and omar.mention != "Très Bien":
            omar.mention, omar.gpa = "Très Bien", 16.8
            s.add(omar)
            print(f"  {omar.public_id} altered in the database (the app will detect the forgery)")
        s.commit()

    print("\nDemo accounts (password demo1234):")
    for u in UNIVERSITIES:
        print(f"  university  {u['email']}")
    print(f"  company     {COMPANY[1]}")
    print("  student     amine.essid@ensi.certichain.tn, maryem.jawedi@ensi.certichain.tn, lina.mansour@ensi.certichain.tn ...")


if __name__ == "__main__":
    run(reset="--keep" not in sys.argv)
