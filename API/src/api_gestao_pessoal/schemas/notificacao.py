"""Schemas de notificações (arquitetura §9.6)."""

import enum
import uuid
from datetime import date, datetime

from pydantic import BaseModel


class TipoAviso(enum.StrEnum):
    """Origem de uma notificação ou de um aviso agendado."""

    IMPORTANCIA = "IMPORTANCIA"
    ATIVIDADE = "ATIVIDADE"


class ImportanciaDaNotificacao(BaseModel):
    """Importância de origem; `disponivel` é falso se foi excluída."""

    id: uuid.UUID
    disponivel: bool


class AtividadeDaNotificacao(BaseModel):
    """Atividade de origem; `disponivel` é falso se foi excluída."""

    id: uuid.UUID
    data: date
    disponivel: bool


class NotificacaoItem(BaseModel):
    """Notificação interna (sino da tela inicial).

    Exatamente um de `importancia` e `atividade` vem preenchido, conforme
    `tipo`.
    """

    id: uuid.UUID
    tipo: TipoAviso
    titulo: str
    mensagem: str
    criada_em: datetime
    lida: bool
    importancia: ImportanciaDaNotificacao | None
    atividade: AtividadeDaNotificacao | None


class NaoLidasResposta(BaseModel):
    """Quantidade de notificações não lidas."""

    quantidade: int


class AvisoAgendado(BaseModel):
    """Aviso futuro que o aplicativo agenda no aparelho.

    `chave` muda quando o aviso é reagendado; `quando` é o instante UTC.
    """

    chave: str
    tipo: TipoAviso
    referencia_id: uuid.UUID
    data: date
    titulo: str
    mensagem: str
    quando: datetime


class AgendaResposta(BaseModel):
    """Avisos futuros até `ate`, do mais próximo ao mais distante."""

    itens: list[AvisoAgendado]
    ate: datetime
