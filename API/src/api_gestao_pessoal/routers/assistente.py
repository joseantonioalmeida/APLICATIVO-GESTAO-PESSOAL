"""Endpoints da assistente de voz (etapa 1: atividades por texto)."""

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Request, Response

from api_gestao_pessoal.database import SessaoDep
from api_gestao_pessoal.dependencias import ContextoDep, sem_cache
from api_gestao_pessoal.erros import CodigoErro, ErroNegocio
from api_gestao_pessoal.schemas.assistente import (
    RespostaEntrada,
    SessaoAssistenteResposta,
)
from api_gestao_pessoal.services.assistente import conversa
from api_gestao_pessoal.services.assistente.interpretador import (
    Interpretador,
)

router = APIRouter(
    prefix="/assistente",
    tags=["assistente"],
    dependencies=[Depends(sem_cache)],
)


def obter_interpretador(request: Request) -> Interpretador:
    """Interpretador criado no `lifespan` (None sem ANTHROPIC_API_KEY)."""
    interpretador = getattr(request.app.state, "interpretador", None)
    if interpretador is None:
        raise ErroNegocio(CodigoErro.ASSISTENTE_INDISPONIVEL)
    return interpretador


InterpretadorDep = Annotated[Interpretador, Depends(obter_interpretador)]


@router.post("/sessoes", status_code=201)
async def iniciar_sessao(
    sessao: SessaoDep,
    contexto: ContextoDep,
    _interpretador: InterpretadorDep,
) -> SessaoAssistenteResposta:
    resposta = await conversa.iniciar(sessao, contexto)
    await sessao.commit()
    return resposta


@router.post("/sessoes/{sessao_id}/respostas")
async def responder(
    sessao_id: uuid.UUID,
    dados: RespostaEntrada,
    sessao: SessaoDep,
    contexto: ContextoDep,
    interpretador: InterpretadorDep,
) -> SessaoAssistenteResposta:
    resposta = await conversa.responder(
        sessao, contexto, sessao_id, dados, interpretador
    )
    await sessao.commit()
    return resposta


@router.delete("/sessoes/{sessao_id}", status_code=204)
async def cancelar_sessao(
    sessao_id: uuid.UUID, sessao: SessaoDep, contexto: ContextoDep
) -> Response:
    await conversa.cancelar(sessao, contexto, sessao_id)
    await sessao.commit()
    return Response(status_code=204)
