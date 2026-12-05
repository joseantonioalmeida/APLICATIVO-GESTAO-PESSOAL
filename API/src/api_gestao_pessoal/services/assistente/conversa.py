"""Motor da conversa da assistente de voz.

A API controla a conversa: o interpretador só diz o que a frase contém.
Aqui ficam a validação dos campos, a escolha do tipo de cadastro e a
autorização da gravação. As regras de cada tipo (perguntas, resumo e
serviço que grava) ficam em `cadastros.py`.

Regras principais (plano_assistente_de_voz.md):
- só um "sim" dado ao último resumo lido autoriza a gravação;
- qualquer correção invalida o resumo e gera um novo;
- cancelar antes da gravação não altera nenhum dado;
- pagamento futuro vira importância, não despesa (11.4.4).
"""

import unicodedata
import uuid
from dataclasses import dataclass, field
from datetime import time, timedelta
from decimal import Decimal

from pydantic_core import PydanticCustomError
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from api_gestao_pessoal.erros import CodigoErro, ErroNegocio
from api_gestao_pessoal.models import SessaoAssistente
from api_gestao_pessoal.models.enums import EtapaAssistente, Prioridade
from api_gestao_pessoal.schemas.assistente import (
    CAMPOS_VAZIOS,
    AcaoFala,
    CamposFala,
    IntencaoFala,
    Interpretacao,
    Periodicidade,
    RascunhoSaida,
    RespostaEntrada,
    SessaoAssistenteResposta,
    TipoCadastro,
)
from api_gestao_pessoal.schemas.atividade import (
    MENSAGEM_HORARIO_FINAL,
    TAMANHO_MAXIMO_DESCRICAO,
    TAMANHO_MAXIMO_NOME,
    TAMANHO_MINIMO_NOME,
    CategoriaRef,
)
from api_gestao_pessoal.schemas.comum import (
    conversor_valor,
    converter_data,
    converter_horario,
)
from api_gestao_pessoal.services.assistente.cadastros import (
    MENSAGEM_CADASTRADO,
    NOME_DO_TIPO,
    PERGUNTAS,
    CampoPendente,
    Catalogos,
    Categoria,
    Rascunho,
    carregar_catalogos,
    hora_falada,
    lista_falada,
    proxima_pergunta,
    resumo,
    salvar,
    trocar_tipo,
)
from api_gestao_pessoal.services.assistente.interpretador import (
    EntradaInterpretacao,
    Interpretador,
)
from api_gestao_pessoal.services.trava import ModoTrava, travar_usuario
from api_gestao_pessoal.tempo import ContextoUsuario

DURACAO_SESSAO = timedelta(minutes=30)
TURNOS_NO_HISTORICO = 10
TURNOS_ENVIADOS_AO_MODELO = 6

SAUDACAO = "Seja bem-vindo à Agefin, o que você deseja?"
MENSAGEM_NAO_ENTENDI = "Desculpe, não entendi. Pode repetir ou digitar?"
MENSAGEM_CANCELADO = "Tudo bem, cancelei o cadastro."
MENSAGEM_PAGAMENTO_FUTURO = (
    "Esse pagamento ainda vai acontecer. "
    "Quer criar uma importância para lembrar dele?"
)
TIPO_DA_INTENCAO = {
    IntencaoFala.ATIVIDADE: TipoCadastro.ATIVIDADE,
    IntencaoFala.IMPORTANCIA: TipoCadastro.IMPORTANCIA,
    IntencaoFala.RECEITA: TipoCadastro.RECEITA,
    IntencaoFala.DESPESA: TipoCadastro.DESPESA,
}
PERGUNTA_DATA_PAGAMENTO = PERGUNTAS[TipoCadastro.DESPESA]["data"]
_validar_valor = conversor_valor("VALOR_INVALIDO", "Não entendi o valor.")


@dataclass(slots=True)
class Turno:
    """Resultado de um turno, antes de ser gravado na sessão."""

    rascunho: Rascunho
    etapa: EtapaAssistente
    campo_pendente: str | None
    avisos: list[str] = field(default_factory=list)
    registro_id: uuid.UUID | None = None


# --------------------------------------------------------------------------
# Aplicação dos campos interpretados (sempre validados aqui)
# --------------------------------------------------------------------------


def _normalizar(texto: str) -> str:
    sem_acento = unicodedata.normalize("NFKD", texto)
    return (
        ""
        .join(c for c in sem_acento if not unicodedata.combining(c))
        .casefold()
        .strip()
    )


def encontrar_categoria(
    nome: str, catalogo: list[Categoria]
) -> Categoria | None:
    alvo = _normalizar(nome)
    return next((c for c in catalogo if _normalizar(c.nome) == alvo), None)


def _aplicar_nome(r: Rascunho, valor: str, avisos: list[str]) -> bool:
    nome = valor.strip()
    if not TAMANHO_MINIMO_NOME <= len(nome) <= TAMANHO_MAXIMO_NOME:
        avisos.append("O nome precisa ter entre 3 e 100 caracteres.")
        return False
    nome = nome[0].upper() + nome[1:]
    if nome == r.nome:
        return False
    r.nome = nome
    return True


def _aplicar_categoria(
    r: Rascunho, valor: str, catalogos: Catalogos, avisos: list[str]
) -> bool:
    if r.tipo is None:
        return False  # sem tipo, não há catálogo para conferir
    categoria = encontrar_categoria(valor, catalogos[r.tipo])
    if categoria is None:
        # Categoria de outro tipo (ex.: Moradia, de despesa, numa
        # importância) é dedução do modelo, não fala da pessoa: ignora em
        # silêncio; a pergunta seguinte já lista as opções válidas.
        de_outro_tipo = any(
            encontrar_categoria(valor, lista) is not None
            for tipo, lista in catalogos.items()
            if tipo != r.tipo
        )
        if not de_outro_tipo:
            avisos.append(f"Não encontrei a categoria {valor.strip()}.")
        return False
    if categoria.id == r.categoria_id:
        return False
    r.categoria_id, r.categoria_nome = categoria.id, categoria.nome
    r.sugestao_id = r.sugestao_nome = None
    return True


def _aplicar_data(r: Rascunho, valor: str, avisos: list[str]) -> bool:
    try:
        data = converter_data(valor.strip())
    except PydanticCustomError:
        avisos.append("Não entendi a data.")
        return False
    if data == r.data:
        return False
    r.data = data
    return True


def _horario(valor: str | None, avisos: list[str]) -> time | None:
    if valor is None:
        return None
    try:
        return converter_horario(valor.strip())
    except PydanticCustomError:
        avisos.append("Não entendi o horário.")
        return None


def _aplicar_horarios(
    r: Rascunho, campos: CamposFala, avisos: list[str]
) -> bool:
    if r.tipo == TipoCadastro.IMPORTANCIA:
        horario = _horario(campos.horario_inicial, avisos)
        if horario is None or horario == r.horario:
            return False
        r.horario = horario
        return True
    if r.tipo in {TipoCadastro.RECEITA, TipoCadastro.DESPESA}:
        return False  # movimentações não têm horário
    inicial = _horario(campos.horario_inicial, avisos) or r.horario_inicial
    final = _horario(campos.horario_final, avisos) or r.horario_final
    if inicial is not None and final is not None and final <= inicial:
        avisos.append(f"{MENSAGEM_HORARIO_FINAL}.")
        final = None
    alterou = (inicial, final) != (r.horario_inicial, r.horario_final)
    r.horario_inicial, r.horario_final = inicial, final
    return alterou


def _aplicar_valor(r: Rascunho, valor: str, avisos: list[str]) -> bool:
    try:
        convertido: Decimal = _validar_valor(valor.strip())
    except PydanticCustomError as erro:
        avisos.append(erro.message().rstrip(".") + ".")
        return False
    if convertido == r.valor:
        return False
    r.valor = convertido
    return True


def _aplicar_periodicidade(
    r: Rascunho, valor: Periodicidade, avisos: list[str]
) -> bool:
    if r.tipo in {TipoCadastro.RECEITA, TipoCadastro.DESPESA}:
        return False
    if valor == Periodicidade.ANUAL and r.tipo == TipoCadastro.ATIVIDADE:
        avisos.append(
            "Atividades podem repetir todo dia, toda semana ou todo mês."
        )
        return False
    novo = None if valor == Periodicidade.NAO_REPETIR else valor
    if novo == r.periodicidade:
        return False
    r.periodicidade = novo
    return True


def _aplicar_descricao(r: Rascunho, valor: str, avisos: list[str]) -> bool:
    descricao = valor.strip() or None
    if descricao is not None and len(descricao) > TAMANHO_MAXIMO_DESCRICAO:
        avisos.append("A descrição pode ter no máximo 200 caracteres.")
        return False
    if descricao == r.descricao:
        return False
    r.descricao = descricao
    return True


def _aplicar_simples(r: Rascunho, campos: CamposFala) -> bool:
    """Prioridade (atividades) e "tem despesa?" (importâncias)."""
    alterou = False
    if campos.prioridade is not None and r.tipo == TipoCadastro.ATIVIDADE:
        prioridade = Prioridade(campos.prioridade)
        alterou = prioridade != r.prioridade
        r.prioridade = prioridade
    if (
        campos.possui_despesa is not None
        and r.tipo == TipoCadastro.IMPORTANCIA
        and campos.possui_despesa != r.possui_despesa
    ):
        r.possui_despesa = campos.possui_despesa
        alterou = True
    return alterou


def _conferir_datas(
    r: Rascunho, contexto: ContextoUsuario, avisos: list[str]
) -> None:
    """Regras que dependem de hoje: data do recebimento."""
    if r.tipo == TipoCadastro.RECEITA and r.data and r.data > contexto.hoje:
        avisos.append("A data do recebimento não pode ser futura.")
        r.data = None


def mesclar(
    r: Rascunho,
    interpretacao: Interpretacao,
    catalogos: Catalogos,
    contexto: ContextoUsuario,
    avisos: list[str],
) -> bool:
    """Aplica os campos citados na frase; devolve se algo mudou."""
    campos = interpretacao.campos
    alteracoes = [
        campos.nome is not None and _aplicar_nome(r, campos.nome, avisos),
        campos.categoria is not None
        and _aplicar_categoria(r, campos.categoria, catalogos, avisos),
        campos.data is not None and _aplicar_data(r, campos.data, avisos),
        _aplicar_horarios(r, campos, avisos),
        campos.valor is not None and _aplicar_valor(r, campos.valor, avisos),
        campos.periodicidade is not None
        and _aplicar_periodicidade(r, campos.periodicidade, avisos),
        campos.descricao is not None
        and _aplicar_descricao(r, campos.descricao, avisos),
        _aplicar_simples(r, campos),
    ]
    if r.tipo is not None and r.categoria_id is None:
        sugestao = interpretacao.categoria_sugerida
        encontrada = sugestao and encontrar_categoria(
            sugestao, catalogos[r.tipo]
        )
        if encontrada:
            r.sugestao_id, r.sugestao_nome = encontrada.id, encontrada.nome
    _conferir_datas(r, contexto, avisos)
    alterou = any(alteracoes)
    if alterou:
        r.aguardando_sobreposicao = False
    return alterou


# --------------------------------------------------------------------------
# Decisão do turno
# --------------------------------------------------------------------------


def _perguntar(
    turno: Turno,
    catalogos: Catalogos,
    contexto: ContextoUsuario,
    *,
    prefixo: str = "",
    listar_categorias: bool = False,
) -> str:
    """Escolhe a próxima pergunta (ou o resumo) e monta a fala."""
    proxima = proxima_pergunta(
        turno.rascunho, catalogos, listar_categorias=listar_categorias
    )
    if proxima is None:
        turno.etapa = EtapaAssistente.REVISAO
        turno.campo_pendente = CampoPendente.CONFIRMACAO
        pergunta = resumo(turno.rascunho, contexto.hoje)
    else:
        turno.etapa = EtapaAssistente.COLETANDO
        turno.campo_pendente, pergunta = proxima
    return " ".join(p for p in (*turno.avisos, prefixo, pergunta) if p)


def _descrever_conflitos(erro: ErroNegocio) -> str:
    conflitos = (erro.detalhes or {}).get("conflitos", [])
    partes = [
        f"{c['nome']}, das "
        f"{hora_falada(time.fromisoformat(c['horario_inicial']))} às "
        f"{hora_falada(time.fromisoformat(c['horario_final']))}"
        for c in conflitos
    ]
    return lista_falada(partes) or "outra atividade"


async def _salvar(
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    turno: Turno,
    *,
    confirmar_sobreposicao: bool,
) -> str:
    r = turno.rascunho
    if r.tipo is None:
        msg = "gravação sem tipo de cadastro"
        raise RuntimeError(msg)
    try:
        registro = await salvar(
            sessao,
            contexto,
            sessao_id,
            r,
            confirmar_sobreposicao=confirmar_sobreposicao,
        )
    except ErroNegocio as erro:
        turno.etapa = EtapaAssistente.REVISAO
        if erro.codigo == CodigoErro.SOBREPOSICAO_HORARIO:
            r.aguardando_sobreposicao = True
            turno.campo_pendente = CampoPendente.SOBREPOSICAO
            return (
                f"Esse horário se sobrepõe a {_descrever_conflitos(erro)}. "
                "Quer salvar mesmo assim?"
            )
        if erro.codigo != CodigoErro.VALIDACAO:
            raise
        # Regra do cadastro manual não atendida: pede a correção.
        motivo = erro.campos[0].mensagem if erro.campos else erro.mensagem
        turno.campo_pendente = CampoPendente.ALTERACAO
        return f"Não consegui salvar: {motivo.rstrip('.')}. O que quer mudar?"
    turno.etapa = EtapaAssistente.CONCLUIDA
    turno.campo_pendente = None
    turno.registro_id = registro
    return MENSAGEM_CADASTRADO[r.tipo]


async def _decidir_revisao(  # noqa: PLR0913
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    turno: Turno,
    *,
    acao: AcaoFala,
    catalogos: Catalogos,
) -> str:
    """Turno sem alteração de campos depois do resumo."""
    r = turno.rascunho
    if turno.campo_pendente == CampoPendente.SOBREPOSICAO:
        if acao == AcaoFala.CONFIRMAR:
            return await _salvar(
                sessao, contexto, sessao_id, turno, confirmar_sobreposicao=True
            )
        if acao == AcaoFala.NEGAR:
            r.horario_inicial = r.horario_final = None
            r.aguardando_sobreposicao = False
            return _perguntar(turno, catalogos, contexto, prefixo="Tudo bem.")
    elif turno.campo_pendente == CampoPendente.CONFIRMACAO:
        if acao == AcaoFala.CONFIRMAR:
            return await _salvar(
                sessao,
                contexto,
                sessao_id,
                turno,
                confirmar_sobreposicao=False,
            )
        if acao == AcaoFala.NEGAR:
            turno.campo_pendente = CampoPendente.ALTERACAO
            return "O que você quer mudar?"
    return _perguntar(turno, catalogos, contexto, prefixo=MENSAGEM_NAO_ENTENDI)


def _responder_proposta(
    turno: Turno, acao: AcaoFala, catalogos: Catalogos
) -> tuple[bool, str]:
    """Resposta a "quer trocar de tipo?" ou "quer criar uma importância?".

    Devolve (tipo mudou, prefixo da próxima fala).
    """
    r = turno.rascunho
    pendente = turno.campo_pendente
    if r.tipo_proposto is None or pendente not in {
        CampoPendente.TROCA_TIPO,
        CampoPendente.CONVERTER_EM_IMPORTANCIA,
    }:
        return False, ""
    if acao == AcaoFala.CONFIRMAR:
        trocar_tipo(r, r.tipo_proposto, catalogos)
        return True, "Certo."
    if acao == AcaoFala.NEGAR:
        r.tipo_proposto = None
        if pendente == CampoPendente.CONVERTER_EM_IMPORTANCIA:
            r.data = None  # despesa só com pagamento já feito
        return False, "Tudo bem."
    return False, ""


def _definir_tipo(
    turno: Turno, interpretacao: Interpretacao
) -> tuple[bool, str | None]:
    """Fixa o tipo na primeira menção; outro tipo depois vira pergunta.

    Devolve (tipo definido agora, pergunta de troca a fazer).
    """
    r = turno.rascunho
    novo = TIPO_DA_INTENCAO.get(interpretacao.intencao)
    if novo is None or novo == r.tipo:
        return False, None
    if r.tipo is None:
        r.tipo = novo
        return True, None
    if interpretacao.acao != AcaoFala.INFORMAR:
        return False, None
    r.tipo_proposto = novo
    turno.etapa = EtapaAssistente.COLETANDO
    turno.campo_pendente = CampoPendente.TROCA_TIPO
    return False, (
        f"Você quer trocar para cadastrar {NOME_DO_TIPO[novo]}? "
        "O que já foi dito será mantido."
    )


def _respostas_curtas(
    turno: Turno, acao: AcaoFala, pendente: str | None
) -> tuple[bool, bool]:
    """ "Sim"/"não" para sugestão de categoria e "tem despesa?".

    Devolve (algo mudou, listar as categorias).
    """
    r = turno.rascunho
    if pendente == CampoPendente.SUGESTAO_CATEGORIA:
        if acao == AcaoFala.CONFIRMAR and r.sugestao_id is not None:
            r.categoria_id, r.categoria_nome = r.sugestao_id, r.sugestao_nome
            r.sugestao_id = r.sugestao_nome = None
            return True, False
        if acao == AcaoFala.NEGAR and r.categoria_id is None:
            r.sugestao_id = r.sugestao_nome = None
            return False, True
    if pendente == CampoPendente.POSSUI_DESPESA and r.possui_despesa is None:
        if acao == AcaoFala.CONFIRMAR:
            r.possui_despesa = True
            return True, False
        if acao == AcaoFala.NEGAR:
            r.possui_despesa = False
            return True, False
    return False, False


async def decidir(  # noqa: PLR0911, PLR0913
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    turno: Turno,
    *,
    interpretacao: Interpretacao,
    catalogos: Catalogos,
) -> str:
    """Aplica a interpretação ao turno e devolve a próxima fala."""
    acao = interpretacao.acao
    r = turno.rascunho
    if acao == AcaoFala.CANCELAR:
        turno.etapa, turno.campo_pendente = EtapaAssistente.CANCELADA, None
        return MENSAGEM_CANCELADO
    pendente = turno.campo_pendente
    trocou, prefixo = _responder_proposta(turno, acao, catalogos)
    if pendente in {
        CampoPendente.TROCA_TIPO,
        CampoPendente.CONVERTER_EM_IMPORTANCIA,
    }:
        definido, troca = False, None  # a resposta já trata do tipo
    else:
        definido, troca = _definir_tipo(turno, interpretacao)
    if troca is not None:
        return troca
    alterou = mesclar(r, interpretacao, catalogos, contexto, turno.avisos)
    if (
        pendente == CampoPendente.CONVERTER_EM_IMPORTANCIA
        and acao == AcaoFala.NEGAR
        and r.data is None
    ):
        # Continua como despesa: o que falta agora é o dia já passado.
        turno.etapa = EtapaAssistente.COLETANDO
        turno.campo_pendente = CampoPendente.DATA
        return " ".join([*turno.avisos, "Tudo bem.", PERGUNTA_DATA_PAGAMENTO])
    curtas, listar = _respostas_curtas(turno, acao, pendente)
    if listar and not alterou:
        return _perguntar(turno, catalogos, contexto, listar_categorias=True)
    if (
        r.tipo == TipoCadastro.DESPESA
        and r.data is not None
        and r.data > contexto.hoje
    ):
        r.tipo_proposto = TipoCadastro.IMPORTANCIA
        turno.etapa = EtapaAssistente.COLETANDO
        turno.campo_pendente = CampoPendente.CONVERTER_EM_IMPORTANCIA
        return " ".join([*turno.avisos, MENSAGEM_PAGAMENTO_FUTURO])
    if alterou or trocou or definido or curtas or prefixo:
        if not prefixo and turno.etapa == EtapaAssistente.REVISAO:
            prefixo = "Certo."
        return _perguntar(turno, catalogos, contexto, prefixo=prefixo)
    return await _sem_alteracao(
        sessao,
        contexto,
        sessao_id,
        turno,
        interpretacao=interpretacao,
        catalogos=catalogos,
        pendente=pendente,
    )


async def _sem_alteracao(  # noqa: PLR0913
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    turno: Turno,
    *,
    interpretacao: Interpretacao,
    catalogos: Catalogos,
    pendente: str | None,
) -> str:
    """Turno que não mudou o rascunho: revisão, recusa ou não entendido.

    `pendente` é o campo pendente do início do turno.
    """
    acao = interpretacao.acao
    if (
        acao == AcaoFala.INFORMAR
        and interpretacao.campos != CAMPOS_VAZIOS
        and not turno.avisos
    ):
        # Confirmou algo que já estava assim ("não repete"): não é um
        # "não entendi"; segue com a pergunta ou o resumo.
        return _perguntar(turno, catalogos, contexto, prefixo="Certo.")
    if turno.etapa == EtapaAssistente.REVISAO:
        return await _decidir_revisao(
            sessao, contexto, sessao_id, turno, acao=acao, catalogos=catalogos
        )
    if (
        pendente == CampoPendente.TIPO
        and turno.rascunho.vazio()
        and acao == AcaoFala.NEGAR
    ):
        turno.etapa, turno.campo_pendente = EtapaAssistente.CANCELADA, None
        return "Tudo bem. Se precisar, é só me chamar."
    if turno.avisos:
        return _perguntar(turno, catalogos, contexto)
    return _perguntar(turno, catalogos, contexto, prefixo=MENSAGEM_NAO_ENTENDI)


# --------------------------------------------------------------------------
# Sessão: iniciar, responder, cancelar
# --------------------------------------------------------------------------


def _registro(s: SessaoAssistente) -> uuid.UUID | None:
    return s.atividade_id or s.importancia_id or s.movimentacao_id


def montar_resposta(s: SessaoAssistente) -> SessaoAssistenteResposta:
    r = Rascunho.model_validate(s.rascunho)
    categoria = (
        CategoriaRef(id=r.categoria_id, nome=r.categoria_nome)
        if r.categoria_id is not None and r.categoria_nome is not None
        else None
    )
    return SessaoAssistenteResposta(
        id=s.id,
        etapa=s.etapa,
        versao=s.versao,
        mensagem=s.mensagem,
        rascunho=RascunhoSaida(
            tipo=r.tipo,
            nome=r.nome,
            categoria=categoria,
            prioridade=r.prioridade,
            data=r.data,
            horario_inicial=r.horario_inicial,
            horario_final=r.horario_final,
            horario=r.horario,
            valor=r.valor,
            possui_despesa=r.possui_despesa,
            descricao=r.descricao,
        ),
        registro_id=_registro(s),
        atividade_id=s.atividade_id,
        expira_em=s.expira_em,
    )


def _hora(valor: time | None) -> str | None:
    return valor.strftime("%H:%M") if valor else None


def _rascunho_para_modelo(r: Rascunho) -> dict[str, str]:
    """Rascunho em texto, só com o que já foi entendido."""
    valores = {
        "tipo": r.tipo.value if r.tipo else None,
        "nome": r.nome,
        "categoria": r.categoria_nome,
        "categoria sugerida (aguardando resposta)": r.sugestao_nome,
        "prioridade": r.prioridade.value if r.prioridade else None,
        "data": r.data.isoformat() if r.data else None,
        "horario_inicial": _hora(r.horario_inicial or r.horario),
        "horario_final": _hora(r.horario_final),
        "valor": format(r.valor, "f") if r.valor is not None else None,
        "possui_despesa": (
            None if r.possui_despesa is None else str(r.possui_despesa)
        ),
        "periodicidade": r.periodicidade.value if r.periodicidade else None,
        "descricao": r.descricao,
    }
    return {k: v for k, v in valores.items() if v is not None}


async def _obter(
    sessao: AsyncSession, contexto: ContextoUsuario, sessao_id: uuid.UUID
) -> SessaoAssistente:
    """Sessão do próprio usuário (outra pessoa recebe 404)."""
    encontrada = await sessao.scalar(
        select(SessaoAssistente)
        .where(
            SessaoAssistente.id == sessao_id,
            SessaoAssistente.usuario_id == contexto.usuario_id,
        )
        .execution_options(populate_existing=True)
    )
    if encontrada is None:
        raise ErroNegocio(CodigoErro.RECURSO_NAO_ENCONTRADO)
    return encontrada


def _encerrada(s: SessaoAssistente) -> bool:
    return s.etapa in {EtapaAssistente.CONCLUIDA, EtapaAssistente.CANCELADA}


def _desatualizada(s: SessaoAssistente) -> ErroNegocio:
    return ErroNegocio(
        CodigoErro.SESSAO_ASSISTENTE_DESATUALIZADA,
        detalhes={"sessao": montar_resposta(s).model_dump(mode="json")},
    )


def _guardar_registro(
    s: SessaoAssistente, tipo: TipoCadastro | None, registro: uuid.UUID
) -> None:
    if tipo == TipoCadastro.ATIVIDADE:
        s.atividade_id = registro
    elif tipo == TipoCadastro.IMPORTANCIA:
        s.importancia_id = registro
    else:
        s.movimentacao_id = registro


async def iniciar(
    sessao: AsyncSession, contexto: ContextoUsuario
) -> SessaoAssistenteResposta:
    nova = SessaoAssistente(
        usuario_id=contexto.usuario_id,
        etapa=EtapaAssistente.COLETANDO,
        versao=1,
        rascunho=Rascunho().model_dump(mode="json"),
        historico=[{"papel": "Assistente", "texto": SAUDACAO}],
        mensagem=SAUDACAO,
        campo_pendente=CampoPendente.TIPO,
        expira_em=contexto.agora + DURACAO_SESSAO,
    )
    sessao.add(nova)
    await sessao.flush()
    return montar_resposta(nova)


async def responder(
    sessao: AsyncSession,
    contexto: ContextoUsuario,
    sessao_id: uuid.UUID,
    entrada: RespostaEntrada,
    interpretador: Interpretador,
) -> SessaoAssistenteResposta:
    """Processa um turno. Chamada externa ocorre fora da transação."""
    atual = await _obter(sessao, contexto, sessao_id)
    if _encerrada(atual):
        # Nova tentativa após perda de conexão: devolve o estado final.
        return montar_resposta(atual)
    if atual.expira_em <= contexto.agora:
        raise ErroNegocio(CodigoErro.SESSAO_ASSISTENTE_ENCERRADA)
    if entrada.versao != atual.versao:
        raise _desatualizada(atual)
    catalogos = await carregar_catalogos(sessao)
    versao_lida = atual.versao
    pedido = EntradaInterpretacao(
        texto=entrada.texto,
        pergunta=atual.mensagem,
        rascunho=_rascunho_para_modelo(
            Rascunho.model_validate(atual.rascunho)
        ),
        categorias={
            tipo.value: [c.nome for c in lista]
            for tipo, lista in catalogos.items()
        },
        hoje=contexto.hoje,
        historico=atual.historico[-TURNOS_ENVIADOS_AO_MODELO:],
    )
    # Não segura conexão nem trava enquanto o modelo responde.
    await sessao.rollback()
    interpretacao = await interpretador.interpretar(pedido)

    await travar_usuario(sessao, contexto.usuario_id, ModoTrava.EXCLUSIVA)
    atual = await _obter(sessao, contexto, sessao_id)
    if _encerrada(atual) or atual.versao != versao_lida:
        raise _desatualizada(atual)  # outro turno chegou antes
    turno = Turno(
        rascunho=Rascunho.model_validate(atual.rascunho),
        etapa=atual.etapa,
        campo_pendente=atual.campo_pendente,
    )
    mensagem = await decidir(
        sessao,
        contexto,
        atual.id,
        turno,
        interpretacao=interpretacao,
        catalogos=catalogos,
    )
    atual.rascunho = turno.rascunho.model_dump(mode="json")
    atual.etapa = turno.etapa
    atual.campo_pendente = turno.campo_pendente
    if turno.registro_id is not None:
        _guardar_registro(atual, turno.rascunho.tipo, turno.registro_id)
    atual.mensagem = mensagem
    atual.versao += 1
    atual.expira_em = contexto.agora + DURACAO_SESSAO
    atual.historico = [
        *atual.historico,
        {"papel": "Pessoa", "texto": entrada.texto},
        {"papel": "Assistente", "texto": mensagem},
    ][-TURNOS_NO_HISTORICO:]
    await sessao.flush()
    return montar_resposta(atual)


async def cancelar(
    sessao: AsyncSession, contexto: ContextoUsuario, sessao_id: uuid.UUID
) -> None:
    """Descarta o rascunho; uma sessão já concluída não muda."""
    await travar_usuario(sessao, contexto.usuario_id, ModoTrava.EXCLUSIVA)
    atual = await _obter(sessao, contexto, sessao_id)
    if _encerrada(atual):
        return
    atual.etapa = EtapaAssistente.CANCELADA
    atual.campo_pendente = None
    atual.mensagem = MENSAGEM_CANCELADO
    atual.versao += 1
    await sessao.flush()
