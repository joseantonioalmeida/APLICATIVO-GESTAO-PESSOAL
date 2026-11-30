"""Processador de lembretes: materialização antecipada e notificações.

Dono das próprias transações (uma por série e uma por lembrete), ao
contrário dos demais services. Ver arquitetura §8.6.3 e DEC-MV-20.

Também cria a notificação do sino no início de cada atividade pendente
(etapa 3), sem notificação retroativa: só atividades cadastradas antes do
início e cujo início ocorreu há no máximo `TOLERANCIA_ATIVIDADE`.
"""

import logging
import uuid
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import or_, select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from api_gestao_pessoal.models import (
    Atividade,
    Importancia,
    LembreteImportancia,
    Notificacao,
    SerieAtividade,
    SerieImportancia,
    Usuario,
)
from api_gestao_pessoal.models.enums import SituacaoLembrete
from api_gestao_pessoal.services import atividades, importancias
from api_gestao_pessoal.services.avisos import (
    descrever_prazo,
    formatar_reais,
    inicio_da_atividade,
    mensagem_atividade,
    montar_mensagem,
    montar_titulo,
    titulo_atividade,
)
from api_gestao_pessoal.services.situacao_importancia import (
    Movimentacao,
    concluida,
)
from api_gestao_pessoal.services.trava import ModoTrava, travar_usuario
from api_gestao_pessoal.tempo import ContextoUsuario, hoje_no_fuso

logger = logging.getLogger("api_gestao_pessoal.lembretes")

TOLERANCIA_ATIVIDADE = timedelta(minutes=10)

__all__ = [
    "TOLERANCIA_ATIVIDADE",
    "ResultadoCiclo",
    "descrever_prazo",
    "executar_ciclo",
    "formatar_reais",
    "montar_mensagem",
    "montar_titulo",
]


@dataclass(slots=True)
class ResultadoCiclo:
    """Contadores de um ciclo do processador."""

    ocorrencias_materializadas: int = 0
    enviados: int = 0
    cancelados: int = 0
    atividades_notificadas: int = 0
    falhas: int = 0
    falhos: set[uuid.UUID] = field(default_factory=set)


async def _materializar_antecipado(
    fabrica: async_sessionmaker[AsyncSession],
    agora: datetime,
    janela_dias: int,
    resultado: ResultadoCiclo,
) -> None:
    """Etapa 1: uma transação por série (todas têm lembrete automático)."""
    ontem = agora.date() - timedelta(days=1)
    async with fabrica() as sessao:
        alvos = (
            await sessao.execute(
                select(
                    SerieImportancia.id,
                    SerieImportancia.usuario_id,
                    Usuario.fuso_horario,
                )
                .join(Usuario, Usuario.id == SerieImportancia.usuario_id)
                .where(
                    or_(
                        SerieImportancia.data_final_repeticao.is_(None),
                        SerieImportancia.data_final_repeticao >= ontem,
                    )
                )
                .order_by(SerieImportancia.id)
            )
        ).all()
    for serie_id, usuario_id, nome_fuso in alvos:
        try:
            resultado.ocorrencias_materializadas += await _materializar_serie(
                fabrica, agora, janela_dias, (serie_id, usuario_id, nome_fuso)
            )
        except Exception:
            resultado.falhas += 1
            logger.exception("falha ao materializar a série %s", serie_id)


async def _materializar_serie(
    fabrica: async_sessionmaker[AsyncSession],
    agora: datetime,
    janela_dias: int,
    alvo: tuple[uuid.UUID, uuid.UUID, str],
) -> int:
    serie_id, usuario_id, nome_fuso = alvo
    fuso = ZoneInfo(nome_fuso)
    hoje = hoje_no_fuso(agora, fuso)
    contexto = ContextoUsuario(usuario_id, fuso, agora, hoje)
    async with fabrica() as sessao:
        await travar_usuario(sessao, usuario_id, ModoTrava.EXCLUSIVA)
        criadas = await importancias.materializar_janela_da_serie(
            sessao,
            contexto,
            serie_id,
            hoje,
            hoje + timedelta(days=janela_dias),
        )
        await sessao.commit()
    return criadas


async def _atualizar_condicional(  # noqa: PLR0913
    sessao: AsyncSession,
    lembrete: LembreteImportancia,
    *,
    para: SituacaoLembrete,
    agora: datetime,
) -> int:
    valores: dict[str, object] = {"situacao": para}
    if para == SituacaoLembrete.ENVIADO:
        valores["enviado_em"] = agora
    resultado = await sessao.execute(
        update(LembreteImportancia)
        .where(
            LembreteImportancia.id == lembrete.id,
            LembreteImportancia.situacao == SituacaoLembrete.PENDENTE,
            LembreteImportancia.versao_agendamento
            == lembrete.versao_agendamento,
        )
        .values(**valores)
    )
    return int(resultado.rowcount or 0)  # pyright: ignore[reportAttributeAccessIssue]


async def _processar(
    sessao: AsyncSession, lembrete: LembreteImportancia, agora: datetime
) -> SituacaoLembrete:
    """Processa um lembrete já travado; devolve o estado final."""
    linha = (
        await sessao.execute(
            select(Importancia, Usuario.fuso_horario, concluida())
            .join(Usuario, Usuario.id == Importancia.usuario_id)
            .outerjoin(
                Movimentacao, Movimentacao.importancia_id == Importancia.id
            )
            .where(Importancia.id == lembrete.importancia_id)
        )
    ).one()
    importancia, nome_fuso, esta_concluida = linha
    hoje = hoje_no_fuso(agora, ZoneInfo(nome_fuso))
    if (
        importancia.excluida_em is not None
        or esta_concluida
        or importancia.data_compromisso < hoje
    ):
        await _atualizar_condicional(
            sessao, lembrete, para=SituacaoLembrete.CANCELADO, agora=agora
        )
        return SituacaoLembrete.CANCELADO
    await sessao.execute(
        pg_insert(Notificacao)
        .values(
            id=uuid.uuid7(),
            usuario_id=lembrete.usuario_id,
            lembrete_id=lembrete.id,
            versao_agendamento=lembrete.versao_agendamento,
            titulo=montar_titulo(importancia.nome),
            mensagem=montar_mensagem(importancia, hoje),
        )
        .on_conflict_do_nothing(
            index_elements=["lembrete_id", "versao_agendamento"]
        )
    )
    linhas = await _atualizar_condicional(
        sessao, lembrete, para=SituacaoLembrete.ENVIADO, agora=agora
    )
    if linhas != 1:
        msg = "lembrete alterado durante o processamento"
        raise RuntimeError(msg)
    return SituacaoLembrete.ENVIADO


async def _processar_lembretes_vencidos(
    fabrica: async_sessionmaker[AsyncSession],
    agora: datetime,
    lote: int,
    resultado: ResultadoCiclo,
) -> None:
    """Etapa 2: uma transação por lembrete, com `SKIP LOCKED`."""
    for _ in range(lote):
        async with fabrica() as sessao:
            consulta = (
                select(LembreteImportancia)
                .where(
                    LembreteImportancia.situacao == SituacaoLembrete.PENDENTE,
                    LembreteImportancia.agendado_para <= agora,
                )
                .order_by(
                    LembreteImportancia.agendado_para, LembreteImportancia.id
                )
                .limit(1)
                .with_for_update(skip_locked=True)
            )
            if resultado.falhos:
                consulta = consulta.where(
                    LembreteImportancia.id.not_in(resultado.falhos)
                )
            lembrete = await sessao.scalar(consulta)
            if lembrete is None:
                return
            lembrete_id = lembrete.id
            try:
                final = await _processar(sessao, lembrete, agora)
                await sessao.commit()
            except Exception:
                await sessao.rollback()
                resultado.falhos.add(lembrete_id)
                resultado.falhas += 1
                logger.exception(
                    "falha ao processar o lembrete %s", lembrete_id
                )
                continue
            if final == SituacaoLembrete.ENVIADO:
                resultado.enviados += 1
            else:
                resultado.cancelados += 1


async def executar_ciclo(
    fabrica: async_sessionmaker[AsyncSession],
    relogio: Callable[[], datetime],
    *,
    lote: int,
    janela_dias: int,
) -> ResultadoCiclo:
    """Um ciclo completo: materialização antecipada e envio."""
    agora = relogio()
    resultado = ResultadoCiclo()
    await _materializar_antecipado(fabrica, agora, janela_dias, resultado)
    await _processar_lembretes_vencidos(fabrica, agora, lote, resultado)
    await _notificar_atividades(fabrica, agora, resultado)
    return resultado


async def _materializar_atividades_de_hoje(
    fabrica: async_sessionmaker[AsyncSession],
    agora: datetime,
    resultado: ResultadoCiclo,
) -> None:
    """Gera a ocorrência de hoje das séries de atividades (por usuário)."""
    ontem = agora.date() - timedelta(days=1)
    amanha = agora.date() + timedelta(days=1)
    async with fabrica() as sessao:
        alvos = (
            await sessao.execute(
                select(SerieAtividade.usuario_id, Usuario.fuso_horario)
                .join(Usuario, Usuario.id == SerieAtividade.usuario_id)
                .where(
                    SerieAtividade.data_referencia <= amanha,
                    or_(
                        SerieAtividade.data_final_repeticao.is_(None),
                        SerieAtividade.data_final_repeticao >= ontem,
                    ),
                )
                .distinct()
                .order_by(SerieAtividade.usuario_id)
            )
        ).all()
    for usuario_id, nome_fuso in alvos:
        hoje = hoje_no_fuso(agora, ZoneInfo(nome_fuso))
        try:
            async with fabrica() as sessao:
                await travar_usuario(sessao, usuario_id, ModoTrava.EXCLUSIVA)
                await atividades.materializar_janela(
                    sessao, usuario_id, hoje, hoje
                )
                await sessao.commit()
        except Exception:
            resultado.falhas += 1
            logger.exception(
                "falha ao materializar atividades do usuário %s", usuario_id
            )


async def _notificar_atividades(
    fabrica: async_sessionmaker[AsyncSession],
    agora: datetime,
    resultado: ResultadoCiclo,
) -> None:
    """Etapa 3: notificação no início de cada atividade pendente."""
    await _materializar_atividades_de_hoje(fabrica, agora, resultado)
    try:
        resultado.atividades_notificadas += await _inserir_avisos_atividades(
            fabrica, agora
        )
    except Exception:
        resultado.falhas += 1
        logger.exception("falha ao notificar o início de atividades")


def _aviso_devido(
    atividade: Atividade, inicio: datetime, agora: datetime
) -> bool:
    """Início recente (dentro da tolerância) e cadastro anterior a ele."""
    return (
        agora - TOLERANCIA_ATIVIDADE < inicio <= agora
        and atividade.criado_em < inicio
    )


async def _inserir_avisos_atividades(
    fabrica: async_sessionmaker[AsyncSession], agora: datetime
) -> int:
    """Insere as notificações devidas; devolve quantas eram novas.

    A unicidade `(atividade_id, atividade_inicio)` impede duplicatas entre
    ciclos e processos concorrentes; mudar o horário gera um novo aviso.
    """
    async with fabrica() as sessao:
        candidatas = (
            await sessao.execute(
                select(Atividade, Usuario.fuso_horario)
                .join(Usuario, Usuario.id == Atividade.usuario_id)
                .where(
                    Atividade.excluida_em.is_(None),
                    Atividade.concluida_em.is_(None),
                    Atividade.data_atividade.between(
                        agora.date() - timedelta(days=1),
                        agora.date() + timedelta(days=1),
                    ),
                )
            )
        ).all()
        linhas: list[dict[str, object]] = []
        for atividade, nome_fuso in candidatas:
            inicio = inicio_da_atividade(atividade, ZoneInfo(nome_fuso))
            if not _aviso_devido(atividade, inicio, agora):
                continue
            linhas.append({
                "id": uuid.uuid7(),
                "usuario_id": atividade.usuario_id,
                "atividade_id": atividade.id,
                "atividade_inicio": inicio,
                "titulo": titulo_atividade(atividade.nome),
                "mensagem": mensagem_atividade(atividade),
            })
        if not linhas:
            return 0
        inseridas = await sessao.execute(
            pg_insert(Notificacao)
            .values(linhas)
            .on_conflict_do_nothing(
                index_elements=["atividade_id", "atividade_inicio"]
            )
            .returning(Notificacao.id)
        )
        quantidade = len(inseridas.all())
        await sessao.commit()
    return quantidade
