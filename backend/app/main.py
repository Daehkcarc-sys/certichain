"""CertiChain API - run with:  uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload"""
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import settings
from .db import init_db
from .routers import ai, auth, insights, student, system, university, verify

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    yield


app = FastAPI(
    title=settings.app_name,
    version="1.0.0",
    description="Issue diplomas, anchor their SHA-256 fingerprint on Ethereum/Polygon, share them by QR code, "
    "verify them, and search verified skills with a free LLM.",
    lifespan=lifespan,
)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

for r in (auth.router, insights.router, university.router, student.router, verify.router, ai.router, system.router):
    app.include_router(r)
