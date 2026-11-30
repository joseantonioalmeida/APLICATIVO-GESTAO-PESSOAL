"""Endpoints de notificações (F9)."""

import uuid
from typing import Annotated

from fastapi import APIRouter, Query

from api_gestao_pessoal.database import SessaoDep
from api_gestao_pessoal.dependencias import ContextoDep
from api_gestao_pessoal.schemas.comum import Pagina
from api_gestao_pessoal.schemas.notificacao import (
    AgendaResposta,
    NaoLidasResposta,
    NotificacaoItem,
)
from api_gestao_pessoal.services import avisos, notificacoes
from api_gestao_pessoal.services.paginacao import (
    LIMITE_MAXIMO,
    LIMITE_PADRAO,
)

router = APIRouter(prefix="/notificacoes", tags=["notificações"])

# Rota estática antes das rotas com `{id}` (arquitetura §9).


@router.get("")
async def listar_notificacoes(
    sessao: SessaoDep,
    contexto: ContextoDep,
    limite: Annotated[int, Query(ge=1, le=LIMITE_MAXIMO)] = LIMITE_PADRAO,
    cursor: Annotated[str | None, Query()] = None,
) -> Pagina[NotificacaoItem]:
    return await notificacoes.listar(
        sessao, contexto, limite=limite, cursor=cursor
    )


@router.get("/nao-lidas")
async def notificacoes_nao_lidas(
    sessao: SessaoDep, contexto: ContextoDep
) -> NaoLidasResposta:
    return await notificacoes.contar_nao_lidas(sessao, contexto)


@router.get("/agenda")
async def agenda_de_avisos(
    sessao: SessaoDep,
    contexto: ContextoDep,
    dias: Annotated[int, Query(ge=1, le=31)] = avisos.DIAS_AGENDA,
) -> AgendaResposta:
    """Avisos futuros para o aplicativo agendar no aparelho."""
    resposta = await avisos.agenda(sessao, contexto, dias)
    await sessao.commit()  # a consulta materializa ocorrências
    return resposta


@router.post("/{notificacao_id}/leitura")
async def marcar_como_lida(
    notificacao_id: uuid.UUID, sessao: SessaoDep, contexto: ContextoDep
) -> NotificacaoItem:
    resposta = await notificacoes.marcar_lida(sessao, contexto, notificacao_id)
    await sessao.commit()
    return resposta
