"""Versão mais recente do aplicativo, para o aviso de atualização.

Pública (sem login): o app consulta ao abrir, inclusive na tela de entrada.
Publicar uma versão nova não exige novo deploy da imagem:
    fly secrets set APP_VERSAO_CODIGO=2 APP_VERSAO_NOME=0.2.0 \
        APP_APK_URL=https://.../MinhaVida-0.2.0.apk -a minhavida-api
"""

from http import HTTPStatus

from fastapi import APIRouter, Response

from api_gestao_pessoal.dependencias import SettingsDep
from api_gestao_pessoal.schemas.versao_app import VersaoAppResposta

router = APIRouter(prefix="/app", tags=["aplicativo"])


@router.get(
    "/versao",
    response_model=None,
    responses={
        HTTPStatus.OK: {"model": VersaoAppResposta},
        HTTPStatus.NO_CONTENT: {"description": "Nenhuma versão publicada"},
    },
)
async def versao_app(settings: SettingsDep) -> VersaoAppResposta | Response:
    if (
        settings.APP_VERSAO_CODIGO is None
        or settings.APP_VERSAO_NOME is None
        or settings.APP_APK_URL is None
    ):
        return Response(status_code=HTTPStatus.NO_CONTENT)
    return VersaoAppResposta(
        versao_codigo=settings.APP_VERSAO_CODIGO,
        versao_nome=settings.APP_VERSAO_NOME,
        apk_url=settings.APP_APK_URL,
        novidades=settings.APP_NOVIDADES,
    )
