"""Application settings, read from environment variables or a .env file."""
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

BASE_DIR = Path(__file__).resolve().parent.parent


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=BASE_DIR / ".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "CertiChain API"
    database_url: str = f"sqlite:///{(BASE_DIR / 'certichain.db').as_posix()}"
    jwt_secret: str = "change-me-in-production-certichain-2026"
    jwt_expire_hours: int = 72

    # Blockchain ----------------------------------------------------------
    # auto: use the Hardhat/Polygon node if reachable, else a simulated ledger
    # node: always use the node (fail loudly if it is down)
    # mock: always use the simulated ledger (tests, offline demo)
    chain_mode: str = "auto"
    chain_rpc_url: str = "http://127.0.0.1:8545"
    deployment_file: str = str(BASE_DIR / "app" / "chain" / "deployment.json")
    # Only for a public testnet: key of the wallet that signs for the universities.
    # On the local Hardhat node, accounts are unlocked so no key is needed.
    university_private_key: str = ""
    explorer_tx_url: str = ""  # e.g. https://amoy.polygonscan.com/tx/

    # LLM (free options) ----------------------------------------------------
    # ollama  : local Llama through Ollama (http://localhost:11434), free and offline
    # openai  : any OpenAI-compatible API (Groq free tier with Llama, OpenRouter, LM Studio...)
    # rules   : no LLM, built-in skill taxonomy (always available, used as fallback)
    llm_provider: str = "ollama"
    ollama_url: str = "http://localhost:11434"
    ollama_model: str = "llama3.2:3b"
    ollama_embed_model: str = "nomic-embed-text"
    openai_base_url: str = "https://api.groq.com/openai/v1"
    openai_api_key: str = ""
    openai_model: str = "llama-3.1-8b-instant"
    llm_timeout_seconds: float = 60.0

    # Public URL put inside QR codes. Empty = use the URL the app called.
    public_base_url: str = ""
    share_link_days: int = 30


settings = Settings()
