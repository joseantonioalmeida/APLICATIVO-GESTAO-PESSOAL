from pydantic import BaseModel


class VersaoAppResposta(BaseModel):
    """Versão mais recente do APK Android publicada."""

    # Número inteiro crescente (versionCode do Android); o app compara com o
    # instalado e avisa quando o publicado for maior.
    versao_codigo: int
    versao_nome: str
    apk_url: str
    novidades: str | None
