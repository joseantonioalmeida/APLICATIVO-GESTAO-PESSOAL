"""Etapa 3 da assistente: importâncias, receitas e despesas por conversa."""

from http import HTTPStatus
from typing import Any

import httpx

from api_gestao_pessoal.schemas.assistente import AcaoFala, IntencaoFala
from api_gestao_pessoal.services.assistente.conversa import (
    MENSAGEM_PAGAMENTO_FUTURO,
)

from ..apoio.api import UsuarioTeste
from .util import InterpretadorRoteiro, fala, iniciar, responder

HOJE = "2026-10-13"  # terça-feira
SEXTA = "2026-10-16"
RECEITA = IntencaoFala.RECEITA
DESPESA = IntencaoFala.DESPESA
IMPORTANCIA = IntencaoFala.IMPORTANCIA


async def _get(
    cliente: httpx.AsyncClient, usuario: UsuarioTeste, url: str
) -> dict[str, Any]:
    resposta = await cliente.get(url, headers=usuario.cabecalhos)
    assert resposta.status_code == HTTPStatus.OK, resposta.text
    return resposta.json()


async def _conversa(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
    *falas: Any,
) -> list[dict[str, Any]]:
    """Programa as interpretações e devolve o estado após cada turno."""
    interpretador.programar(*falas)
    estado = await iniciar(cliente, usuario)
    estados = []
    for i in range(len(falas)):
        estado = await responder(cliente, usuario, estado, f"fala {i + 1}")
        estados.append(estado)
    return estados


async def test_receita_dita_em_uma_frase(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    resumo, final = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=RECEITA,
            nome="Salário",
            valor="2000.00",
            categoria="Salário",
            data=HOJE,
        ),
        fala(AcaoFala.CONFIRMAR, intencao=RECEITA),
    )
    assert resumo["mensagem"] == (
        "Receita: Salário, R$ 2.000,00, categoria Salário, recebida hoje. "
        "Posso salvar?"
    )
    assert resumo["rascunho"]["tipo"] == "RECEITA"
    assert resumo["rascunho"]["valor"] == "2000.00"
    assert final["etapa"] == "CONCLUIDA"
    assert final["mensagem"] == "Receita cadastrada."
    assert final["atividade_id"] is None
    mov = await _get(
        cliente,
        usuario,
        f"/api/v1/financeiro/movimentacoes/{final['registro_id']}",
    )
    assert mov["tipo"] == "RECEITA"
    assert mov["valor"] == "2000.00"
    assert mov["data_movimentacao"] == HOJE
    assert mov["categoria"]["nome"] == "Salário"


async def test_despesa_com_sugestao_e_confirmacao_repetida(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    sugestao, resumo, final = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=DESPESA,
            nome="Mercado",
            valor="50.00",
            data=HOJE,
            sugestao="Alimentação",
        ),
        fala(AcaoFala.CONFIRMAR, intencao=DESPESA),
        fala(AcaoFala.CONFIRMAR, intencao=DESPESA),
    )
    assert sugestao["mensagem"] == "Posso colocar na categoria Alimentação?"
    assert resumo["mensagem"] == (
        "Despesa: Mercado, R$ 50,00, categoria Alimentação, paga hoje. "
        "Posso salvar?"
    )
    assert final["mensagem"] == "Despesa cadastrada."
    # O mesmo "sim" reenviado após perda de conexão não grava de novo.
    repetida = await responder(cliente, usuario, resumo, "Sim")
    assert repetida == final
    lista = await _get(
        cliente, usuario, "/api/v1/financeiro/movimentacoes?mes=2026-10"
    )
    assert [m["id"] for m in lista["itens"]] == [final["registro_id"]]


async def test_despesa_futura_vira_importancia(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    oferta, categoria, resumo, final = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=DESPESA,
            nome="Pagar a internet",
            valor="99.90",
            data=SEXTA,
        ),
        fala(AcaoFala.CONFIRMAR, intencao=DESPESA),
        fala(intencao=IMPORTANCIA, categoria="Contas"),
        fala(AcaoFala.CONFIRMAR, intencao=IMPORTANCIA),
    )
    assert oferta["mensagem"] == MENSAGEM_PAGAMENTO_FUTURO
    assert oferta["rascunho"]["tipo"] == "DESPESA"
    assert categoria["rascunho"]["tipo"] == "IMPORTANCIA"
    assert categoria["rascunho"]["possui_despesa"] is True
    assert categoria["mensagem"].startswith(
        "Certo. Qual é a categoria? As opções são Compras, Contas"
    )
    assert resumo["mensagem"] == (
        "Pagar a internet em 16/10/2026 (sexta-feira), categoria Contas, "
        "despesa prevista de R$ 99,90. Posso salvar?"
    )
    assert final["mensagem"] == "Importância cadastrada."
    imp = await _get(
        cliente, usuario, f"/api/v1/importancias/{final['registro_id']}"
    )
    assert imp["possui_despesa"] is True
    assert imp["valor_previsto"] == "99.90"
    assert imp["data_compromisso"] == SEXTA
    # Nada entrou no Financeiro: o saldo só muda quando o pagamento ocorrer.
    lista = await _get(
        cliente, usuario, "/api/v1/financeiro/movimentacoes?mes=2026-10"
    )
    assert lista["itens"] == []


async def test_despesa_futura_recusada_pede_a_data_do_pagamento(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    _, recusa = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(intencao=DESPESA, nome="Mercado", valor="80.00", data=SEXTA),
        fala(AcaoFala.NEGAR, intencao=DESPESA),
    )
    assert recusa["mensagem"] == "Tudo bem. Em que dia foi o pagamento?"
    assert recusa["rascunho"]["tipo"] == "DESPESA"
    assert recusa["rascunho"]["data"] is None


async def test_importancia_sem_despesa_tem_lembrete_automatico(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    pergunta, resumo, final = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=IMPORTANCIA,
            nome="Aniversário da mãe",
            categoria="Pessoal",
            data="2026-10-20",
        ),
        fala(AcaoFala.NEGAR, intencao=IMPORTANCIA),
        fala(AcaoFala.CONFIRMAR, intencao=IMPORTANCIA),
    )
    assert pergunta["mensagem"] == "Esse compromisso tem um valor a pagar?"
    assert resumo["mensagem"] == (
        "Aniversário da mãe em 20/10/2026 (terça-feira), categoria Pessoal, "
        "sem despesa. Posso salvar?"
    )
    imp = await _get(
        cliente, usuario, f"/api/v1/importancias/{final['registro_id']}"
    )
    assert imp["possui_despesa"] is False
    # Lembrete automático: no dia, às 09:00 (sem horário no compromisso).
    assert imp["lembrete"]["antecedencia_dias"] == 0
    assert imp["lembrete"]["horario"] == "09:00"
    assert imp["lembrete"]["situacao"] == "PENDENTE"


async def test_importancia_repetida_com_horario(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    (resumo,) = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=IMPORTANCIA,
            nome="Pagar o aluguel",
            categoria="Contas",
            data="2026-11-10",
            horario_inicial="10:00",
            valor="1500.00",
            possui_despesa=True,
            periodicidade="MENSAL",
        ),
    )
    assert resumo["mensagem"] == (
        "Pagar o aluguel em 10/11/2026 (terça-feira) às 10h, categoria "
        "Contas, despesa prevista de R$ 1.500,00, repete todo mês. "
        "Posso salvar?"
    )
    assert resumo["rascunho"]["horario"] == "10:00"
    assert resumo["rascunho"]["horario_inicial"] is None


async def test_receita_futura_e_recusada(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    (estado,) = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=RECEITA,
            nome="Salário",
            valor="2000.00",
            categoria="Salário",
            data="2026-10-20",
        ),
    )
    assert estado["mensagem"] == (
        "A data do recebimento não pode ser futura. Em que dia você recebeu?"
    )


async def test_troca_de_tipo_mantem_os_dados(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    _, pergunta, trocado = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(intencao=DESPESA, nome="Aluguel", valor="1500.00", data=HOJE),
        fala(intencao=RECEITA),
        fala(AcaoFala.CONFIRMAR, intencao=RECEITA),
    )
    assert pergunta["mensagem"] == (
        "Você quer trocar para cadastrar uma receita? "
        "O que já foi dito será mantido."
    )
    assert pergunta["rascunho"]["tipo"] == "DESPESA"
    assert trocado["rascunho"]["tipo"] == "RECEITA"
    assert trocado["rascunho"]["nome"] == "Aluguel"
    assert trocado["rascunho"]["valor"] == "1500.00"
    assert trocado["mensagem"].startswith(
        "Certo. Qual é a categoria? As opções são Reembolsos, Rendimentos"
    )


async def test_tipo_dito_sozinho_inicia_as_perguntas(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    nome, valor = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(intencao=DESPESA),
        fala(intencao=DESPESA, nome="Farmácia", valor="12.999"),
    )
    assert nome["mensagem"] == "Qual é o nome da despesa?"
    assert valor["mensagem"] == (
        "Informe um valor com até duas casas decimais. Qual foi o valor pago?"
    )


async def test_categoria_de_outro_tipo_nao_gera_aviso_confuso(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    """O modelo deduziu "Moradia" (de despesa) para uma importância."""
    (estado,) = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=IMPORTANCIA,
            nome="Aluguel",
            categoria="Moradia",
            data="2026-12-05",
            valor="1500.00",
            possui_despesa=True,
        ),
    )
    assert "Não encontrei" not in estado["mensagem"]
    assert estado["mensagem"].startswith("Qual é a categoria?")
    assert "Contas" in estado["mensagem"]


async def test_confirmar_o_que_ja_estava_certo_nao_e_nao_entendi(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    """Na revisão, "não repete" para algo que já não repete."""
    resumo, depois = await _conversa(
        cliente,
        usuario,
        interpretador,
        fala(
            intencao=IMPORTANCIA,
            nome="Luz",
            categoria="Contas",
            data="2026-12-10",
            valor="300.00",
            possui_despesa=True,
        ),
        fala(intencao=IMPORTANCIA, periodicidade="NAO_REPETIR"),
    )
    assert resumo["mensagem"].endswith("Posso salvar?")
    assert depois["mensagem"] == "Certo. " + resumo["mensagem"]
    assert depois["etapa"] == "REVISAO"
