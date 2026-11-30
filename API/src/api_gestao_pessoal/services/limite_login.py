"""Limite de tentativas de login por origem (IP).

Cada tentativa reserva uma vaga na janela da origem ANTES de a senha ser
conferida. A reserva é um único `INSERT ... ON CONFLICT DO UPDATE`
atômico, confirmado na hora: tentativas simultâneas não passam do limite,
e a origem esgotada é recusada (429) sem gastar o hash da senha.

- Senha errada: a vaga fica gasta.
- Login correto: a vaga é devolvida. Assim o uso normal não consome o
  limite, e quem tem uma conta própria não "zera" as falhas misturando
  logins válidos entre as tentativas.
- A janela é fixa, contada da primeira tentativa. Passada a janela, a
  contagem recomeça.

Só o HMAC do IP é guardado, nunca o endereço. IPv6 é agrupado por /64:
uma rede inteira não ganha 2^64 chances por trocar de endereço.
"""

import hashlib
import hmac
import ipaddress
import logging
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta
from math import ceil

from fastapi import Request
from pydantic import SecretStr
from sqlalchemy import case, delete, func, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from api_gestao_pessoal.erros import CodigoErro, ErroNegocio
from api_gestao_pessoal.models import TentativaLogin
from api_gestao_pessoal.settings import Settings

logger = logging.getLogger(__name__)

ORIGEM_DESCONHECIDA = "desconhecida"
PREFIXO_IPV6 = 64
# Linhas cuja janela terminou há mais de duas janelas são apagadas.
JANELAS_DE_RETENCAO = 2


@dataclass(frozen=True, slots=True)
class LimiteLogin:
    max_tentativas: int
    janela: timedelta
    segredo: SecretStr


def configurar(settings: Settings) -> LimiteLogin:
    return LimiteLogin(
        max_tentativas=settings.LOGIN_MAX_TENTATIVAS,
        janela=timedelta(seconds=settings.LOGIN_JANELA_S),
        segredo=settings.JWT_SEGREDO,
    )


def normalizar_origem(candidato: str | None) -> str:
    if not candidato:
        return ORIGEM_DESCONHECIDA
    try:
        ip = ipaddress.ip_address(candidato.split("%", 1)[0])
    except ValueError:
        return ORIGEM_DESCONHECIDA
    if isinstance(ip, ipaddress.IPv6Address):
        if ip.ipv4_mapped is not None:
            return str(ip.ipv4_mapped)
        return str(ipaddress.ip_network(f"{ip}/{PREFIXO_IPV6}", strict=False))
    return str(ip)


def origem_do_cliente(request: Request, cabecalho: str | None) -> str:
    """IP do cliente: do cabeçalho do proxy de borda, se configurado."""
    candidato: str | None = None
    if cabecalho is not None:
        bruto = request.headers.get(cabecalho)
        if bruto:
            candidato = bruto.split(",", 1)[0].strip()
        else:
            logger.warning(
                "cabeçalho %s ausente; usando o endereço da conexão",
                cabecalho,
            )
    if candidato is None and request.client is not None:
        candidato = request.client.host
    return normalizar_origem(candidato)


def chave_da_origem(origem: str, segredo: SecretStr) -> str:
    """HMAC-SHA256 (hex, 64 caracteres) da origem; o IP não é guardado."""
    return hmac.new(
        segredo.get_secret_value().encode(),
        f"login-ip|{origem}".encode(),
        hashlib.sha256,
    ).hexdigest()


async def reservar_tentativa(
    sessao: AsyncSession, chave: str, agora: datetime, limite: LimiteLogin
) -> None:
    """Reserva uma vaga e confirma; sem vaga, lança 429 (`Retry-After`)."""
    expirada = TentativaLogin.janela_inicio_em <= agora - limite.janela
    reserva = (
        insert(TentativaLogin)
        .values(
            id=uuid.uuid7(),
            chave_hash=chave,
            tentativas=1,
            janela_inicio_em=agora,
        )
        .on_conflict_do_update(
            index_elements=[TentativaLogin.chave_hash],
            set_={
                # Teto em max + 1: o contador não cresce sem limite.
                "tentativas": case(
                    (expirada, 1),
                    else_=func.least(
                        TentativaLogin.tentativas + 1,
                        limite.max_tentativas + 1,
                    ),
                ),
                "janela_inicio_em": case(
                    (expirada, agora), else_=TentativaLogin.janela_inicio_em
                ),
                "atualizado_em": func.now(),
            },
        )
        .returning(TentativaLogin.tentativas, TentativaLogin.janela_inicio_em)
    )
    linha = (await sessao.execute(reserva)).one()
    await sessao.execute(
        delete(TentativaLogin)
        .where(
            TentativaLogin.janela_inicio_em
            < agora - limite.janela * JANELAS_DE_RETENCAO
        )
        .execution_options(synchronize_session=False)
    )
    await sessao.commit()
    if linha.tentativas > limite.max_tentativas:
        restante = linha.janela_inicio_em + limite.janela - agora
        espera = max(1, ceil(restante.total_seconds()))
        logger.warning(
            "login bloqueado por excesso de tentativas (origem %s…)",
            chave[:8],
        )
        raise ErroNegocio(
            CodigoErro.LOGIN_TENTATIVAS_EXCEDIDAS,
            cabecalhos={"Retry-After": str(espera)},
        )


async def devolver_tentativa(
    sessao: AsyncSession, chave: str, agora: datetime, limite: LimiteLogin
) -> None:
    """Devolve a vaga de um login correto (só dentro da mesma janela)."""
    await sessao.execute(
        update(TentativaLogin)
        .where(
            TentativaLogin.chave_hash == chave,
            TentativaLogin.janela_inicio_em > agora - limite.janela,
        )
        .values(
            tentativas=func.greatest(TentativaLogin.tentativas - 1, 0),
            atualizado_em=func.now(),
        )
        .execution_options(synchronize_session=False)
    )
    await sessao.commit()
