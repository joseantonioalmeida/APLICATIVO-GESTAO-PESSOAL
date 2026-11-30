"""Notificações automáticas de importâncias e atividades.

- Importâncias: o lembrete passa a ser automático (no dia, no horário do
  compromisso ou às 09:00). As colunas de configuração da série deixam de
  existir e as importâncias pendentes e futuras recebem o lembrete.
- Atividades: a notificação do sino pode ter origem no início de uma
  atividade (`atividade_id`, `atividade_inicio`).

O `downgrade` remove as notificações de atividades (não há como
representá-las no esquema anterior) e devolve as colunas da série vazias
(lembrete desativado na geração de novas ocorrências).

Revision ID: 0005
Revises: 0004
Create Date: 2026-11-27 12:00:00.000000

"""

import uuid
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0005"
down_revision: Union[str, Sequence[str], None] = "0004"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

# Instante automático de cada importância e se ela está pendente.
_PENDENTES_FUTURAS = """
SELECT i.id, i.usuario_id, COALESCE(i.horario, TIME '09:00') AS horario,
       timezone(u.fuso_horario,
                i.data_compromisso + COALESCE(i.horario, TIME '09:00'))
           AS agendado,
       l.id AS lembrete_id
FROM importancia i
JOIN usuario u ON u.id = i.usuario_id
LEFT JOIN lembrete_importancia l ON l.importancia_id = i.id
WHERE i.excluida_em IS NULL
  AND i.concluida_manualmente_em IS NULL
  AND NOT EXISTS (
      SELECT 1 FROM movimentacao_financeira m
      WHERE m.importancia_id = i.id AND m.excluida_em IS NULL
  )
  AND timezone(u.fuso_horario,
               i.data_compromisso + COALESCE(i.horario, TIME '09:00'))
      > now()
"""


def _lembretes_automaticos() -> None:
    conexao = op.get_bind()
    linhas = conexao.execute(sa.text(_PENDENTES_FUTURAS)).all()
    for imp_id, usuario_id, horario, agendado, lembrete_id in linhas:
        if lembrete_id is None:
            conexao.execute(
                sa.text(
                    "INSERT INTO lembrete_importancia (id, usuario_id, "
                    "importancia_id, antecedencia_dias, horario, "
                    "agendado_para, versao_agendamento, situacao) VALUES "
                    "(:id, :usuario, :imp, 0, :horario, :agendado, 1, "
                    "'PENDENTE')"
                ),
                {
                    "id": uuid.uuid7(),
                    "usuario": usuario_id,
                    "imp": imp_id,
                    "horario": horario,
                    "agendado": agendado,
                },
            )
            continue
        # Nova versão só quando a programação muda (ou estava desativada).
        conexao.execute(
            sa.text(
                "UPDATE lembrete_importancia SET antecedencia_dias = 0, "
                "horario = :horario, agendado_para = :agendado, "
                "versao_agendamento = versao_agendamento + 1, "
                "situacao = 'PENDENTE', enviado_em = NULL, "
                "atualizado_em = now() "
                "WHERE id = :id AND (antecedencia_dias <> 0 "
                "OR horario <> :horario OR agendado_para <> :agendado "
                "OR situacao <> 'PENDENTE')"
            ),
            {"id": lembrete_id, "horario": horario, "agendado": agendado},
        )


def upgrade() -> None:
    op.drop_constraint(
        op.f("ck_serie_importancia_lembrete_par"),
        "serie_importancia",
        type_="check",
    )
    op.drop_constraint(
        op.f("ck_serie_importancia_lembrete_antecedencia"),
        "serie_importancia",
        type_="check",
    )
    op.drop_column("serie_importancia", "lembrete_antecedencia_dias")
    op.drop_column("serie_importancia", "lembrete_horario")

    op.create_unique_constraint(
        op.f("uq_atividade_id_usuario_id"), "atividade", ["id", "usuario_id"]
    )
    op.alter_column("notificacao", "lembrete_id", nullable=True)
    op.alter_column("notificacao", "versao_agendamento", nullable=True)
    op.add_column(
        "notificacao", sa.Column("atividade_id", sa.Uuid(), nullable=True)
    )
    op.add_column(
        "notificacao",
        sa.Column(
            "atividade_inicio", sa.DateTime(timezone=True), nullable=True
        ),
    )
    op.create_foreign_key(
        op.f("fk_notificacao_atividade_id_atividade"),
        "notificacao",
        "atividade",
        ["atividade_id", "usuario_id"],
        ["id", "usuario_id"],
        ondelete="RESTRICT",
    )
    op.create_unique_constraint(
        op.f("uq_notificacao_atividade_id_atividade_inicio"),
        "notificacao",
        ["atividade_id", "atividade_inicio"],
    )
    op.create_check_constraint(
        op.f("ck_notificacao_origem"),
        "notificacao",
        "(lembrete_id IS NOT NULL AND versao_agendamento IS NOT NULL "
        "AND atividade_id IS NULL AND atividade_inicio IS NULL) OR "
        "(lembrete_id IS NULL AND versao_agendamento IS NULL "
        "AND atividade_id IS NOT NULL AND atividade_inicio IS NOT NULL)",
    )
    _lembretes_automaticos()


def downgrade() -> None:
    op.execute("DELETE FROM notificacao WHERE atividade_id IS NOT NULL")
    op.drop_constraint(
        op.f("ck_notificacao_origem"), "notificacao", type_="check"
    )
    op.drop_constraint(
        op.f("uq_notificacao_atividade_id_atividade_inicio"),
        "notificacao",
        type_="unique",
    )
    op.drop_constraint(
        op.f("fk_notificacao_atividade_id_atividade"),
        "notificacao",
        type_="foreignkey",
    )
    op.drop_column("notificacao", "atividade_inicio")
    op.drop_column("notificacao", "atividade_id")
    op.alter_column("notificacao", "versao_agendamento", nullable=False)
    op.alter_column("notificacao", "lembrete_id", nullable=False)
    op.drop_constraint(
        op.f("uq_atividade_id_usuario_id"), "atividade", type_="unique"
    )

    op.add_column(
        "serie_importancia",
        sa.Column(
            "lembrete_antecedencia_dias", sa.SmallInteger(), nullable=True
        ),
    )
    op.add_column(
        "serie_importancia",
        sa.Column("lembrete_horario", sa.Time(), nullable=True),
    )
    op.create_check_constraint(
        op.f("ck_serie_importancia_lembrete_par"),
        "serie_importancia",
        "(lembrete_antecedencia_dias IS NULL) = (lembrete_horario IS NULL)",
    )
    op.create_check_constraint(
        op.f("ck_serie_importancia_lembrete_antecedencia"),
        "serie_importancia",
        "lembrete_antecedencia_dias IS NULL OR "
        "lembrete_antecedencia_dias IN (0, 1, 3, 7)",
    )
