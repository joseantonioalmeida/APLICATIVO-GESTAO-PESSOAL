import json
import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

import anthropic
import anyio
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from google import genai

from api_gestao_pessoal.database import criar_engine, criar_fabrica_sessoes
from api_gestao_pessoal.email import criar_enviador
from api_gestao_pessoal.erros import registrar_tratadores_erro
from api_gestao_pessoal.rastreamento import (
    configurar_logging,
    middleware_id_requisicao,
)
from api_gestao_pessoal.routers import (
    assistente,
    atividades,
    autenticacao,
    categorias,
    financeiro,
    importancias,
    notificacoes,
    painel,
    saude,
    usuarios,
    versao_app,
)
from api_gestao_pessoal.seguranca import HasherSenha, ParametrosArgon2
from api_gestao_pessoal.services.assistente.interpretador import (
    Interpretador,
    InterpretadorClaude,
    InterpretadorGemini,
)
from api_gestao_pessoal.settings import Settings, obter_settings


def _origens_cors(settings: Settings | None) -> list[str]:
    """Origens CORS: das Settings, ou de `CORS_ORIGENS` (JSON) no ambiente.

    O `app` do módulo é criado na importação, antes de haver Settings
    completas; por isso a variável é lida direto do ambiente nesse caso.
    """
    if settings is not None:
        return settings.CORS_ORIGENS
    bruto = os.environ.get("CORS_ORIGENS", "")
    try:
        valor = json.loads(bruto) if bruto else []
    except ValueError:
        return []
    return [str(o) for o in valor] if isinstance(valor, list) else []


# Testado em 26/11/2026 com as frases do plano (4 tipos de cadastro): acerta
# todas em ~1,3 s e tem mais folga no limite do plano gratuito que o Flash.
MODELO_PADRAO_GEMINI = "gemini-3.5-flash-lite"
MODELO_PADRAO_CLAUDE = "claude-haiku-5-5"


def criar_interpretador(settings: Settings) -> Interpretador | None:
    """Interpretador da assistente; sem chave, a assistente fica desligada."""
    if settings.ASSISTENTE_PROVEDOR == "gemini":
        if settings.GEMINI_API_KEY is None:
            return None
        cliente_gemini = genai.Client(
            api_key=settings.GEMINI_API_KEY.get_secret_value(),
            http_options=genai.types.HttpOptions(
                timeout=int(settings.ASSISTENTE_TIMEOUT_S * 1000),
                # O plano gratuito às vezes responde "sobrecarregado" (503):
                # repete duas vezes, com espera curta, antes de desistir.
                retry_options=genai.types.HttpRetryOptions(
                    attempts=3,
                    initial_delay=1.0,
                    max_delay=4.0,
                    http_status_codes=[500, 502, 503, 504],
                ),
            ),
        )
        return InterpretadorGemini(
            cliente_gemini, settings.ASSISTENTE_MODELO or MODELO_PADRAO_GEMINI
        )
    if settings.ANTHROPIC_API_KEY is None:
        return None
    cliente = anthropic.AsyncAnthropic(
        api_key=settings.ANTHROPIC_API_KEY.get_secret_value(),
        timeout=settings.ASSISTENTE_TIMEOUT_S,
        max_retries=1,
    )
    return InterpretadorClaude(
        cliente, settings.ASSISTENTE_MODELO or MODELO_PADRAO_CLAUDE
    )


def criar_app(settings: Settings | None = None) -> FastAPI:
    @asynccontextmanager
    async def ciclo_de_vida(app: FastAPI) -> AsyncIterator[None]:
        s = settings or obter_settings()
        configurar_logging(s.LOG_NIVEL)
        # Antes da engine: uma falha aqui não deixa conexões abertas.
        hasher = HasherSenha(
            ParametrosArgon2(
                s.ARGON2_TIME_COST,
                s.ARGON2_MEMORY_COST_KIB,
                s.ARGON2_PARALLELISM,
            ),
            anyio.CapacityLimiter(s.ARGON2_MAX_CONCORRENTES),
        )
        await hasher.preparar_ficticio()
        app.state.hasher = hasher
        app.state.enviador_email = criar_enviador(s)
        interpretador = criar_interpretador(s)
        app.state.interpretador = interpretador
        engine = criar_engine(s)
        app.state.settings = s
        app.state.engine = engine
        app.state.fabrica_sessoes = criar_fabrica_sessoes(engine)
        try:
            yield
        finally:
            await engine.dispose()
            if interpretador is not None:
                await interpretador.fechar()

    app = FastAPI(
        title="API MinhaVida", version="0.1.0", lifespan=ciclo_de_vida
    )
    app.middleware("http")(middleware_id_requisicao)
    origens = _origens_cors(settings)
    if origens:
        # Só para clientes web (o aplicativo móvel não usa CORS).
        app.add_middleware(
            CORSMiddleware,
            allow_origins=origens,
            allow_methods=["*"],
            allow_headers=["*"],
            expose_headers=["Idempotency-Replayed", "X-Request-ID"],
        )
    registrar_tratadores_erro(app)
    app.include_router(saude.router)
    app.include_router(autenticacao.router, prefix="/api/v1")
    app.include_router(usuarios.router, prefix="/api/v1")
    app.include_router(notificacoes.router, prefix="/api/v1")
    app.include_router(categorias.router, prefix="/api/v1")
    app.include_router(atividades.router, prefix="/api/v1")
    app.include_router(financeiro.router, prefix="/api/v1")
    app.include_router(importancias.router, prefix="/api/v1")
    app.include_router(painel.router, prefix="/api/v1")
    app.include_router(assistente.router, prefix="/api/v1")
    app.include_router(versao_app.router, prefix="/api/v1")
    return app


app = criar_app()
