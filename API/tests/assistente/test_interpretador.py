"""Interpretador do Gemini e escolha do provedor (sem chamadas reais)."""

from datetime import date
from types import SimpleNamespace
from typing import Any, cast

import pytest
from google import genai
from google.genai import errors, types
from pydantic import SecretStr

from api_gestao_pessoal.erros import CodigoErro, ErroNegocio
from api_gestao_pessoal.main import criar_interpretador
from api_gestao_pessoal.schemas.assistente import (
    NAO_ENTENDIDA,
    AcaoFala,
    IntencaoFala,
)
from api_gestao_pessoal.services.assistente.interpretador import (
    PROMPT_SISTEMA,
    EntradaInterpretacao,
    InterpretadorClaude,
    InterpretadorGemini,
)
from api_gestao_pessoal.settings import Settings

from ..conftest import SEGREDO_JWT_TESTE, SettingsTeste
from .util import fala

ENTRADA = EntradaInterpretacao(
    texto="Quero estudar matemática amanhã",
    pergunta="Seja bem-vindo à Agefin, o que você deseja?",
    rascunho={},
    categorias={"ATIVIDADE": ["Estudo", "Outros"]},
    hoje=date(2026, 10, 13),
    historico=[],
)


def _resposta(texto: str, parsed: Any = None) -> types.GenerateContentResponse:
    resposta = types.GenerateContentResponse(
        candidates=[
            types.Candidate(
                content=types.Content(parts=[types.Part(text=texto)])
            )
        ]
    )
    resposta.parsed = parsed
    return resposta


class _ModelosFalsos:
    def __init__(self, resultado: Any) -> None:
        self.resultado = resultado
        self.chamadas: list[dict[str, Any]] = []

    async def generate_content(self, **kwargs: Any) -> Any:
        self.chamadas.append(kwargs)
        if isinstance(self.resultado, Exception):
            raise self.resultado
        return self.resultado


def _interpretador(resultado: Any) -> tuple[InterpretadorGemini, Any]:
    modelos = _ModelosFalsos(resultado)
    cliente = SimpleNamespace(aio=SimpleNamespace(models=modelos))
    return (
        InterpretadorGemini(cast(genai.Client, cliente), "modelo-teste"),
        modelos,
    )


async def test_gemini_envia_prompt_esquema_e_devolve_interpretacao() -> None:
    esperada = fala(nome="Estudar matemática", data="2026-10-14")
    interpretador, modelos = _interpretador(
        _resposta(esperada.model_dump_json(), parsed=esperada)
    )
    assert await interpretador.interpretar(ENTRADA) == esperada
    chamada = modelos.chamadas[0]
    assert chamada["model"] == "modelo-teste"
    assert (
        "Frase da pessoa: Quero estudar matemática amanhã"
        in (chamada["contents"])
    )
    config = chamada["config"]
    assert config.system_instruction == PROMPT_SISTEMA
    assert config.response_mime_type == "application/json"


async def test_gemini_le_o_json_quando_o_sdk_nao_converte() -> None:
    esperada = fala(AcaoFala.CANCELAR)
    interpretador, _ = _interpretador(_resposta(esperada.model_dump_json()))
    resultado = await interpretador.interpretar(ENTRADA)
    assert resultado.acao == AcaoFala.CANCELAR
    assert resultado.intencao == IntencaoFala.ATIVIDADE


async def test_gemini_resposta_invalida_vira_nao_entendi() -> None:
    interpretador, _ = _interpretador(_resposta("isto não é JSON"))
    assert await interpretador.interpretar(ENTRADA) == NAO_ENTENDIDA


@pytest.mark.parametrize(
    ("erro", "codigo"),
    [
        (
            errors.ClientError(429, {"error": {"code": 429}}),
            CodigoErro.ASSISTENTE_LIMITE_USO,
        ),
        (
            errors.ServerError(503, {"error": {"code": 503}}),
            CodigoErro.ASSISTENTE_INDISPONIVEL,
        ),
        (TimeoutError(), CodigoErro.ASSISTENTE_INDISPONIVEL),
    ],
)
async def test_gemini_erros_viram_mensagem_da_assistente(
    erro: Exception, codigo: CodigoErro
) -> None:
    interpretador, _ = _interpretador(erro)
    with pytest.raises(ErroNegocio) as exc:
        await interpretador.interpretar(ENTRADA)
    assert exc.value.codigo == codigo


def _settings(**valores: Any) -> Settings:
    return SettingsTeste(
        DATABASE_URL=SecretStr("postgresql+psycopg://u:s@h/db"),
        JWT_SEGREDO=SecretStr(SEGREDO_JWT_TESTE),
        EMAIL_MODO="memoria",
        **valores,
    )


def test_provedor_padrao_e_o_gemini() -> None:
    interpretador = criar_interpretador(
        _settings(GEMINI_API_KEY=SecretStr("chave-de-teste"))
    )
    assert isinstance(interpretador, InterpretadorGemini)


def test_claude_quando_escolhido() -> None:
    interpretador = criar_interpretador(
        _settings(
            ASSISTENTE_PROVEDOR="claude",
            ANTHROPIC_API_KEY=SecretStr("chave-de-teste"),
        )
    )
    assert isinstance(interpretador, InterpretadorClaude)


def test_sem_chave_do_provedor_a_assistente_fica_desligada() -> None:
    # Chave de outro provedor não liga a assistente.
    assert (
        criar_interpretador(
            _settings(ANTHROPIC_API_KEY=SecretStr("chave-de-teste"))
        )
        is None
    )
    sem_chave = _settings(ASSISTENTE_PROVEDOR="claude")
    assert criar_interpretador(sem_chave) is None
