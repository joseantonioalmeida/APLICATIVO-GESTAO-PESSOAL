# Operação da API MinhaVida

Guia independente de plataforma (a plataforma de deploy ainda não foi escolhida). Nada aqui foi executado em ambiente real.

## 1. Processos

| Processo | Comando | Observações |
| --- | --- | --- |
| API | `uv run uvicorn api_gestao_pessoal.main:app --host 0.0.0.0 --port 8000` (atrás de proxy com TLS) | Vários *workers* são seguros: a consistência vem do banco (travas consultivas, `ON CONFLICT`, `SKIP LOCKED`) |
| Processador de lembretes | `uv run python -m api_gestao_pessoal.jobs.processar_lembretes` | **Um processo basta**; mais de um é seguro (`SKIP LOCKED`). Encerra com `SIGTERM`/`SIGINT` após o item corrente. `--uma-vez` roda um ciclo (útil para *cron*) e sai com código 1 se algum item falhou |
| Migrações | `uv run alembic upgrade head` | Rodar **antes** de subir a nova versão. A cabeça atual é `0002` |

Saúde: `GET /saude` (liveness) e `GET /saude/pronto` (readiness com `SELECT 1`).

### Contêineres

O `compose.yaml` da raiz define `db`, `migrar` (uma vez), `api` (2 *workers*, `/saude/pronto` como healthcheck), `lembretes` (com `init` e 30 s de encerramento) e `web` (perfil opcional). Imagem da API: multiestágio, usuário sem privilégios, sistema de arquivos somente leitura, sem *capabilities*. Para produção, use `AMBIENTE=producao` e SMTP no `.env`, `API_BIND`/`WEB_BIND` atrás do proxy com TLS e remova a publicação da porta do banco.

## 2. Configuração (variáveis de ambiente / `.env`)

Obrigatórias em produção: `DATABASE_URL` (`postgresql+psycopg://…`), `JWT_SEGREDO` (≥ 32 bytes, gere com `python -c "import secrets; print(secrets.token_urlsafe(32))"`), `AMBIENTE=producao`, `EMAIL_MODO=smtp` com `SMTP_HOST`, `SMTP_REMETENTE` (e credenciais se houver) e `SMTP_SEGURANCA` diferente de `nenhuma`.
Em produção a aplicação **recusa iniciar** com `EMAIL_MODO=memoria|console`, Argon2id abaixo do piso (custo 3, 64 MiB) ou SMTP sem criptografia.
Opcionais: `LOG_NIVEL`, `DB_*`, `JWT_VALIDADE_MINUTOS` (5–1440), `LEMBRETES_INTERVALO_S` (60), `LEMBRETES_LOTE` (100), `LEMBRETES_JANELA_DIAS` (8) e `CORS_ORIGENS` (só para clientes web).

## 3. Banco de dados

- PostgreSQL 15 ou superior (os testes usam 15 em contêiner e 16 localmente).
- Usuário da aplicação sem privilégio de DDL em produção; o usuário de migração é separado.
- Alterações de esquema só por Alembic, com *downgrade* testado (`tests/esquema`).

## 4. Backup e restauração (proposta a validar)

`pg_dump` diário com retenção de 7 dias (RPO 24 h, RTO 4 h) e **teste de restauração periódico** em ambiente descartável. Notificações e lembretes fazem parte do banco; a retirada dos registros de `requisicao_idempotente` ainda não tem rotina (ver §7).

## 5. Job de lembretes: atraso e parada

Se o processador ficar parado, os lembretes vencidos são processados ao voltar, **enquanto a data do compromisso não tiver passado**; depois disso a versão vira `CANCELADO` sem notificação (DEC-MV-20). Monitore: quantidade de `lembrete_importancia` com `situacao='PENDENTE' AND agendado_para < now() - interval '15 minutes'` (deve ser ~0).

## 6. Limitação de tentativas de login (DEC-MV-21)

O login é limitado **pela própria API**, por IP: no máximo `LOGIN_MAX_TENTATIVAS` (padrão 5) tentativas com senha errada a cada `LOGIN_JANELA_S` (padrão 900 s = 15 minutos). Passou do limite, `POST /api/v1/auth/login` responde **429** (`LOGIN_TENTATIVAS_EXCEDIDAS`) com `Retry-After` em segundos, até a janela acabar, **mesmo com a senha certa** e sem conferir a senha (não gasta o Argon2id).

Como funciona (`services/limite_login.py`, tabela `tentativa_login`, migração 0006):

- Cada tentativa **reserva uma vaga antes** de a senha ser conferida, num único `INSERT ... ON CONFLICT DO UPDATE` atômico. Tentativas simultâneas não passam do limite, nem com várias máquinas ou *workers*.
- Senha errada mantém a vaga gasta. **Login correto devolve a vaga**: o uso normal não consome o limite, e quem tem conta própria não "zera" as falhas entre as tentativas.
- A janela é fixa, contada da primeira tentativa; passada, a contagem recomeça. Linhas com mais de duas janelas são apagadas junto com as tentativas novas.
- Só o HMAC do IP (chave: `JWT_SEGREDO`) é guardado, nunca o endereço. IPv6 é agrupado por /64.

**IP do cliente.** Atrás de proxy, defina `IP_CLIENTE_CABECALHO` com o cabeçalho que o proxy preenche e **sobrescreve** (no Fly.io: `Fly-Client-IP`, já definido no `fly.toml`). Sem a variável, vale o endereço da conexão. Nunca aponte para um cabeçalho que o cliente consiga enviar sem o proxy reescrevê-lo (como `X-Forwarded-For` em geral): o limite seria contornável.

Limites conhecidos:

- Quem divide um IP (rede corporativa, CGNAT) divide as 5 tentativas.
- Não há limite por conta: um atacante com muitos IPs ainda pode tentar uma mesma conta, contido apenas pelo custo do Argon2id.
- `POST /api/v1/auth/recuperacao/*` e o registro **não** têm limite por IP na API. O código de recuperação já é limitado a 5 tentativas por emissão e o reenvio, a 1 por minuto por conta; se quiser mais, configure no proxy/WAF (~5 req/min por IP).

A recuperação de senha revela se um e-mail tem conta (decisão DEC-MV-10, opção A, aceita).

## 7. Riscos remanescentes

| Risco | Situação |
| --- | --- |
| Força bruta de login | Limite de 5 tentativas por IP a cada 15 min na API (§6); resta o risco de quem divide o IP e de muitos IPs contra uma conta |
| Enumeração de contas | Aceita (DEC-MV-10) |
| Token em poder de terceiros vale até expirar (24 h) | Aceito (DEC-MV-09); troca de senha invalida os anteriores |
| Crescimento de `requisicao_idempotente` | Sem rotina de limpeza; definir prazo de garantia contra reenvio antes de criar uma |
| Lembretes atrasados se o job parar | Monitoramento do §5 |
| Primeira consulta de séries muito antigas materializa muitas linhas (≈ 0,5 s para 5 anos de série diária) | Medido; custo único por série |
| Sem *push* do dispositivo | Só notificações internas (sino); push exigiria cadastro de dispositivos |
| Aplicativo guarda o token só em memória | Login a cada abertura; persistência exige armazenamento seguro (decisão pendente) |

## 8. Checklist de produção

- [ ] `AMBIENTE=producao`, `JWT_SEGREDO` gerado e guardado em cofre de segredos
- [ ] SMTP real testado (recuperação de senha de ponta a ponta)
- [ ] TLS no proxy; porta do banco não exposta
- [ ] `IP_CLIENTE_CABECALHO` configurado atrás do proxy, para o limite de login (§6)
- [ ] `alembic upgrade head` aplicado; backup e restauração testados
- [ ] Processador de lembretes em execução e monitorado
- [ ] `/saude/pronto` no balanceador
- [ ] `uv run pytest -q`, `ruff check --no-fix .`, `ruff format --check .` e `pyright` limpos na versão implantada
