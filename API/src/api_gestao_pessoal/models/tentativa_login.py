"""Tabela `tentativa_login`: limite de tentativas de login por origem."""

import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    Index,
    Integer,
    String,
    UniqueConstraint,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column

from api_gestao_pessoal.models.base import Base, CriadoAtualizadoMixin


class TentativaLogin(CriadoAtualizadoMixin, Base):
    """Tentativas de login de uma origem dentro da janela corrente.

    `chave_hash` é um HMAC do IP (nunca o IP); `janela_inicio_em` marca o
    começo da janela fixa, e `tentativas` conta as tentativas que ainda não
    foram devolvidas por um login bem-sucedido.
    """

    __tablename__ = "tentativa_login"
    __table_args__ = (
        UniqueConstraint("chave_hash"),
        CheckConstraint("tentativas >= 0", name="tentativas"),
        Index("ix_tentativa_login_janela_inicio_em", "janela_inicio_em"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid.uuid7
    )
    chave_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    tentativas: Mapped[int] = mapped_column(Integer(), nullable=False)
    janela_inicio_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
