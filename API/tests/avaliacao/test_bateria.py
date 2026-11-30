"""Bateria de 80 conversas contra o modelo de verdade (etapa 4).

Fora da suíte normal. Execute com:

    uv run pytest tests/avaliacao -m avaliacao -s

Usa o provedor e a chave do `API/.env` (ou do ambiente) e um banco de
teste descartável. Os resultados vão para `tests/avaliacao/resultados.json`
a cada caso; uma nova execução continua de onde parou (refazer tudo:
`AVALIACAO_REFAZER=1`). Pausa entre turnos: `AVALIACAO_PAUSA_S` (4 s).
"""

import asyncio
import json
import os
import time
import unicodedata
from dataclasses import dataclass, field
from datetime import UTC, date, datetime
from decimal import Decimal
from http import HTTPStatus
from pathlib import Path
from typing import Any

import httpx
import pytest
from dotenv import dotenv_values
from fastapi import FastAPI
from pydantic import SecretStr
from testcontainers.community.postgres import PostgresContainer

from api_gestao_pessoal.dependencias import obter_relogio
from api_gestao_pessoal.main import criar_app, criar_interpretador
from api_gestao_pessoal.routers.assistente import obter_interpretador
from api_gestao_pessoal.schemas.assistente import Interpretacao
from api_gestao_pessoal.services.assistente.interpretador import (
    EntradaInterpretacao,
    Interpretador,
)
from api_gestao_pessoal.settings import Settings

from ..apoio.api import UsuarioTeste, criar_usuario
from ..apoio.banco import limpar_dados
from ..apoio.relogio import RelogioFixo
from ..conftest import SEGREDO_JWT_TESTE, FabricaCliente, SettingsTeste
from .conversas import CASOS, Caso

pytestmark = pytest.mark.avaliacao

# Quinta-feira, 26/11/2026, 12:00 em São Paulo.
INSTANTE = datetime(2026, 11, 26, 15, 0, tzinfo=UTC)
RESULTADOS = Path(__file__).with_name("resultados.json")
URL = "/api/v1/assistente/sessoes"
MAX_TURNOS = 12
ESPERA_LIMITE_S = 65
TENTATIVAS_LIMITE = 3
MESES = (
    "janeiro fevereiro março abril maio junho julho agosto setembro "
    "outubro novembro dezembro"
).split()
PRIORIDADE_FALADA = {"BAIXA": "baixa", "MEDIA": "média", "ALTA": "alta"}


# --------------------------------------------------------------------------
# Medição do interpretador
# --------------------------------------------------------------------------


@dataclass
class Medidor:
    """Repassa ao interpretador real e guarda o que ele devolveu."""

    real: Interpretador
    chamadas: list[tuple[float, Interpretacao | None]] = field(
        default_factory=list
    )

    async def interpretar(
        self, entrada: EntradaInterpretacao
    ) -> Interpretacao:
        inicio = time.monotonic()
        try:
            resultado = await self.real.interpretar(entrada)
        except Exception:
            self.chamadas.append((time.monotonic() - inicio, None))
            raise
        self.chamadas.append((time.monotonic() - inicio, resultado))
        return resultado

    async def fechar(self) -> None:
        await self.real.fechar()


def _settings_reais() -> Settings | None:
    arquivo = dotenv_values(Path(__file__).parents[2] / ".env")
    valores = {**arquivo, **os.environ}
    provedor = valores.get("ASSISTENTE_PROVEDOR") or "gemini"
    chave = valores.get(
        "GEMINI_API_KEY" if provedor == "gemini" else "ANTHROPIC_API_KEY"
    )
    if not chave:
        return None
    extras: dict[str, Any] = {"ASSISTENTE_PROVEDOR": provedor}
    if provedor == "gemini":
        extras["GEMINI_API_KEY"] = SecretStr(chave)
    else:
        extras["ANTHROPIC_API_KEY"] = SecretStr(chave)
    if valores.get("ASSISTENTE_MODELO"):
        extras["ASSISTENTE_MODELO"] = valores["ASSISTENTE_MODELO"]
    return SettingsTeste(
        DATABASE_URL=SecretStr("postgresql+psycopg://x:y@h/db"),
        JWT_SEGREDO=SecretStr(SEGREDO_JWT_TESTE),
        EMAIL_MODO="memoria",
        **extras,
    )


# --------------------------------------------------------------------------
# Simulador da pessoa
# --------------------------------------------------------------------------


def _normalizar(texto: str) -> str:
    sem_acento = unicodedata.normalize("NFKD", texto)
    return "".join(
        c for c in sem_acento if not unicodedata.combining(c)
    ).casefold()


def _data_falada(iso: str) -> str:
    d = date.fromisoformat(iso)
    return f"Dia {d.day} de {MESES[d.month - 1]}"


def _hora_falada(hhmm: str) -> str:
    h, m = int(hhmm[:2]), int(hhmm[3:])
    return f"{h}h{m:02d}" if m else f"{h}h"


def _valor_falado(valor: str) -> str:
    reais, centavos = valor.split(".")
    texto = f"{reais} reais"
    return f"{texto} e {int(centavos)} centavos" if int(centavos) else texto


@dataclass
class Pessoa:
    """Responde às perguntas da assistente com os fatos do caso."""

    caso: Caso
    corrigiu: bool = False

    def _fala(self, chave: str, padrao: str) -> str:
        return self.caso.falas.get(chave, padrao)

    def responder(  # noqa: PLR0911, PLR0912
        self, mensagem: str, rascunho: dict[str, Any]
    ) -> str | None:
        e = self.caso.esperado
        m = mensagem
        if m.endswith("Posso salvar?"):
            if self.caso.cancelar:
                return "Cancela, deixa pra lá."
            if self.caso.correcao and not self.corrigiu:
                self.corrigiu = True
                return self.caso.correcao
            return "Sim."
        if m.endswith("Quer salvar mesmo assim?"):
            return "Pode salvar mesmo assim."
        if "Quer criar uma importância" in m:
            return "Sim." if self.caso.aceitar_importancia else "Não."
        if "Você quer trocar para cadastrar" in m:
            return "Sim."
        mesmo_tipo = rascunho.get("tipo") == e["tipo"]
        categoria = (
            e.get("categoria")
            if mesmo_tipo
            else self.caso.falas.get("categoria_inicial", e.get("categoria"))
        )
        if m.endswith("?") and "Posso colocar na categoria" in m:
            sugerida = m.rsplit("categoria ", 1)[1].rstrip("?")
            if sugerida == categoria:
                return "Pode."
            return f"Não, é {categoria}."
        if "Qual é a categoria?" in m:
            return f"{categoria}."
        if "Qual é a prioridade" in m:
            return PRIORIDADE_FALADA[e["prioridade"]].capitalize() + "."
        if "horário de início e de término" in m:
            return self._fala(
                "horarios",
                f"Das {_hora_falada(e['inicio'])} às {_hora_falada(e['fim'])}",
            )
        if "Que horas começa" in m:
            return self._fala("inicio", _hora_falada(e["inicio"]))
        if "E que horas termina" in m:
            return self._fala("fim", _hora_falada(e["fim"]))
        if "tem um valor a pagar?" in m:
            if e.get("possui_despesa"):
                return self._fala(
                    "tem_despesa", f"Tem sim, {_valor_falado(e['valor'])}"
                )
            return "Não tem."
        if "Qual é o valor previsto" in m or "Qual foi o valor" in m:
            return self._fala("valor", _valor_falado(e["valor"]))
        if "Para qual dia" in m or "Em que dia" in m:
            return self._fala("data", _data_falada(e["data"]))
        if "Qual é o nome" in m:
            return self._fala("nome", e["nome"][0].capitalize())
        if "O que você quer cadastrar" in m:
            return {
                "ATIVIDADE": "Uma atividade.",
                "IMPORTANCIA": "Uma importância.",
                "RECEITA": "Uma receita.",
                "DESPESA": "Uma despesa.",
            }[e["tipo"]]
        return None  # pergunta inesperada: o caso falha


# --------------------------------------------------------------------------
# Execução de um caso
# --------------------------------------------------------------------------


@dataclass
class Execucao:
    turnos: list[dict[str, Any]] = field(default_factory=list)
    final: dict[str, Any] | None = None
    erro: str | None = None
    nao_entendi: int = 0


async def _turno(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    estado: dict[str, Any],
    texto: str,
) -> httpx.Response:
    tentativa = 0
    while True:
        resposta = await cliente.post(
            f"{URL}/{estado['id']}/respostas",
            json={"texto": texto, "versao": estado["versao"]},
            headers=usuario.cabecalhos,
        )
        tentativa += 1
        if (
            resposta.status_code != HTTPStatus.TOO_MANY_REQUESTS
            or tentativa >= TENTATIVAS_LIMITE
        ):
            return resposta
        print(f"    limite de uso: aguardando {ESPERA_LIMITE_S} s")
        await asyncio.sleep(ESPERA_LIMITE_S)


async def _executar(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, caso: Caso, pausa: float
) -> Execucao:
    ex = Execucao()
    pessoa = Pessoa(caso)
    inicio = await cliente.post(URL, headers=usuario.cabecalhos)
    estado = inicio.json()
    texto: str | None = caso.abertura
    for _ in range(MAX_TURNOS):
        if texto is None:
            ex.erro = f"pergunta inesperada: {estado['mensagem']}"
            return ex
        await asyncio.sleep(pausa)
        resposta = await _turno(cliente, usuario, estado, texto)
        if resposta.status_code != HTTPStatus.OK:
            ex.erro = f"HTTP {resposta.status_code}: {resposta.text[:200]}"
            return ex
        estado = resposta.json()
        ex.turnos.append({"pessoa": texto, "assistente": estado["mensagem"]})
        if estado["mensagem"].startswith("Desculpe, não entendi"):
            ex.nao_entendi += 1
        if estado["etapa"] in {"CONCLUIDA", "CANCELADA"}:
            ex.final = estado
            return ex
        texto = pessoa.responder(estado["mensagem"], estado["rascunho"])
    ex.erro = "conversa longa demais"
    return ex


async def _registro(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, final: dict[str, Any]
) -> dict[str, Any]:
    tipo = final["rascunho"]["tipo"]
    caminho = {
        "ATIVIDADE": "/api/v1/atividades",
        "IMPORTANCIA": "/api/v1/importancias",
    }.get(tipo, "/api/v1/financeiro/movimentacoes")
    resposta = await cliente.get(
        f"{caminho}/{final['registro_id']}", headers=usuario.cabecalhos
    )
    return {"tipo": tipo, **resposta.json()}


def _obtido(registro: dict[str, Any]) -> dict[str, Any]:
    """Registro gravado no formato de `Caso.esperado`."""
    periodicidade = registro.get("periodicidade")
    return {
        "tipo": registro["tipo"],
        "nome": registro["nome"],
        "categoria": registro["categoria"]["nome"],
        "prioridade": registro.get("prioridade"),
        "data": registro.get("data")
        or registro.get("data_compromisso")
        or registro.get("data_movimentacao"),
        "inicio": registro.get("horario_inicial"),
        "fim": registro.get("horario_final"),
        "horario": registro.get("horario"),
        "valor": registro.get("valor") or registro.get("valor_previsto"),
        "possui_despesa": registro.get("possui_despesa"),
        "periodicidade": None
        if periodicidade in {None, "NAO_REPETIR"}
        else periodicidade,
    }


def _comparar(esperado: dict[str, Any], obtido: dict[str, Any]) -> list[str]:
    divergencias = []
    for campo, valor in esperado.items():
        atual = obtido.get(campo)
        if campo == "nome":
            nome = _normalizar(str(atual))
            if not any(_normalizar(p) in nome for p in valor):
                divergencias.append(f"nome: {atual!r} (esperado {valor})")
        elif campo == "valor":
            if atual is None or Decimal(atual) != Decimal(valor):
                divergencias.append(f"valor: {atual} (esperado {valor})")
        elif atual != valor:
            divergencias.append(f"{campo}: {atual} (esperado {valor})")
    if "periodicidade" not in esperado and obtido["periodicidade"] is not None:
        divergencias.append(
            f"periodicidade: {obtido['periodicidade']} (não pedido)"
        )
    return divergencias


def _origem(
    divergencias: list[str], esperado: dict[str, Any], chamadas: list[Any]
) -> str:
    """Interpretação: o modelo nunca devolveu o valor certo; senão, regra."""
    produzidos: dict[str, set[str]] = {}
    for _, interp in chamadas:
        if interp is None:
            continue
        produzidos.setdefault("tipo", set()).add(interp.intencao.value)
        for campo, valor in interp.campos.model_dump(mode="json").items():
            if valor is not None:
                produzidos.setdefault(campo, set()).add(str(valor))
    mapa = {"inicio": "horario_inicial", "fim": "horario_final"}
    for d in divergencias:
        campo = d.split(":", 1)[0]
        alvo = esperado.get(campo)
        chave = mapa.get(campo, campo)
        if campo == "horario":
            chave = "horario_inicial"
        if alvo is not None and str(alvo) not in produzidos.get(chave, set()):
            return "interpretação"
    return "regra"


def _avaliar(
    caso: Caso, ex: Execucao, obtido: dict[str, Any] | None, chamadas: list
) -> dict[str, Any]:
    latencias = [t for t, _ in chamadas]
    resultado: dict[str, Any] = {
        "id": caso.id,
        "tipo": caso.esperado["tipo"],
        "cobre": list(caso.cobre),
        "turnos": len(ex.turnos),
        "chamadas": len(chamadas),
        "nao_entendi": ex.nao_entendi,
        "latencia_media_s": round(sum(latencias) / len(latencias), 2)
        if latencias
        else None,
        "latencia_max_s": round(max(latencias), 2) if latencias else None,
        "conversa": ex.turnos,
    }
    if ex.erro:
        resultado |= {"ok": False, "origem": "conversa", "erro": ex.erro}
        return resultado
    final = ex.final or {}
    if caso.cancelar:
        ok = final.get("etapa") == "CANCELADA" and not final.get("registro_id")
        resultado |= {"ok": ok, "origem": None if ok else "regra"}
        return resultado
    if obtido is None:
        resultado |= {"ok": False, "origem": "regra", "erro": "sem registro"}
        return resultado
    divergencias = _comparar(caso.esperado, obtido)
    resultado |= {
        "ok": not divergencias,
        "divergencias": divergencias,
        "origem": _origem(divergencias, caso.esperado, chamadas)
        if divergencias
        else None,
    }
    return resultado


# --------------------------------------------------------------------------
# Teste
# --------------------------------------------------------------------------


@pytest.fixture
def app_avaliacao(
    banco_migrado: str, url_banco_teste: str
) -> tuple[FastAPI, Medidor, RelogioFixo]:
    reais = _settings_reais()
    if reais is None:
        pytest.skip("sem chave do provedor da assistente")
    interpretador = criar_interpretador(reais)
    assert interpretador is not None
    medidor = Medidor(interpretador)
    settings = SettingsTeste(
        DATABASE_URL=SecretStr(url_banco_teste),
        AMBIENTE="teste",
        JWT_SEGREDO=SecretStr(SEGREDO_JWT_TESTE),
        EMAIL_MODO="memoria",
        ARGON2_TIME_COST=1,
        ARGON2_MEMORY_COST_KIB=8,
        ARGON2_PARALLELISM=1,
    )
    relogio = RelogioFixo(INSTANTE)
    app = criar_app(settings)
    app.dependency_overrides[obter_relogio] = lambda: relogio
    app.dependency_overrides[obter_interpretador] = lambda: medidor
    return app, medidor, relogio


def _carregar() -> dict[str, Any]:
    if os.environ.get("AVALIACAO_REFAZER") or not RESULTADOS.exists():
        return {}
    return {r["id"]: r for r in json.loads(RESULTADOS.read_text())}


def _salvar(resultados: dict[str, Any]) -> None:
    ordenados = [resultados[c.id] for c in CASOS if c.id in resultados]
    RESULTADOS.write_text(
        json.dumps(ordenados, ensure_ascii=False, indent=1) + "\n"
    )


def _resumo(resultados: dict[str, Any]) -> str:
    feitos = list(resultados.values())
    linhas = [f"\n=== Bateria: {len(feitos)}/{len(CASOS)} casos ==="]
    for tipo in ("ATIVIDADE", "IMPORTANCIA", "RECEITA", "DESPESA"):
        grupo = [r for r in feitos if r["tipo"] == tipo]
        if grupo:
            ok = sum(r["ok"] for r in grupo)
            linhas.append(f"{tipo:12} {ok}/{len(grupo)} corretos")
    ok_total = sum(r["ok"] for r in feitos)
    linhas.append(f"{'TOTAL':12} {ok_total}/{len(feitos)} corretos")
    latencias = [
        r["latencia_media_s"] for r in feitos if r["latencia_media_s"]
    ]
    if latencias:
        media = sum(latencias) / len(latencias)
        linhas.append(f"Latência média por turno: {media:.2f} s")
    linhas.append(
        "Chamadas ao modelo por cadastro: "
        f"{sum(r['chamadas'] for r in feitos) / max(len(feitos), 1):.1f}"
    )
    for r in feitos:
        if not r["ok"]:
            motivo = r.get("erro") or "; ".join(r.get("divergencias", []))
            linhas.append(f"FALHA {r['id']} [{r['origem']}]: {motivo}")
    return "\n".join(linhas)


async def test_bateria_de_conversas(
    app_avaliacao: tuple[FastAPI, Medidor, RelogioFixo],
    criar_cliente: FabricaCliente,
    banco_migrado: str,
    container_postgres: PostgresContainer,
) -> None:
    app, medidor, _ = app_avaliacao
    pausa = float(os.environ.get("AVALIACAO_PAUSA_S", "4"))
    filtro = os.environ.get("AVALIACAO_CASOS")
    resultados = _carregar()
    try:
        async with criar_cliente(app) as cliente:
            for caso in CASOS:
                if caso.id in resultados or (
                    filtro and caso.id not in filtro.split(",")
                ):
                    continue
                usuario = await criar_usuario(cliente)
                medidor.chamadas = []
                ex = await _execucao_protegida(cliente, usuario, caso, pausa)
                if ex.erro and "HTTP 429" in ex.erro:
                    print(f"{caso.id}: limite de uso esgotado; pare e retome")
                    break
                obtido = None
                if ex.final and ex.final.get("registro_id"):
                    obtido = _obtido(
                        await _registro(cliente, usuario, ex.final)
                    )
                resultados[caso.id] = _avaliar(
                    caso, ex, obtido, medidor.chamadas
                )
                _salvar(resultados)
                marca = "ok" if resultados[caso.id]["ok"] else "FALHA"
                print(f"{caso.id}: {marca}")
    finally:
        await medidor.fechar()
        limpar_dados(banco_migrado, container_postgres)
        print(_resumo(resultados))


async def _execucao_protegida(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, caso: Caso, pausa: float
) -> Execucao:
    try:
        return await _executar(cliente, usuario, caso, pausa)
    except Exception as exc:  # noqa: BLE001
        return Execucao(erro=f"exceção: {type(exc).__name__}: {exc}")
