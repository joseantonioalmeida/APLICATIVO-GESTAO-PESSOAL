"""Limite de tentativas de login: tabela `tentativa_login`.

Guarda, por origem (HMAC do IP), quantas tentativas de login foram feitas
na janela corrente. Migração aditiva e reversível; não altera as tabelas
existentes.

Revision ID: 0006
Revises: 0005
Create Date: 2026-11-30 12:00:00.000000

"""

from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0006"
down_revision: Union[str, Sequence[str], None] = "0005"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "tentativa_login",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("chave_hash", sa.String(length=64), nullable=False),
        sa.Column("tentativas", sa.Integer(), nullable=False),
        sa.Column(
            "janela_inicio_em", sa.DateTime(timezone=True), nullable=False
        ),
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
            "tentativas >= 0", name=op.f("ck_tentativa_login_tentativas")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_tentativa_login")),
        sa.UniqueConstraint(
            "chave_hash", name=op.f("uq_tentativa_login_chave_hash")
        ),
    )
    op.create_index(
        op.f("ix_tentativa_login_janela_inicio_em"),
        "tentativa_login",
        ["janela_inicio_em"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f("ix_tentativa_login_janela_inicio_em"),
        table_name="tentativa_login",
    )
    op.drop_table("tentativa_login")
