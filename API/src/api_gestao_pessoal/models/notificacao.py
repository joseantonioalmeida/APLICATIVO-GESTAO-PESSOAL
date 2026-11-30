"""Tabela `notificacao`: notificação interna do sino (tabela 12).

Origem exclusiva: o lembrete de uma importância (`lembrete_id` e
`versao_agendamento`) ou o início de uma atividade (`atividade_id` e
`atividade_inicio`).
"""

import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    String,
    UniqueConstraint,
    Uuid,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from api_gestao_pessoal.models.base import Base


class Notificacao(Base):
    """Conteúdo de um envio, preservado por versão do agendamento."""

    __tablename__ = "notificacao"
    __table_args__ = (
        UniqueConstraint("lembrete_id", "versao_agendamento"),
        UniqueConstraint("atividade_id", "atividade_inicio"),
        CheckConstraint(
            "(lembrete_id IS NOT NULL AND versao_agendamento IS NOT NULL "
            "AND atividade_id IS NULL AND atividade_inicio IS NULL) OR "
            "(lembrete_id IS NULL AND versao_agendamento IS NULL "
            "AND atividade_id IS NOT NULL AND atividade_inicio IS NOT NULL)",
            name="origem",
        ),
        ForeignKeyConstraint(
            ["lembrete_id", "usuario_id"],
            ["lembrete_importancia.id", "lembrete_importancia.usuario_id"],
            ondelete="RESTRICT",
        ),
        ForeignKeyConstraint(
            ["atividade_id", "usuario_id"],
            ["atividade.id", "atividade.usuario_id"],
            ondelete="RESTRICT",
        ),
        Index(
            "ix_notificacao_usuario_lida_criada",
            "usuario_id",
            "lida_em",
            "criada_em",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid.uuid7
    )
    usuario_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("usuario.id", ondelete="RESTRICT"),
        nullable=False,
    )
    lembrete_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    versao_agendamento: Mapped[int | None] = mapped_column(
        Integer(), nullable=True
    )
    atividade_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    atividade_inicio: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    titulo: Mapped[str] = mapped_column(String(120), nullable=False)
    mensagem: Mapped[str] = mapped_column(String(500), nullable=False)
    criada_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    lida_em: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
