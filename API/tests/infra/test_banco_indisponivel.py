"""Banco fora do ar vira 503 SERVICO_INDISPONIVEL, não erro interno 500.

Achado no teste de recuperação: parar o PostgreSQL fazia a API responder
500 ("erro inesperado"). O app trata 503 como falha temporária.
"""

from http import HTTPStatus

import psycopg
import pytest
from pydantic import SecretStr
from sqlalchemy.exc import DBAPIError, OperationalError

from api_gestao_pessoal.erros import CodigoErro, dados_de_banco
from api_gestao_pessoal.main import criar_app
from api_gestao_pessoal.settings import Settings

from ..conftest import FabricaCliente

# Porta sem serviço: a conexão é recusada na hora.
URL_SEM_BANCO = "postgresql+psycopg://usuario:senha@127.0.0.1:1/inexistente"


async def test_api_responde_503_com_banco_fora_do_ar(
    settings_teste: Settings, criar_cliente: FabricaCliente
) -> None:
    settings = settings_teste.model_copy(
        update={
            "DATABASE_URL": SecretStr(URL_SEM_BANCO),
            "DB_CONNECT_TIMEOUT_S": 1,
        }
    )
    app = criar_app(settings)
    async with criar_cliente(app) as cliente:
        r = await cliente.post(
            "/api/v1/auth/login",
            json={"email": "alguem@email.com", "senha": "Qualquer@123"},
        )
    assert r.status_code == HTTPStatus.SERVICE_UNAVAILABLE, r.text
    assert r.json()["codigo"] == CodigoErro.SERVICO_INDISPONIVEL
    assert r.headers["Retry-After"] == "5"


def _erro(orig: Exception) -> DBAPIError:
    return OperationalError("SELECT 1", {}, orig)


@pytest.mark.parametrize(
    ("orig", "codigo"),
    [
        # Sem SQLSTATE: a conexão nem chegou a existir.
        (
            psycopg.OperationalError("connection refused"),
            CodigoErro.SERVICO_INDISPONIVEL,
        ),
        # Servidor desligando (administrador / queda).
        (psycopg.errors.AdminShutdown(), CodigoErro.SERVICO_INDISPONIVEL),
        (psycopg.errors.CrashShutdown(), CodigoErro.SERVICO_INDISPONIVEL),
        (psycopg.errors.CannotConnectNow(), CodigoErro.SERVICO_INDISPONIVEL),
        # Classe 08: exceção de conexão.
        (psycopg.errors.ConnectionFailure(), CodigoErro.SERVICO_INDISPONIVEL),
        # Erro de programa continua 500.
        (psycopg.errors.UndefinedTable(), CodigoErro.ERRO_INTERNO),
    ],
)
def test_classificacao_dos_erros_de_banco(
    orig: Exception, codigo: CodigoErro
) -> None:
    assert dados_de_banco(_erro(orig)).codigo == codigo
