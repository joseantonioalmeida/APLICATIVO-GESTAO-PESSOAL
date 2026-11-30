"""Schemas da assistente de voz (atividades, importâncias e finanças)."""

import enum
import uuid
from datetime import date, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field, StringConstraints

from api_gestao_pessoal.models.enums import EtapaAssistente, Prioridade
from api_gestao_pessoal.schemas.atividade import CategoriaRef, HorarioSaida
from api_gestao_pessoal.schemas.comum import DinheiroSaida

TAMANHO_MAXIMO_TEXTO = 500


class TipoCadastro(enum.StrEnum):
    """O que a conversa vai cadastrar."""

    ATIVIDADE = "ATIVIDADE"
    IMPORTANCIA = "IMPORTANCIA"
    RECEITA = "RECEITA"
    DESPESA = "DESPESA"


class Periodicidade(enum.StrEnum):
    """Repetição falada (ANUAL só vale para importâncias)."""

    NAO_REPETIR = "NAO_REPETIR"
    DIARIA = "DIARIA"
    SEMANAL = "SEMANAL"
    MENSAL = "MENSAL"
    ANUAL = "ANUAL"


# --------------------------------------------------------------------------
# Contrato HTTP
# --------------------------------------------------------------------------


class RespostaEntrada(BaseModel):
    """Fala transcrita (ou texto digitado) de um turno."""

    texto: Annotated[
        str,
        StringConstraints(
            strip_whitespace=True,
            min_length=1,
            max_length=TAMANHO_MAXIMO_TEXTO,
        ),
    ]
    # Turno que o aplicativo leu; um "sim" só vale para o resumo lido.
    versao: int = Field(ge=1)


class RascunhoSaida(BaseModel):
    """Campos já entendidos, para o aplicativo exibir."""

    tipo: TipoCadastro | None
    nome: str | None
    categoria: CategoriaRef | None
    prioridade: Prioridade | None
    data: date | None
    horario_inicial: HorarioSaida | None
    horario_final: HorarioSaida | None
    horario: HorarioSaida | None
    valor: DinheiroSaida | None
    possui_despesa: bool | None
    descricao: str | None


class SessaoAssistenteResposta(BaseModel):
    """Estado da conversa após o turno."""

    id: uuid.UUID
    etapa: EtapaAssistente
    versao: int
    mensagem: str
    rascunho: RascunhoSaida
    # Registro gravado na conclusão (o tipo está em `rascunho.tipo`).
    registro_id: uuid.UUID | None
    # Mantido para os aplicativos da etapa 2.
    atividade_id: uuid.UUID | None
    expira_em: datetime


# --------------------------------------------------------------------------
# Saída estruturada do modelo de linguagem
# --------------------------------------------------------------------------


class IntencaoFala(enum.StrEnum):
    """O que a pessoa quer cadastrar."""

    ATIVIDADE = "ATIVIDADE"
    IMPORTANCIA = "IMPORTANCIA"
    RECEITA = "RECEITA"
    DESPESA = "DESPESA"
    NENHUMA = "NENHUMA"


class AcaoFala(enum.StrEnum):
    """O que a frase faz com a conversa."""

    INFORMAR = "INFORMAR"
    CONFIRMAR = "CONFIRMAR"
    NEGAR = "NEGAR"
    CANCELAR = "CANCELAR"
    NAO_ENTENDI = "NAO_ENTENDI"


class CamposFala(BaseModel):
    """Campos citados na frase; `null` quando a frase não os menciona."""

    nome: str | None
    categoria: str | None
    prioridade: Literal["BAIXA", "MEDIA", "ALTA"] | None
    data: str | None
    horario_inicial: str | None
    horario_final: str | None
    valor: str | None
    possui_despesa: bool | None
    periodicidade: Periodicidade | None
    descricao: str | None


class Interpretacao(BaseModel):
    """Resposta do interpretador. A API valida tudo antes de usar."""

    intencao: IntencaoFala
    acao: AcaoFala
    campos: CamposFala
    categoria_sugerida: str | None


CAMPOS_VAZIOS = CamposFala.model_validate(
    dict.fromkeys(CamposFala.model_fields)
)

NAO_ENTENDIDA = Interpretacao(
    intencao=IntencaoFala.NENHUMA,
    acao=AcaoFala.NAO_ENTENDI,
    campos=CAMPOS_VAZIOS,
    categoria_sugerida=None,
)
