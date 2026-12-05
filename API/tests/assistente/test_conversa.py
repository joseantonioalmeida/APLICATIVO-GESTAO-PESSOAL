"""Etapa 1 da assistente: cadastrar uma atividade conversando por texto."""

from datetime import date, timedelta
from http import HTTPStatus
from typing import Any

import httpx
from fastapi import FastAPI

from api_gestao_pessoal.routers.assistente import obter_interpretador
from api_gestao_pessoal.schemas.assistente import AcaoFala, IntencaoFala
from api_gestao_pessoal.services.assistente.interpretador import (
    calendario,
)

from ..apoio.api import UsuarioTeste, criar_usuario
from ..apoio.relogio import RelogioFixo
from ..atividades.util import criar as criar_atividade
from .util import (
    AMANHA,
    URL,
    InterpretadorRoteiro,
    atividades_do_dia,
    fala,
    iniciar,
    responder,
)

RESUMO_ALTA = (
    "Estudar matemática amanhã, das 19h às 20h, categoria Estudo, "
    "prioridade alta. Posso salvar?"
)


async def _ate_o_resumo(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> dict[str, Any]:
    """Conversa de referência até a leitura do resumo."""
    interpretador.programar(
        fala(
            nome="Estudar matemática",
            data=AMANHA,
            prioridade="ALTA",
            sugestao="Estudo",
        ),
        fala(
            AcaoFala.CONFIRMAR, horario_inicial="19:00", horario_final="20:00"
        ),
    )
    estado = await iniciar(cliente, usuario)
    estado = await responder(
        cliente,
        usuario,
        estado,
        "Quero estudar matemática amanhã, com prioridade alta.",
    )
    assert estado["mensagem"] == "Posso colocar na categoria Estudo?"
    estado = await responder(
        cliente, usuario, estado, "Pode. Vai ser das sete às oito da noite."
    )
    assert estado["etapa"] == "REVISAO"
    assert estado["mensagem"] == RESUMO_ALTA
    return estado


async def test_conversa_de_referencia_cadastra_apos_o_sim(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    estado = await iniciar(cliente, usuario)
    assert estado["mensagem"] == "Seja bem-vindo à Agefin, o que você deseja?"
    assert estado["etapa"] == "COLETANDO"
    assert estado["versao"] == 1

    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    assert estado["rascunho"]["categoria"]["nome"] == "Estudo"
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []

    interpretador.programar(fala(prioridade="MEDIA"))
    estado = await responder(
        cliente, usuario, estado, "Muda para prioridade média."
    )
    assert estado["etapa"] == "REVISAO"
    assert estado["mensagem"] == (
        "Certo. Estudar matemática amanhã, das 19h às 20h, categoria "
        "Estudo, prioridade média. Posso salvar?"
    )

    interpretador.programar(fala(AcaoFala.CONFIRMAR))
    estado = await responder(cliente, usuario, estado, "Sim.")
    assert estado["etapa"] == "CONCLUIDA"
    assert estado["mensagem"] == "Atividade cadastrada."

    itens = await atividades_do_dia(cliente, usuario, AMANHA)
    assert len(itens) == 1
    atividade = itens[0]
    assert atividade["id"] == estado["atividade_id"]
    assert atividade["nome"] == "Estudar matemática"
    assert atividade["categoria"]["nome"] == "Estudo"
    assert atividade["prioridade"] == "MEDIA"
    assert atividade["horario_inicial"] == "19:00"
    assert atividade["horario_final"] == "20:00"
    assert atividade["situacao"] == "PENDENTE"


async def test_interpretador_recebe_contexto_do_turno(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    await _ate_o_resumo(cliente, usuario, interpretador)
    primeiro, segundo = interpretador.pedidos
    assert primeiro.pergunta == "Seja bem-vindo à Agefin, o que você deseja?"
    assert primeiro.hoje == date(2026, 10, 13)
    assert primeiro.categorias["ATIVIDADE"][-1] == "Outros"
    assert "Estudo" in primeiro.categorias["ATIVIDADE"]
    assert "Salário" in primeiro.categorias["RECEITA"]
    assert "Alimentação" in primeiro.categorias["DESPESA"]
    assert "Contas" in primeiro.categorias["IMPORTANCIA"]
    assert primeiro.rascunho == {}
    assert segundo.pergunta == "Posso colocar na categoria Estudo?"
    assert segundo.rascunho["nome"] == "Estudar matemática"
    assert segundo.historico[-1]["texto"] == (
        "Posso colocar na categoria Estudo?"
    )


async def test_sim_antes_do_resumo_nao_grava(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    interpretador.programar(
        fala(AcaoFala.CONFIRMAR),
        fala(nome="Correr no parque", data=AMANHA),
        fala(AcaoFala.CONFIRMAR),
    )
    estado = await iniciar(cliente, usuario)
    estado = await responder(cliente, usuario, estado, "Sim")
    assert estado["mensagem"] == "Qual é o nome da atividade?"
    estado = await responder(
        cliente, usuario, estado, "Correr no parque amanhã"
    )
    assert estado["mensagem"].startswith("Qual é a categoria? As opções são")
    assert estado["mensagem"].endswith(" ou Outros.")
    estado = await responder(cliente, usuario, estado, "Sim")
    assert estado["etapa"] == "COLETANDO"
    assert estado["mensagem"].startswith("Desculpe, não entendi.")
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []


async def test_recusar_sugestao_lista_as_categorias(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    interpretador.programar(
        fala(nome="Ler um livro", sugestao="Estudo"),
        fala(AcaoFala.NEGAR),
        fala(categoria="lazer"),
    )
    estado = await iniciar(cliente, usuario)
    estado = await responder(cliente, usuario, estado, "Ler um livro")
    estado = await responder(cliente, usuario, estado, "Não")
    assert estado["mensagem"].startswith("Qual é a categoria?")
    estado = await responder(cliente, usuario, estado, "Lazer")
    assert estado["rascunho"]["categoria"]["nome"] == "Lazer"
    assert estado["mensagem"] == "Qual é a prioridade: baixa, média ou alta?"


async def test_cancelar_antes_de_salvar_nao_grava(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    interpretador.programar(fala(AcaoFala.CANCELAR))
    estado = await responder(cliente, usuario, estado, "Cancela")
    assert estado["etapa"] == "CANCELADA"
    assert estado["mensagem"] == "Tudo bem, cancelei o cadastro."
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []

    # Um "sim" atrasado não reabre nem grava.
    repetida = await responder(cliente, usuario, estado, "Sim")
    assert repetida["etapa"] == "CANCELADA"
    assert interpretador.roteiro == []
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []


async def test_cancelar_pela_rota_descarta_rascunho(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    resposta = await cliente.delete(
        f"{URL}/{estado['id']}", headers=usuario.cabecalhos
    )
    assert resposta.status_code == HTTPStatus.NO_CONTENT
    final = await responder(cliente, usuario, estado, "Sim")
    assert final["etapa"] == "CANCELADA"
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []


async def test_repetir_confirmacao_nao_duplica(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    interpretador.programar(fala(AcaoFala.CONFIRMAR))
    primeira = await responder(cliente, usuario, estado, "Sim")
    # Mesma confirmação reenviada após perda de conexão.
    segunda = await responder(cliente, usuario, estado, "Sim")
    assert segunda == primeira
    assert len(interpretador.pedidos) == 3
    assert len(await atividades_do_dia(cliente, usuario, AMANHA)) == 1


async def test_sobreposicao_pergunta_antes_de_salvar(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    await criar_atividade(
        cliente,
        usuario,
        nome="Aula de inglês",
        data=AMANHA,
        horario_inicial="19:30",
        horario_final="21:00",
    )
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    interpretador.programar(fala(AcaoFala.CONFIRMAR))
    estado = await responder(cliente, usuario, estado, "Sim")
    assert estado["etapa"] == "REVISAO"
    assert estado["mensagem"] == (
        "Esse horário se sobrepõe a Aula de inglês, das 19h30 às 21h. "
        "Quer salvar mesmo assim?"
    )
    assert len(await atividades_do_dia(cliente, usuario, AMANHA)) == 1

    interpretador.programar(fala(AcaoFala.CONFIRMAR))
    estado = await responder(cliente, usuario, estado, "Salva mesmo assim")
    assert estado["etapa"] == "CONCLUIDA"
    assert len(await atividades_do_dia(cliente, usuario, AMANHA)) == 2


async def test_sobreposicao_recusada_pede_novo_horario(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    await criar_atividade(
        cliente,
        usuario,
        data=AMANHA,
        horario_inicial="19:00",
        horario_final="20:00",
    )
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    interpretador.programar(
        fala(AcaoFala.CONFIRMAR),
        fala(AcaoFala.NEGAR),
        fala(horario_inicial="21:00", horario_final="22:00"),
    )
    estado = await responder(cliente, usuario, estado, "Sim")
    estado = await responder(cliente, usuario, estado, "Não")
    assert estado["mensagem"] == (
        "Tudo bem. Qual é o horário de início e de término?"
    )
    estado = await responder(cliente, usuario, estado, "Das nove às dez")
    assert estado["etapa"] == "REVISAO"
    assert "das 21h às 22h" in estado["mensagem"]


async def test_dados_invalidos_sao_recusados_com_aviso(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    interpretador.programar(
        fala(
            nome="Yoga",
            categoria="Saúde",
            prioridade="BAIXA",
            data="2026-02-30",
            horario_inicial="20:00",
            horario_final="19:00",
        ),
        fala(categoria="Culinária"),
    )
    estado = await iniciar(cliente, usuario)
    estado = await responder(cliente, usuario, estado, "Yoga ...")
    assert estado["mensagem"] == (
        "Não entendi a data. O horário final deve ser posterior ao horário "
        "inicial. Para qual dia?"
    )
    assert estado["rascunho"]["horario_inicial"] == "20:00"
    assert estado["rascunho"]["horario_final"] is None
    estado = await responder(cliente, usuario, estado, "Culinária")
    assert estado["mensagem"] == (
        "Não encontrei a categoria Culinária. Para qual dia?"
    )
    assert estado["rascunho"]["categoria"]["nome"] == "Saúde"


async def test_sem_tipo_pergunta_o_que_cadastrar(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    interpretador.programar(
        fala(AcaoFala.NAO_ENTENDI, intencao=IntencaoFala.NENHUMA),
        fala(AcaoFala.NEGAR, intencao=IntencaoFala.NENHUMA),
    )
    estado = await iniciar(cliente, usuario)
    estado = await responder(cliente, usuario, estado, "Hum")
    assert estado["mensagem"] == (
        "Desculpe, não entendi. Pode repetir ou digitar? O que você quer "
        "cadastrar: uma atividade, uma importância, uma receita ou uma "
        "despesa?"
    )
    estado = await responder(cliente, usuario, estado, "Nada, não")
    assert estado["etapa"] == "CANCELADA"


async def test_versao_desatualizada_e_recusada(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    interpretador: InterpretadorRoteiro,
) -> None:
    estado = await _ate_o_resumo(cliente, usuario, interpretador)
    antigo = estado | {"versao": estado["versao"] - 1}
    corpo = await responder(
        cliente, usuario, antigo, "Sim", esperado=HTTPStatus.CONFLICT
    )
    assert corpo["codigo"] == "SESSAO_ASSISTENTE_DESATUALIZADA"
    assert corpo["detalhes"]["sessao"]["mensagem"] == RESUMO_ALTA
    assert await atividades_do_dia(cliente, usuario, AMANHA) == []


async def test_sessao_de_outro_usuario_nao_e_encontrada(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
) -> None:
    estado = await iniciar(cliente, usuario)
    outro = await criar_usuario(cliente)
    await responder(
        cliente, outro, estado, "Oi", esperado=HTTPStatus.NOT_FOUND
    )
    resposta = await cliente.delete(
        f"{URL}/{estado['id']}", headers=outro.cabecalhos
    )
    assert resposta.status_code == HTTPStatus.NOT_FOUND


async def test_sessao_expira_apos_30_minutos(
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
    relogio: RelogioFixo,
) -> None:
    estado = await iniciar(cliente, usuario)
    relogio.avancar(timedelta(minutes=30))
    corpo = await responder(
        cliente, usuario, estado, "Oi", esperado=HTTPStatus.GONE
    )
    assert corpo["codigo"] == "SESSAO_ASSISTENTE_ENCERRADA"


async def test_sem_interpretador_responde_indisponivel(
    app_assistente: FastAPI,
    cliente: httpx.AsyncClient,
    usuario: UsuarioTeste,
) -> None:
    # Sem ANTHROPIC_API_KEY o lifespan não cria o interpretador.
    del app_assistente.dependency_overrides[obter_interpretador]
    resposta = await cliente.post(URL, headers=usuario.cabecalhos)
    assert resposta.status_code == HTTPStatus.SERVICE_UNAVAILABLE
    assert resposta.json()["codigo"] == "ASSISTENTE_INDISPONIVEL"


def test_calendario_resolve_dias_relativos() -> None:
    linhas = calendario(date(2026, 10, 13)).splitlines()
    assert linhas[0] == "2026-10-13 terça-feira (hoje)"
    assert linhas[1] == "2026-10-14 quarta-feira (amanhã)"
    assert linhas[4] == "2026-10-17 sábado"
    assert len(linhas) == 14
