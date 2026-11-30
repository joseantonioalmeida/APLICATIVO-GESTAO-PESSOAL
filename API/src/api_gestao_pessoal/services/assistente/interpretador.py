"""Interpretação da fala por um modelo de linguagem (saída estruturada).

Provedores: Gemini (padrão, camada gratuita do Google AI Studio) e
Claude, escolhidos por `ASSISTENTE_PROVEDOR`.

O modelo só transforma a frase em campos e numa ação. Quem decide a
próxima pergunta, valida os dados e autoriza a gravação é a API
(`conversa.py`). Nenhum conteúdo da conversa vai para os logs.
"""

import logging
from dataclasses import dataclass
from datetime import date, timedelta
from typing import Protocol

import anthropic
from google import genai
from google.genai import errors as erros_gemini
from google.genai import types as tipos_gemini
from pydantic import ValidationError

from api_gestao_pessoal.erros import CodigoErro, ErroNegocio
from api_gestao_pessoal.schemas.assistente import NAO_ENTENDIDA, Interpretacao

logger = logging.getLogger(__name__)

MAX_TOKENS = 4000
DIAS_SEMANA = (
    "segunda-feira",
    "terça-feira",
    "quarta-feira",
    "quinta-feira",
    "sexta-feira",
    "sábado",
    "domingo",
)

PROMPT_SISTEMA = """\
Você interpreta frases de uma pessoa que conversa, em português do Brasil, \
com a assistente de voz do aplicativo MinhaVida para cadastrar um destes \
registros:
- ATIVIDADE: tarefa com horário para fazer (nome, categoria, prioridade, \
data, horário de início e de término). Ex.: "estudar amanhã das 7 às 8".
- IMPORTANCIA: compromisso, vencimento ou conta a pagar no futuro, para \
lembrar (nome, categoria, data, se tem valor a pagar e o valor previsto). \
Ex.: "tenho que pagar a internet sexta", "me lembra do aluguel dia dez", \
"aniversário da minha mãe dia 3".
- RECEITA: dinheiro que a pessoa já recebeu (nome, valor, categoria, \
data). Ex.: "recebi dois mil de salário hoje", "recebi o aluguel hoje".
- DESPESA: pagamento que a pessoa já fez (nome, valor, categoria, data). \
Ex.: "gastei cinquenta reais no mercado", "paguei o aluguel hoje".

A frase pode ter vindo de reconhecimento de fala: tolere erros de \
transcrição, números por extenso e falta de pontuação. Você não conversa \
com a pessoa e não decide nada sobre o cadastro: apenas extrai o que a \
frase diz, no formato pedido. A aplicação valida tudo depois.

Como preencher:
- intencao: o tipo de registro (ATIVIDADE, IMPORTANCIA, RECEITA ou \
DESPESA). Se o rascunho já tem um tipo, repita esse tipo, a menos que a \
pessoa peça claramente outro ("na verdade é uma receita"). Pagamento que \
ainda vai acontecer é IMPORTANCIA; pagamento já feito é DESPESA. Se a \
frase dá horário de início e de término ("das sete às oito"), é \
ATIVIDADE: importância tem no máximo um horário. Gasto dito com valor e \
sem indicar que ainda vai pagar ("cinema, oitenta reais, sábado") é \
DESPESA já feita. Use NENHUMA quando não dá para saber.
- acao:
  - INFORMAR: a frase traz ou corrige dados ("muda para prioridade média").
  - CONFIRMAR: concorda com a pergunta feita ("sim", "pode", "isso", \
"pode salvar", "salva mesmo assim", "tem sim").
  - NEGAR: discorda da pergunta feita sem trazer dado novo ("não", \
"outra categoria", "não tem valor").
  - CANCELAR: desiste do cadastro ("cancela", "esquece", "deixa pra lá").
  - NAO_ENTENDI: a frase é incompreensível ou não tem relação com o \
cadastro.
  Se a pessoa concorda e também traz dados ("pode, vai ser às oito"), \
use CONFIRMAR e preencha os campos. Se recusa e já diz o valor certo \
("não, é Trabalho"), use INFORMAR. Dizer só o tipo ("quero cadastrar uma \
despesa") é INFORMAR.
- campos: preencha somente o que a frase atual disser ou corrigir; use \
null para o resto. Não repita dados do rascunho que a frase não mencionou.
  - nome: curto, com inicial maiúscula, sem data, horário, valor, \
prioridade ou categoria ("Estudar matemática", "Pagar a internet", \
"Salário", "Mercado").
  - categoria: uma das categorias do tipo do registro, escrita exatamente \
como na lista, somente se a pessoa a disser.
  - prioridade: BAIXA, MEDIA ou ALTA, somente se dita (só atividades).
  - data: AAAA-MM-DD. Resolva "hoje", "ontem", "amanhã", "depois de \
amanhã", dias da semana e "dia 10" com o calendário enviado. Um dia da \
semana sem outra indicação é a próxima ocorrência dele a partir de hoje; \
em receita ou despesa ("paguei na segunda"), é a última que já passou.
  - horario_inicial e horario_final: HH:MM em 24 horas. "Sete da noite" é \
19:00, "duas da tarde" é 14:00, "meio-dia" é 12:00, "oito e meia da \
manhã" é 08:30. Sem período do dia, use o horário mais provável. "Das \
sete às oito da noite" é 19:00 a 20:00. "Por uma hora" define o horário \
final a partir do inicial. Em importância, use horario_inicial para o \
horário do compromisso, se dito.
  - valor: em reais, com ponto decimal e sem símbolo: "cinquenta reais" \
é "50.00", "dois mil" é "2000.00", "noventa e nove e noventa" é "99.90".
  - possui_despesa: em importância, true se há valor a pagar ou se a \
pessoa disse o valor; false se disse que não tem valor; senão null.
  - periodicidade: DIARIA, SEMANAL, MENSAL ou ANUAL se a pessoa disser \
que repete ("toda semana", "todo mês"); NAO_REPETIR se disser que não \
repete; senão null.
  - lembrete: o aplicativo avisa sozinho na hora das atividades e no dia \
das importâncias; um pedido de lembrete não é um campo, apenas ignore-o.
  - descricao: um detalhe extra que a pessoa pediu para anotar; senão null.
- categoria_sugerida: quando a frase traz o nome mas não a categoria, \
sugira a mais adequada da lista do tipo do registro (Estudar → Estudo, \
academia → Saúde, mercado → Alimentação, internet → Contas, salário → \
Salário). Use null se a categoria foi dita ou se não houver nome.
"""


@dataclass(frozen=True, slots=True)
class EntradaInterpretacao:
    """Contexto de um turno, montado pela conversa."""

    texto: str
    pergunta: str
    rascunho: dict[str, str]
    # Categorias ativas por tipo de registro (ATIVIDADE, RECEITA...).
    categorias: dict[str, list[str]]
    hoje: date
    historico: list[dict[str, str]]


class Interpretador(Protocol):
    """Transforma a frase em `Interpretacao` (os testes usam um falso)."""

    async def interpretar(
        self, entrada: EntradaInterpretacao
    ) -> Interpretacao: ...

    async def fechar(self) -> None: ...


def calendario(hoje: date) -> str:
    """Hoje e os próximos 13 dias com o dia da semana, para datas relativas."""
    linhas = []
    for deslocamento in range(14):
        dia = hoje + timedelta(days=deslocamento)
        rotulo = {0: " (hoje)", 1: " (amanhã)"}.get(deslocamento, "")
        linhas.append(
            f"{dia.isoformat()} {DIAS_SEMANA[dia.weekday()]}{rotulo}"
        )
    return "\n".join(linhas)


def montar_mensagem(entrada: EntradaInterpretacao) -> str:
    """Mensagem do turno: dados variáveis ficam fora do prompt de sistema."""
    rascunho = (
        "\n".join(
            f"- {campo}: {valor}" for campo, valor in entrada.rascunho.items()
        )
        or "(vazio)"
    )
    categorias = "\n".join(
        f"- {tipo}: {', '.join(nomes)}"
        for tipo, nomes in entrada.categorias.items()
    )
    historico = (
        "\n".join(f"{t['papel']}: {t['texto']}" for t in entrada.historico)
        or "(início da conversa)"
    )
    return (
        f"Categorias por tipo de registro:\n{categorias}\n\n"
        f"Calendário:\n{calendario(entrada.hoje)}\n\n"
        f"Rascunho atual:\n{rascunho}\n\n"
        f"Conversa até aqui:\n{historico}\n\n"
        f"Pergunta feita pela assistente: {entrada.pergunta}\n\n"
        f"Frase da pessoa: {entrada.texto}"
    )


class InterpretadorClaude:
    """Interpretador que chama a API do Claude."""

    def __init__(self, cliente: anthropic.AsyncAnthropic, modelo: str) -> None:
        self._cliente = cliente
        self._modelo = modelo

    async def interpretar(
        self, entrada: EntradaInterpretacao
    ) -> Interpretacao:
        try:
            resposta = await self._cliente.messages.parse(
                model=self._modelo,
                max_tokens=MAX_TOKENS,
                system=PROMPT_SISTEMA,
                messages=[
                    {"role": "user", "content": montar_mensagem(entrada)}
                ],
                output_format=Interpretacao,
                # Extração curta: pouco raciocínio e resposta mais rápida.
                output_config={"effort": "low"},
            )
        except anthropic.APIError as exc:
            # Só o tipo do erro: a mensagem poderia ecoar o conteúdo.
            logger.warning("falha ao interpretar fala: %s", type(exc).__name__)
            raise ErroNegocio(CodigoErro.ASSISTENTE_INDISPONIVEL) from None
        if (
            resposta.stop_reason != "end_turn"
            or resposta.parsed_output is None
        ):
            # Recusa, limite de tokens ou saída vazia: pede para repetir.
            logger.info("fala não interpretada: %s", resposta.stop_reason)
            return NAO_ENTENDIDA
        return resposta.parsed_output

    async def fechar(self) -> None:
        await self._cliente.close()


STATUS_LIMITE_DE_USO = 429


class InterpretadorGemini:
    """Interpretador que chama a API do Gemini (Google AI Studio)."""

    def __init__(self, cliente: genai.Client, modelo: str) -> None:
        self._cliente = cliente
        self._modelo = modelo

    async def interpretar(
        self, entrada: EntradaInterpretacao
    ) -> Interpretacao:
        try:
            resposta = await self._cliente.aio.models.generate_content(
                model=self._modelo,
                contents=montar_mensagem(entrada),
                config=tipos_gemini.GenerateContentConfig(
                    system_instruction=PROMPT_SISTEMA,
                    response_mime_type="application/json",
                    response_schema=Interpretacao,
                ),
            )
        except erros_gemini.APIError as exc:
            # Só o status: a mensagem do provedor poderia ecoar o conteúdo.
            logger.warning("falha ao interpretar fala: status %s", exc.code)
            if exc.code == STATUS_LIMITE_DE_USO:
                raise ErroNegocio(CodigoErro.ASSISTENTE_LIMITE_USO) from None
            raise ErroNegocio(CodigoErro.ASSISTENTE_INDISPONIVEL) from None
        except Exception as exc:  # rede, tempo esgotado etc.
            logger.warning("falha ao interpretar fala: %s", type(exc).__name__)
            raise ErroNegocio(CodigoErro.ASSISTENTE_INDISPONIVEL) from None
        if isinstance(resposta.parsed, Interpretacao):
            return resposta.parsed
        try:
            return Interpretacao.model_validate_json(resposta.text or "")
        except ValidationError:
            # Bloqueio de segurança, corte ou JSON inválido: pede para repetir.
            logger.info("fala não interpretada")
            return NAO_ENTENDIDA

    async def fechar(self) -> None:
        await self._cliente.aio.aclose()
