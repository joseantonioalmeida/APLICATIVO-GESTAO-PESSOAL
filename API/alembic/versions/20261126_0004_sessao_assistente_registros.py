"""Assistente de voz: registros de importância e movimentação (etapa 3).

A conversa passa a cadastrar importâncias, receitas e despesas; a sessão
guarda o registro criado, com no máximo um registro por conversa.
Migração aditiva e reversível.

Revision ID: 0004
Revises: 0003
Create Date: 2026-11-26 12:00:00.000000

"""

from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0004"
down_revision: Union[str, Sequence[str], None] = "0003"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

TABELA = "sessao_assistente"


def upgrade() -> None:
    op.add_column(
        TABELA, sa.Column("importancia_id", sa.Uuid(), nullable=True)
    )
    op.add_column(
        TABELA, sa.Column("movimentacao_id", sa.Uuid(), nullable=True)
    )
    op.create_foreign_key(
        op.f("fk_sessao_assistente_importancia_id_importancia"),
        TABELA,
        "importancia",
        ["importancia_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_foreign_key(
        op.f("fk_sessao_assistente_movimentacao_id_movimentacao_financeira"),
        TABELA,
        "movimentacao_financeira",
        ["movimentacao_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_check_constraint(
        op.f("ck_sessao_assistente_registro_unico"),
        TABELA,
        "num_nonnulls(atividade_id, importancia_id, movimentacao_id) <= 1",
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f("ck_sessao_assistente_registro_unico"), TABELA, type_="check"
    )
    op.drop_constraint(
        op.f("fk_sessao_assistente_movimentacao_id_movimentacao_financeira"),
        TABELA,
        type_="foreignkey",
    )
    op.drop_constraint(
        op.f("fk_sessao_assistente_importancia_id_importancia"),
        TABELA,
        type_="foreignkey",
    )
    op.drop_column(TABELA, "movimentacao_id")
    op.drop_column(TABELA, "importancia_id")
