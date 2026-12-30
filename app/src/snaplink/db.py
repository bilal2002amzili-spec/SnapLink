"""Connexion à PostgreSQL et modèle de données."""

from collections.abc import Iterator
from datetime import datetime

from sqlalchemy import BigInteger, DateTime, String, Text, create_engine, func
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column

from snaplink.config import get_settings

engine = create_engine(
    get_settings().database_url.get_secret_value(),
    pool_pre_ping=True,  # remplace les connexions coupées, par ex. après un redémarrage
    connect_args={"connect_timeout": 3},
)


class Base(DeclarativeBase):
    pass


class Link(Base):
    __tablename__ = "links"

    code: Mapped[str] = mapped_column(String(8), primary_key=True)
    url: Mapped[str] = mapped_column(Text)
    clicks: Mapped[int] = mapped_column(BigInteger, server_default="0")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


def get_session() -> Iterator[Session]:
    with Session(engine) as session:
        yield session
