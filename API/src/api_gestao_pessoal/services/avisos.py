"""Avisos de atividades e importâncias: textos e agenda do aparelho.

Os mesmos títulos e mensagens servem ao sino (gerados pelo processador de
lembretes) e às notificações que o aplicativo agenda no aparelho a partir
de `GET /notificacoes/agenda`. Assim, o aviso do aparelho e o do sino
saem no mesmo instante e com o mesmo conteúdo.
"""

from datetime import date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from api_gestao_pessoal.models import (
    Atividade,
    Importancia,
    LembreteImportancia,
    SerieImportancia,
)
from api_gestao_pessoal.models.enums import SituacaoLembrete
from api_gestao_pessoal.schemas.notificacao import (
    AgendaResposta,
    AvisoAgendado,
    TipoAviso,
)
from api_gestao_pessoal.services import atividades, importancias
from api_gestao_pessoal.services.trava import ModoTrava, travar_usuario
from api_gestao_pessoal.tempo import ContextoUsuario, instante_local

DIAS_AGENDA = 7
LIMITE_AGENDA = 300


# --------------------------------------------------------------------------
# Textos
# --------------------------------------------------------------------------


def formatar_reais(valor: Decimal) -> str:
    """`Decimal("1234.5")` -> `"R$ 1.234,50"`."""
    texto = f"{valor.quantize(Decimal('0.01')):,.2f}"
    return "R$ " + texto.replace(",", "X").replace(".", ",").replace("X", ".")


def descrever_prazo(dias: int) -> str:
    """`hoje`, `amanhã` ou `em X dias`."""
    if dias <= 0:
        return "hoje"
    if dias == 1:
        return "amanhã"
    return f"em {dias} dias"


def montar_titulo(nome: str) -> str:
    """Título congelado no envio (§8.6.4)."""
    return f"Lembrete: {nome}"


def montar_mensagem(importancia: Importancia, hoje: date) -> str:
    """Mensagem congelada no envio (§8.6.4)."""
    quando = importancia.data_compromisso.strftime("%d/%m/%Y")
    if importancia.horario is not None:
        quando += f" às {importancia.horario.strftime('%H:%M')}"
    prazo = descrever_prazo((importancia.data_compromisso - hoje).days)
    texto = f"{importancia.nome} — {prazo} ({quando})."
    if importancia.possui_despesa and importancia.valor_previsto is not None:
        texto += (
            f" Valor previsto: {formatar_reais(importancia.valor_previsto)}."
        )
    return texto


def titulo_atividade(nome: str) -> str:
    """Título do aviso de início de uma atividade."""
    return f"Hora da atividade: {nome}"


def mensagem_atividade(atividade: Atividade) -> str:
    """Mensagem do aviso de início de uma atividade."""
    inicio = atividade.horario_inicial.strftime("%H:%M")
    fim = atividade.horario_final.strftime("%H:%M")
    return f"{atividade.nome} — hoje, das {inicio} às {fim}."


def inicio_da_atividade(atividade: Atividade, fuso: ZoneInfo) -> datetime:
    """Instante UTC do início planejado da atividade no fuso do usuário."""
    return instante_local(
        atividade.data_atividade, atividade.horario_inicial, fuso
    )


def chave_importancia(lembrete: LembreteImportancia) -> str:
    """Identifica uma programação do lembrete (muda a cada reagendamento)."""
    return f"importancia:{lembrete.id}:{lembrete.versao_agendamento}"


def chave_atividade(atividade: Atividade, inicio: datetime) -> str:
    """Identifica o início de uma atividade (muda se o horário mudar)."""
    return f"atividade:{atividade.id}:{int(inicio.timestamp())}"


# --------------------------------------------------------------------------
# Agenda do aparelho
# --------------------------------------------------------------------------


async def _materializar(
    sessao: AsyncSession, contexto: ContextoUsuario, fim: date
) -> None:
    """Gera as ocorrências das séries que caem na janela da agenda."""
    hoje = contexto.hoje
    series = (
        await sessao.scalars(
            select(SerieImportancia.id).where(
                SerieImportancia.usuario_id == contexto.usuario_id
            )
        )
    ).all()
    for serie_id in series:
        await importancias.materializar_janela_da_serie(
            sessao, contexto, serie_id, hoje, fim
        )
    await atividades.materializar_janela(
        sessao, contexto.usuario_id, hoje, fim
    )
    await sessao.flush()


async def _avisos_de_importancias(
    sessao: AsyncSession, contexto: ContextoUsuario, ate: datetime
) -> list[AvisoAgendado]:
    linhas = (
        await sessao.execute(
            select(LembreteImportancia, Importancia)
            .join(
                Importancia,
                Importancia.id == LembreteImportancia.importancia_id,
            )
            .where(
                LembreteImportancia.usuario_id == contexto.usuario_id,
                LembreteImportancia.situacao == SituacaoLembrete.PENDENTE,
                LembreteImportancia.agendado_para > contexto.agora,
                LembreteImportancia.agendado_para <= ate,
                Importancia.excluida_em.is_(None),
            )
            .order_by(LembreteImportancia.agendado_para)
            .limit(LIMITE_AGENDA)
        )
    ).all()
    avisos: list[AvisoAgendado] = []
    for lembrete, imp in linhas:
        dia = lembrete.agendado_para.astimezone(contexto.fuso).date()
        avisos.append(
            AvisoAgendado(
                chave=chave_importancia(lembrete),
                tipo=TipoAviso.IMPORTANCIA,
                referencia_id=imp.id,
                data=imp.data_compromisso,
                titulo=montar_titulo(imp.nome),
                mensagem=montar_mensagem(imp, dia),
                quando=lembrete.agendado_para,
            )
        )
    return avisos


async def _avisos_de_atividades(
    sessao: AsyncSession, contexto: ContextoUsuario, ate: datetime
) -> list[AvisoAgendado]:
    linhas = (
        await sessao.scalars(
            select(Atividade)
            .where(
                Atividade.usuario_id == contexto.usuario_id,
                Atividade.excluida_em.is_(None),
                Atividade.concluida_em.is_(None),
                Atividade.data_atividade.between(
                    contexto.hoje, ate.astimezone(contexto.fuso).date()
                ),
            )
            .order_by(Atividade.data_atividade, Atividade.horario_inicial)
        )
    ).all()
    avisos: list[AvisoAgendado] = []
    for atividade in linhas:
        inicio = inicio_da_atividade(atividade, contexto.fuso)
        if not contexto.agora < inicio <= ate:
            continue
        avisos.append(
            AvisoAgendado(
                chave=chave_atividade(atividade, inicio),
                tipo=TipoAviso.ATIVIDADE,
                referencia_id=atividade.id,
                data=atividade.data_atividade,
                titulo=titulo_atividade(atividade.nome),
                mensagem=mensagem_atividade(atividade),
                quando=inicio,
            )
        )
    return avisos


async def agenda(
    sessao: AsyncSession, contexto: ContextoUsuario, dias: int = DIAS_AGENDA
) -> AgendaResposta:
    """Avisos futuros dos próximos `dias` (mais próximos primeiro).

    Materializa as séries da janela (por isso exige a trava EXCLUSIVA e
    o commit do router).
    """
    await travar_usuario(sessao, contexto.usuario_id, ModoTrava.EXCLUSIVA)
    ate = contexto.agora + timedelta(days=dias)
    await _materializar(sessao, contexto, contexto.hoje + timedelta(days=dias))
    itens = await _avisos_de_importancias(sessao, contexto, ate)
    itens += await _avisos_de_atividades(sessao, contexto, ate)
    itens.sort(key=lambda a: (a.quando, a.chave))
    return AgendaResposta(itens=itens[:LIMITE_AGENDA], ate=ate)
