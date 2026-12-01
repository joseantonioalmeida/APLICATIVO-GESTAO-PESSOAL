"""Saldo acumulado (9.2.9): o dinheiro de um mês não some na virada.

O saldo do mês continua sendo receitas − despesas daquele mês. O saldo
anterior soma tudo o que foi recebido e pago ANTES do mês, e o saldo
acumulado (anterior + do mês) é o que realmente sobra. Relógio fixo:
hoje = 2026-10-13.
"""

from http import HTTPStatus

import httpx

from ..apoio.api import UsuarioTeste, criar_usuario
from .util import BASE, despesa, receita, resumo


async def painel(cliente: httpx.AsyncClient, usuario: UsuarioTeste) -> dict:
    r = await cliente.get(
        "/api/v1/painel/financeiro", headers=usuario.cabecalhos
    )
    assert r.status_code == HTTPStatus.OK, r.text
    return r.json()["mes"]


async def test_saldo_do_mes_anterior_e_somado_ao_do_mes_atual(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    """R$ 1.000 em setembro + R$ 200 em outubro = R$ 1.200 em outubro."""
    await receita(
        cliente, usuario, valor="1000", data_movimentacao="2026-09-10"
    )
    await receita(
        cliente, usuario, valor="200", data_movimentacao="2026-10-05"
    )

    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["saldo"] == "200.00"  # resultado de outubro isolado
    assert outubro["saldo_anterior"] == "1000.00"
    assert outubro["saldo_acumulado"] == "1200.00"

    setembro = await resumo(cliente, usuario, "2026-09")
    assert setembro["saldo_anterior"] == "0.00"
    assert setembro["saldo_acumulado"] == "1000.00"


async def test_mes_sem_movimento_herda_o_saldo_inteiro(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    """R$ 8.000 em agosto e nada depois: o dinheiro continua lá."""
    await receita(
        cliente, usuario, valor="8000", data_movimentacao="2026-08-20"
    )

    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["receitas"] == "0.00"
    assert outubro["despesas"] == "0.00"
    assert outubro["saldo"] == "0.00"
    assert outubro["saldo_anterior"] == "8000.00"
    assert outubro["saldo_acumulado"] == "8000.00"

    setembro = await resumo(cliente, usuario, "2026-09")
    assert setembro["saldo_acumulado"] == "8000.00"

    hoje = await painel(cliente, usuario)
    assert hoje["saldo"] == "0.00"
    assert hoje["saldo_anterior"] == "8000.00"
    assert hoje["saldo_acumulado"] == "8000.00"


async def test_saldo_anterior_pode_ser_negativo(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    await despesa(
        cliente, usuario, valor="300", data_movimentacao="2026-08-10"
    )
    await receita(
        cliente, usuario, valor="100", data_movimentacao="2026-10-02"
    )

    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["saldo_anterior"] == "-300.00"
    assert outubro["saldo"] == "100.00"
    assert outubro["saldo_acumulado"] == "-200.00"


async def test_acumula_varios_meses_e_confere_com_o_painel(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    await receita(
        cliente, usuario, valor="2450.75", data_movimentacao="2026-07-05"
    )
    await despesa(
        cliente, usuario, valor="1230.40", data_movimentacao="2026-07-20"
    )
    await receita(
        cliente, usuario, valor="500", data_movimentacao="2026-09-01"
    )
    await despesa(
        cliente, usuario, valor="99.90", data_movimentacao="2026-10-03"
    )

    # 2450,75 − 1230,40 + 500 = 1720,35 antes de outubro.
    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["saldo_anterior"] == "1720.35"
    assert outubro["saldo"] == "-99.90"
    assert outubro["saldo_acumulado"] == "1620.45"

    # O Início (painel) mostra os mesmos números do Financeiro (4.3.1).
    p = await painel(cliente, usuario)
    for campo in ("saldo", "saldo_anterior", "saldo_acumulado"):
        assert p[campo] == outubro[campo]


async def test_centavos_exatos_no_saldo_anterior(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    await receita(
        cliente, usuario, valor="0.10", data_movimentacao="2026-09-01"
    )
    await receita(
        cliente, usuario, valor="0.20", data_movimentacao="2026-09-02"
    )
    await despesa(
        cliente, usuario, valor="0.10", data_movimentacao="2026-09-03"
    )

    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["saldo_anterior"] == "0.20"
    assert outubro["saldo_acumulado"] == "0.20"


async def test_lancamento_excluido_deixa_de_ser_herdado(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    mov = await receita(
        cliente, usuario, valor="1000", data_movimentacao="2026-09-10"
    )
    await receita(cliente, usuario, valor="50", data_movimentacao="2026-08-10")
    assert (await resumo(cliente, usuario, "2026-10"))[
        "saldo_acumulado"
    ] == "1050.00"

    r = await cliente.delete(
        f"{BASE}/movimentacoes/{mov['id']}", headers=usuario.cabecalhos
    )
    assert r.status_code == HTTPStatus.NO_CONTENT
    assert (await resumo(cliente, usuario, "2026-10"))[
        "saldo_acumulado"
    ] == "50.00"


async def test_mudar_a_data_do_lancamento_muda_o_saldo_herdado(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    mov = await receita(
        cliente, usuario, valor="400", data_movimentacao="2026-10-02"
    )
    assert (await resumo(cliente, usuario, "2026-10"))[
        "saldo_anterior"
    ] == "0.00"

    r = await cliente.patch(
        f"{BASE}/movimentacoes/{mov['id']}",
        json={"data_movimentacao": "2026-09-15"},
        headers=usuario.cabecalhos,
    )
    assert r.status_code == HTTPStatus.OK, r.text

    outubro = await resumo(cliente, usuario, "2026-10")
    assert outubro["saldo"] == "0.00"
    assert outubro["saldo_anterior"] == "400.00"
    assert outubro["saldo_acumulado"] == "400.00"
    setembro = await resumo(cliente, usuario, "2026-09")
    assert setembro["saldo_acumulado"] == "400.00"


async def test_mes_futuro_herda_tudo_o_que_ja_foi_registrado(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    await receita(
        cliente, usuario, valor="1000", data_movimentacao="2026-09-10"
    )
    await despesa(
        cliente, usuario, valor="150", data_movimentacao="2026-10-03"
    )

    dezembro = await resumo(cliente, usuario, "2026-12")
    assert dezembro["saldo"] == "0.00"
    assert dezembro["saldo_anterior"] == "850.00"
    assert dezembro["saldo_acumulado"] == "850.00"


async def test_saldo_anterior_e_isolado_por_usuario(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste
) -> None:
    outro = await criar_usuario(cliente)
    await receita(cliente, outro, valor="9999", data_movimentacao="2026-09-10")
    await receita(cliente, usuario, valor="10", data_movimentacao="2026-09-10")

    meu = await resumo(cliente, usuario, "2026-10")
    assert meu["saldo_anterior"] == "10.00"
    assert meu["saldo_acumulado"] == "10.00"
