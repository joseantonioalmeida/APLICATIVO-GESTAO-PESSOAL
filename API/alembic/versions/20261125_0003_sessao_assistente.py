"""Assistente de voz: tabela `sessao_assistente` (etapa 1).

Guarda o rascunho temporário de uma conversa de cadastro. Migração
aditiva e reversível; não altera as tabelas existentes.

Revision ID: 0003
Revises: 0002
Create Date: 2026-11-25 12:00:00.000000

"""

from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0003"
down_revision: Union[str, Sequence[str], None] = "0002"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "sessao_assistente",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("usuario_id", sa.Uuid(), nullable=False),
        sa.Column(
            "etapa",
            sa.Enum(
                "COLETANDO",
                "REVISAO",
                "CONCLUIDA",
                "CANCELADA",
                name="etapa",
                native_enum=False,
                create_constraint=True,
                length=10,
            ),
            server_default=sa.text("'COLETANDO'"),
            nullable=False,
        ),
        sa.Column(
            "versao", sa.Integer(), server_default=sa.text("1"), nullable=False
        ),
        sa.Column("rascunho", sa.JSON(), nullable=False),
        sa.Column("historico", sa.JSON(), nullable=False),
        sa.Column("mensagem", sa.String(length=500), nullable=False),
        sa.Column("campo_pendente", sa.String(length=30), nullable=True),
        sa.Column("atividade_id", sa.Uuid(), nullable=True),
        sa.Column("expira_em", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "criado_em",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "atualizado_em",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "versao >= 1", name=op.f("ck_sessao_assistente_versao")
        ),
        sa.ForeignKeyConstraint(
            ["atividade_id"],
            ["atividade.id"],
            name=op.f("fk_sessao_assistente_atividade_id_atividade"),
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["usuario_id"],
            ["usuario.id"],
            name=op.f("fk_sessao_assistente_usuario_id_usuario"),
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_sessao_assistente")),
    )
    op.create_index(
        op.f("ix_sessao_assistente_usuario_id_criado_em"),
        "sessao_assistente",
        ["usuario_id", "criado_em"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f("ix_sessao_assistente_usuario_id_criado_em"),
        table_name="sessao_assistente",
    )
    op.drop_table("sessao_assistente")
