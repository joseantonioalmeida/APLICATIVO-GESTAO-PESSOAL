"""GET /api/v1/app/versao: aviso de atualização do APK Android."""

from http import HTTPStatus

import pytest
from pydantic import ValidationError

from api_gestao_pessoal.main import criar_app
from api_gestao_pessoal.settings import Settings

from ..conftest import FabricaCliente

URL_APK = "https://github.com/exemplo/minhavida/releases/download/v0.2.0/MinhaVida-0.2.0.apk"
ROTA = "/api/v1/app/versao"


async def test_sem_versao_publicada_responde_204(
    settings_teste: Settings, criar_cliente: FabricaCliente
) -> None:
    async with criar_cliente(criar_app(settings_teste)) as cliente:
        r = await cliente.get(ROTA)
    assert r.status_code == HTTPStatus.NO_CONTENT
    assert r.content == b""


async def test_versao_publicada_sem_login(
    settings_teste: Settings, criar_cliente: FabricaCliente
) -> None:
    settings = settings_teste.model_copy(
        update={
            "APP_VERSAO_CODIGO": 2,
            "APP_VERSAO_NOME": "0.2.0",
            "APP_APK_URL": URL_APK,
            "APP_NOVIDADES": "Aviso de atualização",
        }
    )
    async with criar_cliente(criar_app(settings)) as cliente:
        r = await cliente.get(ROTA)  # sem Authorization
    assert r.status_code == HTTPStatus.OK
    assert r.json() == {
        "versao_codigo": 2,
        "versao_nome": "0.2.0",
        "apk_url": URL_APK,
        "novidades": "Aviso de atualização",
    }


def _settings(settings_teste: Settings, **extras: object) -> Settings:
    # model_validate roda os validadores (inclusive o de combinações).
    return type(settings_teste).model_validate(
        settings_teste.model_dump() | extras
    )


def test_versao_incompleta_e_recusada(settings_teste: Settings) -> None:
    with pytest.raises(ValidationError, match="devem vir juntos"):
        _settings(settings_teste, APP_VERSAO_CODIGO=2)


def test_endereco_sem_https_e_recusado(settings_teste: Settings) -> None:
    with pytest.raises(ValidationError, match="https://"):
        _settings(
            settings_teste,
            APP_VERSAO_CODIGO=2,
            APP_VERSAO_NOME="0.2.0",
            APP_APK_URL="http://exemplo.com/app.apk",
        )


def test_versao_completa_e_aceita(settings_teste: Settings) -> None:
    s = _settings(
        settings_teste,
        APP_VERSAO_CODIGO=2,
        APP_VERSAO_NOME="0.2.0",
        APP_APK_URL=URL_APK,
    )
    assert s.APP_VERSAO_CODIGO == 2
    assert s.APP_NOVIDADES is None
