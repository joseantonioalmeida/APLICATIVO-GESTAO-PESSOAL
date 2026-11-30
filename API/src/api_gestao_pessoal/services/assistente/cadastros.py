"""Regras de cada cadastro feito pela assistente de voz.

Para cada tipo (atividade, importância, receita, despesa): o que é
obrigatório, a próxima pergunta, o resumo lido antes de salvar e a
gravação, sempre pelo mesmo serviço e com a mesma proteção contra
duplicação do formulário manual.
"""

import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from datetime import date, time, timedelta
from decimal import Decimal
from typing import Any

from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from api_gestao_pessoal.models.enums import Prioridade, TipoMovimentacao
from api_gestao_pessoal.schemas.assistente import Periodicidade, TipoCadastro
from api_gestao_pessoal.schemas.atividade import AtividadeCriacao
from api_gestao_pessoal.schemas.financeiro import (
    DespesaCriacao,
    ReceitaCriacao,
)
from api_gestao_pessoal.schemas.importancia import ImportanciaCriacao
from api_gestao_pessoal.services import (
    atividades,
    categorias,
    financeiro,
    importancias,
)
from api_gestao_pessoal.services.assistente.interpretador import DIAS_SEMANA
from api_gestao_pessoal.services.idempotencia import (
    AcaoIdempotente,
    executar_idempotente,
)
from api_gestao_pessoal.tempo import ContextoUsuario

PERGUNTA_TIPO = (
    "O que você quer cadastrar: uma atividade, uma importância, "
    "uma receita ou uma despesa?"
)
ROTULOS_PRIORIDADE = {
    Prioridade.BAIXA: "baixa",
    Prioridade.MEDIA: "média",
    Prioridade.ALTA: "alta",
}
NOME_DO_TIPO = {
    TipoCadastro.ATIVIDADE: "uma atividade",
    TipoCadastro.IMPORTANCIA: "uma importância",
    TipoCadastro.RECEITA: "uma receita",
    TipoCadastro.DESPESA: "uma despesa",
}
MENSAGEM_CADASTRADO = {
    TipoCadastro.ATIVIDADE: "Atividade cadastrada.",
    TipoCadastro.IMPORTANCIA: "Importância cadastrada.",
    TipoCadastro.RECEITA: "Receita cadastrada.",
    TipoCadastro.DESPESA: "Despesa cadastrada.",
}
REPETICAO_FALADA = {
    Periodicidade.DIARIA: "repete todo dia",
    Periodicidade.SEMANAL: "repete toda semana",
    Periodicidade.MENSAL: "repete todo mês",
    Periodicidade.ANUAL: "repete todo ano",
}
PERGUNTAS = {
    TipoCadastro.ATIVIDADE: {
        "nome": "Qual é o nome da atividade?",
        "data": "Para qual dia?",
    },
    TipoCadastro.IMPORTANCIA: {
        "nome": "Qual é o nome da importância?",
        "data": "Para qual dia é o compromisso?",
        "possui_despesa": "Esse compromisso tem um valor a pagar?",
        "valor": "Qual é o valor previsto?",
    },
    TipoCadastro.RECEITA: {
        "nome": "Qual é o nome da receita?",
        "valor": "Qual foi o valor recebido?",
        "data": "Em que dia você recebeu?",
    },
    TipoCadastro.DESPESA: {
        "nome": "Qual é o nome da despesa?",
        "valor": "Qual foi o valor pago?",
        "data": "Em que dia foi o pagamento?",
    },
}


class CampoPendente:
    """Assunto da última pergunta (dá sentido a um "sim" ou "não")."""

    TIPO = "tipo"
    NOME = "nome"
    CATEGORIA = "categoria"
    SUGESTAO_CATEGORIA = "sugestao_categoria"
    PRIORIDADE = "prioridade"
    DATA = "data"
    HORARIOS = "horarios"
    HORARIO_INICIAL = "horario_inicial"
    HORARIO_FINAL = "horario_final"
    POSSUI_DESPESA = "possui_despesa"
    VALOR = "valor"
    TROCA_TIPO = "troca_tipo"
    CONVERTER_EM_IMPORTANCIA = "converter_em_importancia"
    CONFIRMACAO = "confirmacao"
    SOBREPOSICAO = "sobreposicao"
    ALTERACAO = "alteracao"


@dataclass(frozen=True, slots=True)
class Categoria:
    id: uuid.UUID
    nome: str


Catalogos = dict[TipoCadastro, list[Categoria]]


async def carregar_catalogos(sessao: AsyncSession) -> Catalogos:
    """Categorias ativas de cada tipo, na ordem do formulário."""
    receitas = await categorias.listar_financeiras(
        sessao, TipoMovimentacao.RECEITA
    )
    despesas = await categorias.listar_financeiras(
        sessao, TipoMovimentacao.DESPESA
    )
    return {
        TipoCadastro.ATIVIDADE: [
            Categoria(c.id, c.nome)
            for c in await categorias.listar_de_atividades(sessao)
        ],
        TipoCadastro.IMPORTANCIA: [
            Categoria(c.id, c.nome)
            for c in await categorias.listar_de_importancias(sessao)
        ],
        TipoCadastro.RECEITA: [Categoria(c.id, c.nome) for c in receitas],
        TipoCadastro.DESPESA: [Categoria(c.id, c.nome) for c in despesas],
    }


class Rascunho(BaseModel):
    """Campos já entendidos (coluna JSON `sessao_assistente.rascunho`)."""

    tipo: TipoCadastro | None = None
    # Troca de tipo oferecida e ainda não respondida.
    tipo_proposto: TipoCadastro | None = None
    nome: str | None = None
    categoria_id: uuid.UUID | None = None
    categoria_nome: str | None = None
    sugestao_id: uuid.UUID | None = None
    sugestao_nome: str | None = None
    prioridade: Prioridade | None = None
    data: date | None = None
    # Atividade: intervalo obrigatório. Importância: `horario` opcional.
    horario_inicial: time | None = None
    horario_final: time | None = None
    horario: time | None = None
    valor: Decimal | None = None
    possui_despesa: bool | None = None
    periodicidade: Periodicidade | None = None
    descricao: str | None = None
    aguardando_sobreposicao: bool = False

    def vazio(self) -> bool:
        ignorados = {"aguardando_sobreposicao"}
        return all(
            valor is None for campo, valor in self if campo not in ignorados
        )


def trocar_tipo(r: Rascunho, novo: TipoCadastro, catalogos: Catalogos) -> None:
    """Muda o tipo mantendo o que serve (nome, data, valor, descrição)."""
    anterior = r.tipo
    if novo == TipoCadastro.IMPORTANCIA:
        r.horario = r.horario or r.horario_inicial
        if anterior == TipoCadastro.DESPESA and r.valor is not None:
            r.possui_despesa = True
    if novo != TipoCadastro.ATIVIDADE:
        r.prioridade = None
        r.horario_inicial = r.horario_final = None
    if novo != TipoCadastro.IMPORTANCIA:
        r.horario = None
        r.possui_despesa = None
    if novo in {TipoCadastro.RECEITA, TipoCadastro.DESPESA} or (
        novo == TipoCadastro.ATIVIDADE
        and r.periodicidade == Periodicidade.ANUAL
    ):
        r.periodicidade = None
    # Catálogos diferentes: mantém a categoria só se existir no novo tipo.
    mesma = next(
        (c for c in catalogos[novo] if c.nome == r.categoria_nome), None
    )
    r.categoria_id = mesma.id if mesma else None
    r.categoria_nome = mesma.nome if mesma else None
    r.sugestao_id = r.sugestao_nome = None
    r.aguardando_sobreposicao = False
    r.tipo, r.tipo_proposto = novo, None


# --------------------------------------------------------------------------
# Textos falados
# --------------------------------------------------------------------------


def hora_falada(valor: time) -> str:
    """19:00 → "19h"; 19:30 → "19h30"."""
    if valor.minute:
        return f"{valor.hour}h{valor.minute:02d}"
    return f"{valor.hour}h"


def data_falada(valor: date, hoje: date) -> str:
    relativas = {
        hoje: "hoje",
        hoje + timedelta(days=1): "amanhã",
        hoje - timedelta(days=1): "ontem",
    }
    if valor in relativas:
        return relativas[valor]
    return f"em {valor.strftime('%d/%m/%Y')} ({DIAS_SEMANA[valor.weekday()]})"


def dinheiro_falado(valor: Decimal) -> str:
    """Decimal("1234.5") → "R$ 1.234,50"."""
    texto = f"{valor:,.2f}"
    return "R$ " + texto.replace(",", "_").replace(".", ",").replace("_", ".")


def lista_falada(itens: list[str]) -> str:
    """["a", "b", "c"] → "a, b ou c"."""
    if len(itens) <= 1:
        return "".join(itens)
    return f"{', '.join(itens[:-1])} ou {itens[-1]}"


# --------------------------------------------------------------------------
# Perguntas e resumo
# --------------------------------------------------------------------------


def _faltando(r: Rascunho) -> list[str]:
    """Campos obrigatórios ainda vazios, na ordem em que são perguntados."""
    if r.tipo == TipoCadastro.ATIVIDADE:
        ordem = [
            ("nome", r.nome),
            ("categoria", r.categoria_id),
            ("prioridade", r.prioridade),
            ("data", r.data),
            ("horario_inicial", r.horario_inicial),
            ("horario_final", r.horario_final),
        ]
    elif r.tipo == TipoCadastro.IMPORTANCIA:
        ordem = [
            ("nome", r.nome),
            ("categoria", r.categoria_id),
            ("data", r.data),
            ("possui_despesa", r.possui_despesa),
        ]
        if r.possui_despesa:
            ordem.append(("valor", r.valor))
    else:
        ordem = [
            ("nome", r.nome),
            ("valor", r.valor),
            ("categoria", r.categoria_id),
            ("data", r.data),
        ]
    return [campo for campo, valor in ordem if valor is None]


def proxima_pergunta(  # noqa: PLR0911
    r: Rascunho, catalogos: Catalogos, *, listar_categorias: bool
) -> tuple[str, str] | None:
    """Próximo dado que falta, ou None quando o rascunho está completo."""
    if r.tipo is None:
        return CampoPendente.TIPO, PERGUNTA_TIPO
    faltando = _faltando(r)
    if not faltando:
        return None
    campo = faltando[0]
    if campo == "categoria":
        if r.sugestao_nome is not None and not listar_categorias:
            return (
                CampoPendente.SUGESTAO_CATEGORIA,
                f"Posso colocar na categoria {r.sugestao_nome}?",
            )
        nomes = [c.nome for c in catalogos[r.tipo]]
        return (
            CampoPendente.CATEGORIA,
            f"Qual é a categoria? As opções são {lista_falada(nomes)}.",
        )
    if campo == "prioridade":
        return (
            CampoPendente.PRIORIDADE,
            "Qual é a prioridade: baixa, média ou alta?",
        )
    if campo == "horario_inicial":
        if r.horario_final is None:
            return (
                CampoPendente.HORARIOS,
                "Qual é o horário de início e de término?",
            )
        return CampoPendente.HORARIO_INICIAL, "Que horas começa?"
    if campo == "horario_final":
        return CampoPendente.HORARIO_FINAL, "E que horas termina?"
    return campo, PERGUNTAS[r.tipo][campo]


def _extras(r: Rascunho) -> list[str]:
    extras: list[str] = []
    repeticao = (
        REPETICAO_FALADA.get(r.periodicidade) if r.periodicidade else None
    )
    if repeticao:
        extras.append(repeticao)
    return extras


def resumo(r: Rascunho, hoje: date) -> str:
    """Resumo lido antes da gravação, gerado dos campos que serão salvos."""
    if r.data is None or r.tipo is None:
        msg = "resumo de rascunho incompleto"
        raise RuntimeError(msg)
    quando = data_falada(r.data, hoje)
    if r.tipo == TipoCadastro.ATIVIDADE:
        if (
            r.horario_inicial is None
            or r.horario_final is None
            or r.prioridade is None
        ):
            msg = "resumo de atividade incompleto"
            raise RuntimeError(msg)
        partes = [
            f"{r.nome} {quando}",
            f"das {hora_falada(r.horario_inicial)} "
            f"às {hora_falada(r.horario_final)}",
            f"categoria {r.categoria_nome}",
            f"prioridade {ROTULOS_PRIORIDADE[r.prioridade]}",
        ]
    elif r.tipo == TipoCadastro.IMPORTANCIA:
        horario = f" às {hora_falada(r.horario)}" if r.horario else ""
        despesa = (
            f"despesa prevista de {dinheiro_falado(r.valor)}"
            if r.possui_despesa and r.valor is not None
            else "sem despesa"
        )
        partes = [
            f"{r.nome} {quando}{horario}",
            f"categoria {r.categoria_nome}",
            despesa,
        ]
    else:
        if r.valor is None:
            msg = "resumo de movimentação incompleto"
            raise RuntimeError(msg)
        rotulo, verbo = (
            ("Receita", "recebida")
            if r.tipo == TipoCadastro.RECEITA
            else ("Despesa", "paga")
        )
        partes = [
            f"{rotulo}: {r.nome}",
            dinheiro_falado(r.valor),
            f"categoria {r.categoria_nome}",
            f"{verbo} {quando}",
        ]
    texto = ", ".join([*partes, *_extras(r)]) + "."
    if r.descricao:
        texto += f" Descrição: {r.descricao}."
    return f"{texto} Posso salvar?"


# --------------------------------------------------------------------------
# Gravação
# --------------------------------------------------------------------------


def _dinheiro(valor: Decimal | None) -> str | None:
    return None if valor is None else format(valor, "f")


def _repeticao(r: Rascunho) -> dict[str, str]:
    periodicidade = r.periodicidade or Periodicidade.NAO_REPETIR
    return {"periodicidade": periodicidade.value}


def _pedido(
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    r: Rascunho,
    *,
    confirmar_sobreposicao: bool,
) -> tuple[AcaoIdempotente, BaseModel, Callable[[], Awaitable[BaseModel]]]:
    """Corpo validado pelo schema do formulário e o serviço que grava."""
    comum: dict[str, Any] = {
        "nome": r.nome,
        "categoria_id": r.categoria_id,
        "descricao": r.descricao,
    }
    if r.tipo == TipoCadastro.ATIVIDADE:
        atividade = AtividadeCriacao.model_validate({
            **comum,
            "prioridade": r.prioridade,
            "data": r.data,
            "horario_inicial": r.horario_inicial,
            "horario_final": r.horario_final,
            "repeticao": _repeticao(r),
            "confirmar_sobreposicao": confirmar_sobreposicao,
        })
        return (
            AcaoIdempotente.CADASTRAR_ATIVIDADE,
            atividade,
            lambda: atividades.criar(sessao, contexto, atividade),
        )
    if r.tipo == TipoCadastro.IMPORTANCIA:
        importancia = ImportanciaCriacao.model_validate({
            **comum,
            "data_compromisso": r.data,
            "horario": r.horario,
            "possui_despesa": bool(r.possui_despesa),
            "valor_previsto": _dinheiro(r.valor) if r.possui_despesa else None,
            "repeticao": _repeticao(r),
        })
        return (
            AcaoIdempotente.CADASTRAR_IMPORTANCIA,
            importancia,
            lambda: importancias.criar(sessao, contexto, importancia),
        )
    movimentacao = {
        **comum,
        "valor": _dinheiro(r.valor),
        "data_movimentacao": r.data,
    }
    if r.tipo == TipoCadastro.RECEITA:
        receita = ReceitaCriacao.model_validate(movimentacao)
        return (
            AcaoIdempotente.CADASTRAR_RECEITA,
            receita,
            lambda: financeiro.criar_receita(sessao, contexto, receita),
        )
    despesa = DespesaCriacao.model_validate(movimentacao)
    return (
        AcaoIdempotente.CADASTRAR_DESPESA,
        despesa,
        lambda: financeiro.criar_despesa(sessao, contexto, despesa),
    )


async def salvar(
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    r: Rascunho,
    *,
    confirmar_sobreposicao: bool,
) -> uuid.UUID:
    """Grava o cadastro e devolve o id do registro criado.

    Erros do serviço (ex.: sobreposição) sobem como `ErroNegocio`; o
    SAVEPOINT desfaz só a tentativa, preservando o turno da conversa.
    """
    acao, conteudo, operacao = _pedido(
        sessao, contexto, r, confirmar_sobreposicao=confirmar_sobreposicao
    )
    async with sessao.begin_nested():
        resposta = await executar_idempotente(
            sessao,
            contexto,
            acao=acao,
            chave=f"assistente-{sessao_id.hex}",
            conteudo=conteudo,
            status_sucesso=201,
            operacao=operacao,
        )
    return uuid.UUID(str(resposta.corpo["id"]))
