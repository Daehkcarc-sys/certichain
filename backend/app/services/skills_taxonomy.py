"""Bilingual (FR/EN) skill taxonomy.

Used in two ways:
1. as the offline fallback when no LLM is reachable (keyword matching), and
2. to normalise what the LLM returns, so search results are comparable.
"""
import re
import unicodedata

# key -> labels + keywords (lowercase, accents removed at match time)
TAXONOMY: dict[str, dict] = {
    "ai": {
        "fr": "Intelligence artificielle",
        "en": "Artificial intelligence",
        "keywords": [
            "intelligence artificielle", "artificial intelligence", "ia", "ai", "machine learning",
            "apprentissage automatique", "deep learning", "apprentissage profond", "reseaux de neurones",
            "neural network", "nlp", "traitement automatique du langage", "natural language processing",
            "vision par ordinateur", "computer vision", "llm", "chatbot", "reinforcement learning",
            "apprentissage par renforcement", "tensorflow", "pytorch", "ml",
        ],
    },
    "data": {
        "fr": "Science des données",
        "en": "Data science",
        "keywords": [
            "data science", "data scientist", "data analyst", "science des donnees", "big data", "analyse de donnees", "data analysis",
            "statistique", "statistics", "data mining", "fouille de donnees", "visualisation de donnees",
            "data visualization", "business intelligence", "power bi", "spark", "hadoop", "data engineer",
            "entrepot de donnees", "data warehouse",
        ],
    },
    "cybersecurity": {
        "fr": "Cybersécurité",
        "en": "Cybersecurity",
        "keywords": [
            "cybersecurite", "cybersecurity", "cyber security", "securite informatique", "securite des reseaux",
            "network security", "information security", "securite des systemes", "cryptographie", "cryptography",
            "pentest", "test d'intrusion", "penetration testing", "ethical hacking", "forensic", "soc",
            "iso 27001", "securite", "security", "malware", "phishing", "pki",
        ],
    },
    "blockchain": {
        "fr": "Blockchain",
        "en": "Blockchain",
        "keywords": ["blockchain", "smart contract", "contrats intelligents", "solidity", "ethereum", "web3", "polygon", "hyperledger"],
    },
    "mobile": {
        "fr": "Développement mobile",
        "en": "Mobile development",
        "keywords": [
            "developpement mobile", "mobile development", "application mobile", "mobile app", "android",
            "ios", "flutter", "kotlin", "swift", "react native",
        ],
    },
    "web": {
        "fr": "Développement web",
        "en": "Web development",
        "keywords": [
            "developpement web", "web development", "technologies web", "web technologies", "javascript",
            "typescript", "react", "angular", "vue.js", "node.js", "html", "css", "frontend", "backend",
            "full stack", "fullstack", "spring boot", "django", "fastapi", "php", "laravel", "api rest", "rest api",
        ],
    },
    "cloud_devops": {
        "fr": "Cloud et DevOps",
        "en": "Cloud & DevOps",
        "keywords": [
            "cloud", "devops", "docker", "kubernetes", "aws", "azure", "gcp", "ci/cd", "integration continue",
            "continuous integration", "virtualisation", "virtualization", "microservices", "terraform",
        ],
    },
    "networks": {
        "fr": "Réseaux et télécoms",
        "en": "Networks & telecom",
        "keywords": [
            "reseaux informatiques", "computer networks", "administration reseau", "reseaux et protocoles", "reseaux locaux", "reseaux mobiles", "networking", "telecom", "telecommunications", "cisco", "ccna",
            "5g", "routage", "routing", "tcp/ip", "sdn", "wireless", "sans fil",
        ],
    },
    "software_engineering": {
        "fr": "Génie logiciel",
        "en": "Software engineering",
        "keywords": [
            "genie logiciel", "software engineering", "uml", "architecture logicielle", "software architecture",
            "design patterns", "patrons de conception", "agile", "scrum", "tests logiciels", "software testing",
            "qualite logicielle", "programmation orientee objet", "object oriented", "java", "c++", "python",
            "algorithmique", "algorithms", "structures de donnees", "data structures",
        ],
    },
    "databases": {
        "fr": "Bases de données",
        "en": "Databases",
        "keywords": ["bases de donnees", "base de donnees", "database", "databases", "sql", "nosql", "mongodb", "postgresql", "oracle", "mysql"],
    },
    "embedded_iot": {
        "fr": "Systèmes embarqués et IoT",
        "en": "Embedded systems & IoT",
        "keywords": [
            "systemes embarques", "embedded", "iot", "internet des objets", "internet of things",
            "microcontroleur", "microcontroller", "arduino", "raspberry", "temps reel", "real time", "fpga", "robotique", "robotics",
        ],
    },
    "management": {
        "fr": "Gestion de projet et management",
        "en": "Project management & business",
        "keywords": [
            "gestion de projet", "project management", "management", "entrepreneuriat", "entrepreneurship",
            "finance", "marketing", "comptabilite", "accounting", "economie", "economics", "soft skills",
            "leadership",
        ],
    },
    "math_optimization": {
        "fr": "Mathématiques et optimisation",
        "en": "Mathematics & optimisation",
        "keywords": [
            "recherche operationnelle", "operations research", "optimisation", "optimization", "probabilites",
            "probability", "analyse numerique", "numerical analysis", "mathematiques", "mathematics", "algebre", "algebra",
        ],
    },
}


def strip_accents(text: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", text) if unicodedata.category(c) != "Mn").lower()


_PATTERNS = {
    key: [re.compile(r"(?<![a-z0-9])" + re.escape(k) + r"s?(?![a-z0-9])") for k in v["keywords"]]
    for key, v in TAXONOMY.items()
}


def detect(text: str) -> dict[str, list[str]]:
    """Returns {category: [matched keywords]} found in a free text."""
    norm = strip_accents(text)
    found: dict[str, list[str]] = {}
    for key, patterns in _PATTERNS.items():
        hits = [p.pattern for p in patterns if p.search(norm)]
        if hits:
            found[key] = [TAXONOMY[key]["keywords"][i] for i, p in enumerate(patterns) if p.search(norm)]
    return found


def label(key: str, lang: str = "fr") -> str:
    entry = TAXONOMY.get(key)
    if not entry:
        return key
    return entry["en" if lang == "en" else "fr"]


def to_category(name: str) -> str | None:
    """Maps a free skill name (e.g. returned by the LLM) to a taxonomy key."""
    norm = strip_accents(name)
    for key, entry in TAXONOMY.items():
        if norm in (strip_accents(entry["fr"]), strip_accents(entry["en"]), key):
            return key
    hits = detect(name)
    if hits:
        # the category with the longest keyword match is the most specific one
        return max(hits.items(), key=lambda kv: max(len(k) for k in kv[1]))[0]
    return None
