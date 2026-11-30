"""Limite de tentativas de login por IP (5 em 15 minutos por padrão)."""

import asyncio
import re
from collections.abc import AsyncIterator
from datetime import timedelta
from http import HTTPStatus

import httpx
import pytest
from fastapi import FastAPI

from api_gestao_pessoal.dependencias import obter_relogio
from api_gestao_pessoal.erros import CodigoErro
from api_gestao_pessoal.main import criar_app
from api_gestao_pessoal.services.limite_login import (
    ORIGEM_DESCONHECIDA,
    normalizar_origem,
)
from api_gestao_pessoal.settings import Settings

from ..apoio.esquema import consultar
from ..apoio.identidade import (
    SENHA_PADRAO,
    URL_LOGIN,
    codigo_de_erro,
    registrar,
)
from ..apoio.relogio import RelogioFixo
from ..conftest import FabricaCliente
from .conftest import Ambiente

LIMITE = 5
JANELA_S = 900
SENHA_ERRADA = "senha-errada-999"
CABECALHO_IP = "X-Teste-IP"


async def login(
    cliente: httpx.AsyncClient,
    email: str,
    senha: str,
    ip: str | None = None,
) -> httpx.Response:
    cabecalhos = {} if ip is None else {CABECALHO_IP: ip}
    return await cliente.post(
        URL_LOGIN,
        json={"email": email, "senha": senha},
        headers=cabecalhos,
    )


async def errar(
    cliente: httpx.AsyncClient, email: str, vezes: int, ip: str | None = None
) -> None:
    for _ in range(vezes):
        r = await login(cliente, email, SENHA_ERRADA, ip)
        assert r.status_code == HTTPStatus.UNAUTHORIZED, r.text


async def test_sexta_tentativa_e_bloqueada_mesmo_com_a_senha_certa(
    ambiente: Ambiente,
) -> None:
    usuario = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, usuario["email"], LIMITE)

    resposta = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)

    assert resposta.status_code == HTTPStatus.TOO_MANY_REQUESTS
    assert codigo_de_erro(resposta) == CodigoErro.LOGIN_TENTATIVAS_EXCEDIDAS
    assert resposta.headers["Retry-After"] == str(JANELA_S)
    assert "access_token" not in resposta.text


async def test_bloqueio_vale_para_qualquer_e_mail_da_mesma_origem(
    ambiente: Ambiente,
) -> None:
    alvo = await registrar(ambiente.cliente)
    outro = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, alvo["email"], LIMITE)

    resposta = await login(ambiente.cliente, outro["email"], SENHA_PADRAO)

    assert resposta.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_e_mail_inexistente_tambem_consome_o_limite(
    ambiente: Ambiente,
) -> None:
    for _ in range(LIMITE):
        r = await login(ambiente.cliente, "ninguem@exemplo.com", SENHA_ERRADA)
        assert r.status_code == HTTPStatus.UNAUTHORIZED

    r = await login(ambiente.cliente, "ninguem@exemplo.com", SENHA_ERRADA)

    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_login_correto_nao_consome_o_limite(
    ambiente: Ambiente,
) -> None:
    usuario = await registrar(ambiente.cliente)
    for _ in range(LIMITE * 3):
        r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)
        assert r.status_code == HTTPStatus.OK

    await errar(ambiente.cliente, usuario["email"], LIMITE)
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)

    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_login_correto_no_meio_nao_zera_as_falhas(
    ambiente: Ambiente,
) -> None:
    """Quem tem conta própria não apaga as falhas com logins válidos."""
    usuario = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, usuario["email"], LIMITE - 1)
    ok = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)
    assert ok.status_code == HTTPStatus.OK

    await errar(ambiente.cliente, usuario["email"], 1)  # 5ª falha na janela
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)

    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_retry_after_diminui_e_a_janela_recomeca(
    ambiente: Ambiente,
) -> None:
    usuario = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, usuario["email"], LIMITE)

    ambiente.relogio.avancar(timedelta(seconds=300))
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)
    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS
    assert r.headers["Retry-After"] == str(JANELA_S - 300)

    ambiente.relogio.avancar(timedelta(seconds=JANELA_S - 300))
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)
    assert r.status_code == HTTPStatus.OK
    # A contagem recomeçou: de novo 5 erros antes do bloqueio.
    await errar(ambiente.cliente, usuario["email"], LIMITE)
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)
    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_tentativas_simultaneas_nao_passam_do_limite(
    ambiente: Ambiente,
) -> None:
    usuario = await registrar(ambiente.cliente)

    respostas = await asyncio.gather(
        *(
            login(ambiente.cliente, usuario["email"], SENHA_ERRADA)
            for _ in range(LIMITE * 2 + 2)
        )
    )

    codigos = sorted(r.status_code for r in respostas)
    assert codigos.count(HTTPStatus.UNAUTHORIZED) == LIMITE
    assert codigos.count(HTTPStatus.TOO_MANY_REQUESTS) == LIMITE + 2


async def test_so_o_hmac_da_origem_e_guardado(ambiente: Ambiente) -> None:
    usuario = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, usuario["email"], 2)

    linhas = consultar(
        ambiente.banco,
        "SELECT chave_hash, tentativas FROM tentativa_login",
    )

    assert len(linhas) == 1
    chave, tentativas = linhas[0]
    assert re.fullmatch(r"[0-9a-f]{64}", chave)
    assert "127.0.0.1" not in chave
    assert tentativas == 2


async def test_linhas_antigas_sao_apagadas(ambiente: Ambiente) -> None:
    usuario = await registrar(ambiente.cliente)
    await errar(ambiente.cliente, usuario["email"], 1)
    assert consultar(ambiente.banco, "SELECT 1 FROM tentativa_login")

    ambiente.relogio.avancar(timedelta(seconds=JANELA_S * 3))
    r = await login(ambiente.cliente, usuario["email"], SENHA_PADRAO)

    assert r.status_code == HTTPStatus.OK
    # Só resta a linha da tentativa atual (janela nova, contagem devolvida).
    linhas = consultar(
        ambiente.banco, "SELECT tentativas FROM tentativa_login"
    )
    assert linhas == [(0,)]


# ----------------------------------------------------- IP pelo cabeçalho
@pytest.fixture
async def cliente_proxy(
    settings_teste: Settings,
    banco_migrado: str,
    relogio: RelogioFixo,
    criar_cliente: FabricaCliente,
) -> AsyncIterator[httpx.AsyncClient]:
    """App atrás de proxy: o IP vem do cabeçalho `X-Teste-IP`."""
    settings = settings_teste.model_copy(
        update={"IP_CLIENTE_CABECALHO": CABECALHO_IP}
    )
    app: FastAPI = criar_app(settings)
    app.dependency_overrides[obter_relogio] = lambda: relogio
    async with criar_cliente(app) as cliente:
        yield cliente


async def test_origens_diferentes_tem_limites_independentes(
    cliente_proxy: httpx.AsyncClient, banco_migrado: str
) -> None:
    usuario = await registrar(cliente_proxy)
    await errar(cliente_proxy, usuario["email"], LIMITE, ip="203.0.113.10")

    bloqueada = await login(
        cliente_proxy, usuario["email"], SENHA_PADRAO, ip="203.0.113.10"
    )
    livre = await login(
        cliente_proxy, usuario["email"], SENHA_PADRAO, ip="203.0.113.11"
    )

    assert bloqueada.status_code == HTTPStatus.TOO_MANY_REQUESTS
    assert livre.status_code == HTTPStatus.OK


async def test_ipv6_da_mesma_rede_64_divide_o_limite(
    cliente_proxy: httpx.AsyncClient,
) -> None:
    usuario = await registrar(cliente_proxy)
    await errar(cliente_proxy, usuario["email"], LIMITE, ip="2001:db8:0:1::1")

    mesma_rede = await login(
        cliente_proxy, usuario["email"], SENHA_PADRAO, ip="2001:db8:0:1::ffff"
    )
    outra_rede = await login(
        cliente_proxy, usuario["email"], SENHA_PADRAO, ip="2001:db8:0:2::1"
    )

    assert mesma_rede.status_code == HTTPStatus.TOO_MANY_REQUESTS
    assert outra_rede.status_code == HTTPStatus.OK


async def test_so_o_primeiro_ip_do_cabecalho_vale(
    cliente_proxy: httpx.AsyncClient,
) -> None:
    usuario = await registrar(cliente_proxy)
    await errar(
        cliente_proxy,
        usuario["email"],
        LIMITE,
        ip="203.0.113.20, 198.51.100.7",
    )

    mesmo = await login(
        cliente_proxy, usuario["email"], SENHA_PADRAO, ip="203.0.113.20"
    )

    assert mesmo.status_code == HTTPStatus.TOO_MANY_REQUESTS


async def test_cabecalho_ausente_usa_o_endereco_da_conexao(
    cliente_proxy: httpx.AsyncClient,
) -> None:
    usuario = await registrar(cliente_proxy)

    await errar(cliente_proxy, usuario["email"], LIMITE)  # sem cabeçalho
    r = await login(cliente_proxy, usuario["email"], SENHA_PADRAO)

    assert r.status_code == HTTPStatus.TOO_MANY_REQUESTS


@pytest.mark.parametrize(
    ("entrada", "esperado"),
    [
        ("203.0.113.5", "203.0.113.5"),
        ("2001:db8:0:1::abcd", "2001:db8:0:1::/64"),
        ("2001:0DB8:0000:0001:ffff:ffff:ffff:ffff", "2001:db8:0:1::/64"),
        ("::ffff:203.0.113.5", "203.0.113.5"),
        ("fe80::1%eth0", "fe80::/64"),
        ("não-é-ip", ORIGEM_DESCONHECIDA),
        ("", ORIGEM_DESCONHECIDA),
        (None, ORIGEM_DESCONHECIDA),
    ],
)
def test_normalizar_origem(entrada: str | None, esperado: str) -> None:
    assert normalizar_origem(entrada) == esperado
