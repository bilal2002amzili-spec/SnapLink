"""Application FastAPI et routes HTTP."""

import logging
import re
import secrets
import string
from datetime import datetime
from pathlib import Path
from typing import Annotated

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, RedirectResponse
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest
from pydantic import BaseModel, HttpUrl
from sqlalchemy import text, update
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from snaplink.config import get_settings
from snaplink.db import Link, get_session
from snaplink.logs import setup_logging
from snaplink.metrics import MetricsMiddleware

ALPHABET = string.ascii_letters + string.digits
CODE_LENGTH = 8
CODE_PATTERN = re.compile(rf"[A-Za-z0-9]{{{CODE_LENGTH}}}")
MAX_ATTEMPTS = 5
INDEX_PAGE = Path(__file__).parent / "index.html"

setup_logging(get_settings().log_level)
logger = logging.getLogger("snaplink")

app = FastAPI(title="SnapLink")
app.add_middleware(MetricsMiddleware)

DbSession = Annotated[Session, Depends(get_session)]


class LinkCreate(BaseModel):
    url: HttpUrl  # n'accepte que http et https


class LinkCreated(BaseModel):
    code: str
    short_url: str
    url: str


class LinkStats(BaseModel):
    code: str
    url: str
    clicks: int
    created_at: datetime


def valid_code(code: str) -> str:
    if not CODE_PATTERN.fullmatch(code):
        raise HTTPException(404, "Lien introuvable")
    return code


Code = Annotated[str, Depends(valid_code)]


def generate_code() -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(CODE_LENGTH))


@app.get("/", include_in_schema=False)
def index() -> FileResponse:
    return FileResponse(INDEX_PAGE)


@app.get("/health/live")
def live() -> dict[str, str]:
    return {"status": "ok", "version": get_settings().app_version}


@app.get("/health/ready")
def ready(session: DbSession) -> dict[str, str]:
    try:
        session.execute(text("SELECT 1"))
    except SQLAlchemyError as error:
        logger.warning("Base de données injoignable")
        raise HTTPException(503, "Base de données injoignable") from error
    return {"status": "ok"}


@app.get("/metrics", include_in_schema=False)
def metrics(request: Request) -> Response:
    # L'Ingress ajoute toujours cet en-tête : les métriques restent internes au cluster.
    if "x-forwarded-host" in request.headers:
        raise HTTPException(404, "Not Found")
    return Response(generate_latest(), headers={"Content-Type": CONTENT_TYPE_LATEST})


@app.post("/links", status_code=201)
def create_link(body: LinkCreate, request: Request, session: DbSession) -> LinkCreated:
    url = str(body.url)
    for _ in range(MAX_ATTEMPTS):
        code = generate_code()
        session.add(Link(code=code, url=url))
        try:
            session.commit()
        except IntegrityError:  # code déjà utilisé : on en tire un autre
            session.rollback()
            continue
        base_url = get_settings().public_url or str(request.base_url)
        return LinkCreated(
            code=code, short_url=f"{base_url.rstrip('/')}/{code}", url=url
        )
    raise HTTPException(503, "Impossible de générer un code, réessayez")


@app.get("/links/{code}/stats")
def link_stats(code: Code, session: DbSession) -> LinkStats:
    link = session.get(Link, code)
    if link is None:
        raise HTTPException(404, "Lien introuvable")
    return LinkStats(
        code=link.code, url=link.url, clicks=link.clicks, created_at=link.created_at
    )


# Déclarée en dernier pour ne pas masquer les routes fixes.
@app.get("/{code}", status_code=302, response_class=RedirectResponse)
def follow_link(code: Code, session: DbSession) -> RedirectResponse:
    # L'incrément est fait par PostgreSQL : aucun clic perdu en cas d'accès simultanés.
    url = session.scalar(
        update(Link)
        .where(Link.code == code)
        .values(clicks=Link.clicks + 1)
        .returning(Link.url)
    )
    if url is None:
        raise HTTPException(404, "Lien introuvable")
    session.commit()
    # Sans cache, chaque visite repasse par SnapLink et est comptée.
    return RedirectResponse(url, status_code=302, headers={"Cache-Control": "no-store"})
