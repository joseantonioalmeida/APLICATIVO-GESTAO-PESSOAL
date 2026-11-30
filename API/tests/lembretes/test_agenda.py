"""`GET /notificacoes/agenda`: avisos que o aplicativo agenda no aparelho."""

from http import HTTPStatus
from typing import Any

import httpx

from ..apoio.api import UsuarioTeste
from ..atividades.util import criar as criar_atividade
from ..importancias.util import criar as criar_importancia
from ..importancias.util import situacao
from .util import URL_NOTIFICACOES

URL_AGENDA = f"{URL_NOTIFICACOES}/agenda"


async def _agenda(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, **params: Any
) -> dict[str, Any]:
    r = await cliente.get(
        URL_AGENDA, params=params, headers=usuario.cabecalhos
    )
    assert r.status_code == HTTPStatus.OK, r.text
    return r.json()


async def test_exige_autenticacao(cliente: httpx.AsyncClient) -> None:
    r = await cliente.get(URL_AGENDA)
    assert r.status_code == HTTPStatus.UNAUTHORIZED


async def test_agenda_vazia(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    corpo = await _agenda(cliente, usuario)
    assert corpo["itens"] == []
    # Hoje é 13/10 09:00 em São Paulo; padrão de 7 dias.
    assert corpo["ate"].startswith("2026-10-20T12:00:00")


async def test_importancias_e_atividades_em_ordem(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    conta = await criar_importancia(
        cliente,
        usuario,
        nome="Conta de luz",
        data_compromisso="2026-10-15",
        horario="14:30",
        possui_despesa=True,
        valor_previsto="99.90",
    )
    aniversario = await criar_importancia(
        cliente, usuario, nome="Aniversário da mãe"
    )  # 20/10, sem horário: 09:00
    paga = await criar_importancia(cliente, usuario, nome="Já resolvida")
    r = await situacao(cliente, usuario, paga["id"], "CONCLUIDA")
    assert r.status_code == HTTPStatus.OK
    await criar_importancia(
        cliente, usuario, nome="Atrasada", data_compromisso="2026-10-12"
    )
    estudo = await criar_atividade(
        cliente, usuario, horario_inicial="10:00", horario_final="11:00"
    )  # hoje 10:00
    await criar_atividade(
        cliente,
        usuario,
        nome="Já começou",
        horario_inicial="08:00",
        horario_final="08:30",
    )
    await criar_atividade(
        cliente,
        usuario,
        nome="Caminhada",
        data="2026-10-14",
        horario_inicial="07:00",
        horario_final="07:30",
        repeticao={"periodicidade": "DIARIA"},
    )

    itens = (await _agenda(cliente, usuario))["itens"]
    resumo = [(i["tipo"], i["titulo"], i["quando"][:16]) for i in itens]
    caminhadas = [
        ("ATIVIDADE", "Hora da atividade: Caminhada", f"2026-10-{d}T10:00")
        for d in range(14, 21)
    ]
    assert resumo == [
        (
            "ATIVIDADE",
            "Hora da atividade: Estudar para a prova",
            "2026-10-13T13:00",
        ),
        *caminhadas[:2],
        ("IMPORTANCIA", "Lembrete: Conta de luz", "2026-10-15T17:30"),
        *caminhadas[2:],
        ("IMPORTANCIA", "Lembrete: Aniversário da mãe", "2026-10-20T12:00"),
    ]
    primeiro = itens[0]
    assert primeiro["referencia_id"] == estudo["id"]
    assert primeiro["data"] == "2026-10-13"
    assert primeiro["mensagem"] == (
        "Estudar para a prova — hoje, das 10:00 às 11:00."
    )
    assert primeiro["chave"].startswith(f"atividade:{estudo['id']}:")
    luz = itens[3]
    assert luz["referencia_id"] == conta["id"]
    assert luz["mensagem"] == (
        "Conta de luz — hoje (15/10/2026 às 14:30). Valor previsto: R$ 99,90."
    )
    assert luz["chave"].startswith("importancia:")
    assert luz["chave"].endswith(":1")
    assert itens[-1]["referencia_id"] == aniversario["id"]


async def test_janela_menor_e_reagendamento_muda_a_chave(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    imp = await criar_importancia(
        cliente, usuario, data_compromisso="2026-10-14"
    )
    # Janela de 1 dia: termina em 14/10 09:00, o instante do lembrete.
    (antes,) = (await _agenda(cliente, usuario, dias=1))["itens"]
    r = await cliente.patch(
        f"/api/v1/importancias/{imp['id']}",
        json={"horario": "18:00"},
        headers=usuario.cabecalhos,
    )
    assert r.status_code == HTTPStatus.OK, r.text
    # Às 18:00 fica fora da janela de 1 dia e dentro da de 2.
    assert (await _agenda(cliente, usuario, dias=1))["itens"] == []
    (depois,) = (await _agenda(cliente, usuario, dias=2))["itens"]
    assert antes["chave"] != depois["chave"]
    assert depois["quando"].startswith("2026-10-14T21:00:00")
    r = await cliente.get(
        URL_AGENDA, params={"dias": 0}, headers=usuario.cabecalhos
    )
    assert r.status_code == HTTPStatus.UNPROCESSABLE_ENTITY
