"""Auxiliares dos testes da assistente: roteiro do interpretador e HTTP."""

from http import HTTPStatus
from typing import Any

import httpx

from api_gestao_pessoal.schemas.assistente import (
    AcaoFala,
    CamposFala,
    IntencaoFala,
    Interpretacao,
)
from api_gestao_pessoal.services.assistente.interpretador import (
    EntradaInterpretacao,
)

from ..apoio.api import UsuarioTeste

URL = "/api/v1/assistente/sessoes"
AMANHA = "2026-10-14"


def fala(
    acao: AcaoFala = AcaoFala.INFORMAR,
    *,
    intencao: IntencaoFala = IntencaoFala.ATIVIDADE,
    sugestao: str | None = None,
    **campos: Any,
) -> Interpretacao:
    """Interpretação sintética; campos omitidos ficam nulos."""
    vazios = dict.fromkeys(CamposFala.model_fields)
    return Interpretacao(
        intencao=intencao,
        acao=acao,
        campos=CamposFala.model_validate(vazios | campos),
        categoria_sugerida=sugestao,
    )


class InterpretadorRoteiro:
    """Devolve as interpretações programadas, na ordem, e guarda os pedidos."""

    def __init__(self) -> None:
        self.roteiro: list[Interpretacao] = []
        self.pedidos: list[EntradaInterpretacao] = []

    def programar(self, *interpretacoes: Interpretacao) -> None:
        self.roteiro.extend(interpretacoes)

    async def interpretar(
        self, entrada: EntradaInterpretacao
    ) -> Interpretacao:
        self.pedidos.append(entrada)
        return self.roteiro.pop(0)


async def iniciar(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> dict[str, Any]:
    resposta = await cliente.post(URL, headers=usuario.cabecalhos)
    assert resposta.status_code == HTTPStatus.CREATED, resposta.text
    return resposta.json()


async def responder(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    estado: dict[str, Any],
    texto: str,
    *,
    esperado: int = HTTPStatus.OK,
) -> dict[str, Any]:
    """Envia a fala do turno lido em `estado`; devolve o novo estado."""
    resposta = await cliente.post(
        f"{URL}/{estado['id']}/respostas",
        json={"texto": texto, "versao": estado["versao"]},
        headers=usuario.cabecalhos,
    )
    assert resposta.status_code == esperado, resposta.text
    return resposta.json()


async def atividades_do_dia(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, data: str
) -> list[dict[str, Any]]:
    resposta = await cliente.get(
        "/api/v1/atividades",
        params={"data": data},
        headers=usuario.cabecalhos,
    )
    assert resposta.status_code == HTTPStatus.OK, resposta.text
    return resposta.json()["itens"]
