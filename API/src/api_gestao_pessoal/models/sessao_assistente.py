"""Tabela `sessao_assistente`: conversa da assistente de voz (etapa 1).

Guarda o rascunho temporário de um cadastro feito por conversa. A
gravação definitiva reaproveita o serviço de atividades; esta tabela não
substitui nenhuma regra do cadastro manual.
"""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    JSON,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Uuid,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from api_gestao_pessoal.models.base import Base, CriadoAtualizadoMixin
from api_gestao_pessoal.models.enums import EtapaAssistente, tipo_enum


class SessaoAssistente(CriadoAtualizadoMixin, Base):
    """Sessão curta de conversa, sempre de um único usuário."""

    __tablename__ = "sessao_assistente"
    __table_args__ = (
        CheckConstraint("versao >= 1", name="versao"),
        # No máximo um registro gravado por conversa.
        CheckConstraint(
            "num_nonnulls(atividade_id, importancia_id, movimentacao_id) <= 1",
            name="registro_unico",
        ),
        Index(None, "usuario_id", "criado_em"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid.uuid7
    )
    usuario_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("usuario.id", ondelete="RESTRICT"),
        nullable=False,
    )
    etapa: Mapped[EtapaAssistente] = mapped_column(
        tipo_enum(EtapaAssistente, "etapa", 10),
        server_default=text("'COLETANDO'"),
        nullable=False,
    )
    # Número do turno: muda a cada resposta processada. O cliente envia o
    # número que leu, e uma confirmação só vale para o resumo lido.
    versao: Mapped[int] = mapped_column(
        Integer(), server_default=text("1"), nullable=False
    )
    rascunho: Mapped[dict[str, Any]] = mapped_column(JSON(), nullable=False)
    historico: Mapped[list[dict[str, str]]] = mapped_column(
        JSON(), nullable=False
    )
    mensagem: Mapped[str] = mapped_column(String(500), nullable=False)
    campo_pendente: Mapped[str | None] = mapped_column(
        String(30), nullable=True
    )
    atividade_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("atividade.id", ondelete="RESTRICT"),
        nullable=True,
    )
    importancia_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("importancia.id", ondelete="RESTRICT"),
        nullable=True,
    )
    movimentacao_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("movimentacao_financeira.id", ondelete="RESTRICT"),
        nullable=True,
    )
    expira_em: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
