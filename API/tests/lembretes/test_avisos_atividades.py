"""Notificação do sino no início das atividades (processador, etapa 3).

O processador só avisa atividades cadastradas antes do início; como
`criado_em` vem do relógio do banco, estes testes usam o instante real.
"""

from datetime import UTC, date, datetime, time, timedelta
from http import HTTPStatus
from typing import Any
from zoneinfo import ZoneInfo

import httpx
import pytest
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from api_gestao_pessoal.services.processamento_lembretes import (
    TOLERANCIA_ATIVIDADE,
)

from ..apoio.api import UsuarioTeste
from ..apoio.relogio import RelogioFixo
from ..atividades.util import criar
from .util import ciclo, consultar, listar_notificacoes

FUSO = ZoneInfo("America/Sao_Paulo")


@pytest.fixture
def relogio() -> RelogioFixo:
    return RelogioFixo(datetime.now(UTC).replace(microsecond=0))


def _horario_futuro(relogio: RelogioFixo, minutos: int) -> tuple[date, time]:
    """Data e horário locais `minutos` à frente, sem cruzar a meia-noite."""
    alvo = (relogio.agora() + timedelta(minutes=minutos)).astimezone(FUSO)
    if alvo.hour >= 23:  # noqa: PLR2004
        alvo = (alvo + timedelta(days=1)).replace(hour=8, minute=0)
    return alvo.date(), alvo.time().replace(second=0, microsecond=0)


async def _atividade_futura(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    relogio: RelogioFixo,
    **campos: Any,
) -> tuple[dict, datetime]:
    dia, inicio = _horario_futuro(relogio, 30)
    fim = (datetime.combine(dia, inicio) + timedelta(minutes=30)).time()
    atividade = await criar(
        cliente,
        usuario,
        data=dia.isoformat(),
        horario_inicial=inicio.strftime("%H:%M"),
        horario_final=fim.strftime("%H:%M"),
        **campos,
    )
    instante = datetime.combine(dia, inicio, tzinfo=FUSO).astimezone(UTC)
    return atividade, instante


def _ir_para(relogio: RelogioFixo, instante: datetime) -> None:
    relogio.avancar(instante - relogio.agora())


async def test_avisa_no_inicio_uma_unica_vez(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
) -> None:
    atividade, inicio = await _atividade_futura(cliente, usuario, relogio)
    _ir_para(relogio, inicio - timedelta(minutes=1))
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 0
    _ir_para(relogio, inicio)
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 1
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 0

    (item,) = (await listar_notificacoes(cliente, usuario))["itens"]
    hora = atividade["horario_inicial"]
    assert item["tipo"] == "ATIVIDADE"
    assert item["importancia"] is None
    assert item["atividade"] == {
        "id": atividade["id"],
        "data": atividade["data"],
        "disponivel": True,
    }
    assert item["titulo"] == "Hora da atividade: Estudar para a prova"
    assert item["mensagem"] == (
        f"Estudar para a prova — hoje, das {hora} às "
        f"{atividade['horario_final']}."
    )


async def test_concluida_ou_excluida_nao_avisa(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
) -> None:
    concluida, inicio = await _atividade_futura(cliente, usuario, relogio)
    excluida, _ = await _atividade_futura(
        cliente, usuario, relogio, nome="Atividade que sai"
    )
    r = await cliente.put(
        f"/api/v1/atividades/{concluida['id']}/situacao",
        json={"situacao": "CONCLUIDA"},
        headers=usuario.cabecalhos,
    )
    assert r.status_code == HTTPStatus.OK, r.text
    r = await cliente.delete(
        f"/api/v1/atividades/{excluida['id']}", headers=usuario.cabecalhos
    )
    assert r.status_code == HTTPStatus.NO_CONTENT, r.text
    _ir_para(relogio, inicio)
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 0


async def test_cadastrada_depois_do_inicio_nao_avisa(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
) -> None:
    """Registrar algo que já começou não dispara aviso retroativo."""
    inicio = (relogio.agora() - timedelta(minutes=2)).astimezone(FUSO)
    fim = inicio + timedelta(minutes=30)
    if fim.date() != inicio.date():
        pytest.skip("perto da meia-noite: o intervalo mudaria o dia")
    await criar(
        cliente,
        usuario,
        data=inicio.date().isoformat(),
        horario_inicial=inicio.strftime("%H:%M"),
        horario_final=fim.strftime("%H:%M"),
    )
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 0


async def test_processador_parado_nao_avisa_depois_da_tolerancia(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
) -> None:
    _, inicio = await _atividade_futura(cliente, usuario, relogio)
    _ir_para(relogio, inicio + TOLERANCIA_ATIVIDADE + timedelta(minutes=1))
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 0


async def test_mudar_horario_gera_novo_aviso(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
    banco_migrado: str,
) -> None:
    atividade, inicio = await _atividade_futura(cliente, usuario, relogio)
    antes = relogio.agora()
    _ir_para(relogio, inicio)
    await ciclo(fabrica, relogio)
    _ir_para(relogio, antes)  # o token do usuário expiraria
    novo = (inicio + timedelta(minutes=5)).astimezone(FUSO)
    fim = novo + timedelta(minutes=30)
    if fim.date() != novo.date():
        pytest.skip("perto da meia-noite: o novo intervalo mudaria o dia")
    r = await cliente.patch(
        f"/api/v1/atividades/{atividade['id']}",
        json={
            "horario_inicial": novo.strftime("%H:%M"),
            "horario_final": fim.strftime("%H:%M"),
            "confirmar_sobreposicao": True,
        },
        headers=usuario.cabecalhos,
    )
    assert r.status_code == HTTPStatus.OK, r.text
    _ir_para(relogio, novo.astimezone(UTC))
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 1
    assert consultar(
        banco_migrado,
        "SELECT count(*) FROM notificacao WHERE atividade_id IS NOT NULL",
    ) == [(2,)]


async def test_serie_diaria_avisa_a_ocorrencia_do_dia(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    fabrica: async_sessionmaker[AsyncSession],
    relogio: RelogioFixo,
    banco_migrado: str,
) -> None:
    """A ocorrência de amanhã nunca foi consultada; o processador a gera."""
    _, inicio = await _atividade_futura(
        cliente, usuario, relogio, repeticao={"periodicidade": "DIARIA"}
    )
    _ir_para(relogio, inicio + timedelta(days=1))
    assert (await ciclo(fabrica, relogio)).atividades_notificadas == 1
    assert consultar(
        banco_migrado,
        "SELECT count(*) FROM atividade WHERE numero_ocorrencia = 2",
    ) == [(1,)]
