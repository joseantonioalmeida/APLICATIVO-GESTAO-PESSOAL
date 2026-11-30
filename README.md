# MinhaVida

[![CI](https://github.com/joseantonioalmeida/APLICATIVO-GESTAO-PESSOAL/actions/workflows/ci.yml/badge.svg)](https://github.com/joseantonioalmeida/APLICATIVO-GESTAO-PESSOAL/actions/workflows/ci.yml)

Aplicativo móvel de **gestão pessoal e finanças**: o usuário organiza as atividades do dia, acompanha contas e compromissos (importâncias), controla receitas e despesas e cadastra tudo também por **conversa com um assistente de voz**.

Projeto Integrador. O aplicativo (Flutter) roda no celular Android e conversa com uma API (FastAPI + PostgreSQL) hospedada na nuvem do **Fly.io**.

| | |
| --- | --- |
| **API em produção** | https://minhavida-api.fly.dev ([documentação interativa](https://minhavida-api.fly.dev/docs)) |
| **Baixar o aplicativo (Android)** | [Releases do GitHub](https://github.com/joseantonioalmeida/APLICATIVO-GESTAO-PESSOAL/releases/latest): baixe o `.apk` e instale |
| **Atualizações** | O próprio aplicativo avisa quando há versão nova |

> Para instalar o APK, o Android pede para permitir "instalar apps desconhecidos". Isso é normal fora da Play Store e pode vir acompanhado de um aviso do Play Protect.

---

## Funcionalidades

- **Conta:** cadastro, login e recuperação de senha em 3 passos (código de 8 dígitos enviado por e-mail). A sessão fica guardada no cofre do aparelho: o app abre direto na tela inicial, sem pedir o login de novo, até a sessão vencer (24 horas).
- **Início:** resumo do dia e do mês (saldo, despesas, importâncias pendentes), atividades de hoje, próximas importâncias, movimentações recentes e acessos rápidos.
- **Atividades:** cadastro com categoria, prioridade e horários, repetição diária, semanal ou mensal, conclusão e reabertura, filtros, busca e edição de uma ocorrência ou da série.
- **Importâncias:** compromissos, contas e vencimentos, com valor previsto, repetição (inclusive anual), situação (pendente, atrasada, concluída/paga) e **registro de pagamento**, que cria uma nova despesa ou vincula uma existente.
- **Financeiro:** receitas e despesas por mês, saldo, comparação com o período anterior, gráfico diário, categorias e lista de movimentações com filtros.
- **Avisos automáticos:** toda importância avisa no dia do compromisso (no horário dele ou às 09:00) e toda atividade avisa no horário de início. Os avisos aparecem no sino do aplicativo e como **notificações do Android**, inclusive com o app fechado.
- **Assistente de voz:** cadastra atividade, importância, receita ou despesa por conversa (fala ou texto), pedindo o que faltar e confirmando antes de salvar. Usa a IA do Google (Gemini) ou, opcionalmente, o Claude.
- **Atualização pelo próprio app:** ao abrir, o aplicativo consulta a API e oferece baixar e instalar a versão nova.

As regras de cada tela estão na especificação do projeto: [`API/CLAUDE.md`](API/CLAUDE.md).

## Arquitetura

```mermaid
flowchart LR
    cel["Celular Android<br/>(app Flutter)"] -- HTTPS --> proxy["Proxy do Fly.io"]
    subgraph fly["Fly.io (região São Paulo)"]
        proxy --> api["API<br/>FastAPI"]
        lem["Processador de<br/>lembretes"] --> db[("PostgreSQL 15<br/>volume persistente")]
        api --> db
    end
    api -- HTTPS --> gem["Google Gemini<br/>(assistente)"]
    api -- SMTP/TLS --> mail["Gmail<br/>(recuperação de senha)"]
    cel -. baixa o APK .-> gh["GitHub Releases"]
```

- **API e lembretes** usam a mesma imagem Docker; só o comando muda. Todo o estado fica no PostgreSQL.
- **Migrações** (Alembic) rodam sozinhas antes de cada versão nova entrar no ar.
- **Banco** sem porta pública: só a API e os lembretes o acessam, pela rede privada.
- O **aplicativo não fica na nuvem**: é instalado no celular a partir do APK.

## Tecnologias

| Parte | Tecnologias |
| --- | --- |
| API | Python 3.14, FastAPI, SQLAlchemy 2 (assíncrono), Alembic, Pydantic, Argon2id, JWT |
| Banco | PostgreSQL 15 |
| IA | Google Gemini (padrão) ou Claude, escolhido por `ASSISTENTE_PROVEDOR` |
| Aplicativo | Flutter 3.47, Dart, notificações locais, reconhecimento e síntese de voz do aparelho |
| Qualidade | pytest (Testcontainers), ruff, pyright, `flutter analyze`, `flutter test` |
| Infraestrutura | Docker e Docker Compose (desenvolvimento), Fly.io (produção), GitHub Releases (APK), GitHub Actions (integração contínua) |
| Gerenciador Python | [uv](https://docs.astral.sh/uv/) |

## Estrutura do repositório

```
API/                      servidor
  src/api_gestao_pessoal/   código (routers, services, models, schemas, jobs)
  alembic/                  migrações do banco
  tests/                    testes (unidade, integração, desempenho, avaliação do assistente)
  docs/                     arquitetura, decisões, auditorias e operação
  fly.toml                  implantação da API no Fly.io
  deploy/banco/fly.toml     implantação do PostgreSQL no Fly.io
MOBILE/                   aplicativo Flutter
  lib/                      telas, dados (repositório), avisos, voz, atualização
  test/                     testes de widget, fluxos e integração com a API
  android/ ios/ web/        projetos de cada plataforma
compose.yaml              pilha local completa (banco, migrações, API, lembretes, web)
.env.exemplo              modelo das variáveis de ambiente
```

## Rodando na sua máquina (Docker)

```bash
cp .env.exemplo .env
# edite o .env: POSTGRES_PASSWORD e JWT_SEGREDO (os comandos de geração estão no arquivo)
docker compose up -d --build                  # banco + migrações + API + lembretes
docker compose --profile web up -d --build    # o mesmo, mais o aplicativo no navegador
```

| Serviço | O que faz | Endereço |
| --- | --- | --- |
| `db` | PostgreSQL 15 (dados no volume `postgres_data`) | `127.0.0.1:5432` |
| `migrar` | aplica `alembic upgrade head` e termina | — |
| `api` | servidor HTTP (documentação em `/docs`) | http://localhost:8000 |
| `lembretes` | gera as notificações do sino | — |
| `web` (perfil `web`) | aplicativo no navegador, só para desenvolvimento | http://localhost:3000 |

No dia a dia:

```bash
docker compose ps                       # estado e saúde dos serviços
docker compose logs -f api lembretes    # logs (o código de "Esqueceu a senha" aparece aqui)
docker compose up -d --build            # depois de um git pull
docker compose down                     # para tudo (os dados ficam)
docker compose down -v                  # para tudo e APAGA o banco
```

Notas:

- O `.env` fica só na sua máquina (não vai para o Git). Use senhas sem caracteres especiais de URL (`openssl rand -hex 16`).
- Com `EMAIL_MODO=console` (padrão do `.env.exemplo`), o e-mail de recuperação não é enviado: o código aparece no log da API.
- O assistente de voz precisa de `GEMINI_API_KEY` no `.env` (chave gratuita em aistudio.google.com). Sem ela, só o assistente fica indisponível; o resto funciona.
- Celular físico ou emulador Android não rodam em contêiner: veja [`MOBILE/README.md`](MOBILE/README.md).

## Desenvolvimento

- **API** (sem contêiner da API, com recarga automática): [`API/README.md`](API/README.md).
- **Aplicativo** (Flutter instalado, modo demonstração sem servidor, testes): [`MOBILE/README.md`](MOBILE/README.md).

### Testes e qualidade

```bash
# API (a partir de API/) - os testes usam Testcontainers e precisam do Docker
uv run ruff check . && uv run ruff format --check . && uv run pyright && uv run pytest

# Aplicativo (a partir de MOBILE/)
flutter analyze && flutter test
```

**Integração contínua:** a cada push no `main` e em todo pull request, o GitHub Actions roda o lint, os tipos e os testes da API e do app, valida o `compose.yaml` e constrói a imagem da API (`.github/workflows/ci.yml`). Uma mudança que quebre algum desses passos aparece como ✗ no pull request.

Na última rodada completa (30/11/2026): API com 493 testes passando, aplicativo com 73, e lint e tipagem sem erros. A suíte padrão da API não chama a IA real; a bateria de conversas do assistente contra o modelo fica à parte (`uv run pytest -m avaliacao`).

## Publicação

A produção está no Fly.io: apps `minhavida-api` (processos `app` e `lembretes`) e `minhavida-db`, região `gru` (São Paulo). Os segredos (senha do banco, `JWT_SEGREDO`, chave do Gemini, SMTP) ficam no cofre do Fly (`fly secrets`), nunca no código.

**Mudou só a API:**

```bash
cd API
uv run ruff check . && uv run pyright && uv run pytest     # tudo limpo antes de publicar
fly deploy -a minhavida-api --ha=false --local-only        # as migrações rodam antes da versão nova
curl https://minhavida-api.fly.dev/saude/pronto            # {"situacao":"pronto"}
```

Todos os usuários passam a ver a mudança na hora, sem APK novo.

**Mudou o aplicativo:**

1. Aumente a versão em `MOBILE/pubspec.yaml` (`0.2.1+3` → `0.2.2+4`). O número depois do `+` precisa **sempre crescer**: é com ele que o app decide se há atualização.
2. Gere o APK de release assinado, apontando para a API de produção:
   `flutter build apk --release --dart-define=API_URL=https://minhavida-api.fly.dev`
3. Crie uma Release no GitHub (tag `v0.2.2`) e anexe o `MinhaVida-0.2.2.apk`.
4. Anuncie a versão para a API (não precisa de novo deploy):

   ```bash
   fly secrets set -a minhavida-api APP_VERSAO_CODIGO=4 APP_VERSAO_NOME=0.2.2 \
     APP_APK_URL=https://github.com/joseantonioalmeida/APLICATIVO-GESTAO-PESSOAL/releases/download/v0.2.2/MinhaVida-0.2.2.apk \
     "APP_NOVIDADES=O que mudou, em uma frase."
   ```

Quem abrir o app vê "Nova versão disponível" e atualiza com dois toques, sem perder dados (eles ficam no servidor).

> **A chave de assinatura do APK** (`android/key.properties` e o arquivo `.jks`) nunca vai para o Git. Guarde uma cópia em lugar seguro: sem ela, ninguém consegue atualizar o app por cima, e todos teriam de desinstalar e reinstalar.

## Segurança

- Senhas guardadas com **Argon2id**; acesso por token **JWT** com validade de 24 horas.
- **Limite de tentativas de login:** no máximo 5 senhas erradas por IP a cada 15 minutos; depois disso a API responde 429 (com `Retry-After`) até a janela acabar, sem conferir a senha. O limite é atômico no banco (vale com várias tentativas simultâneas e várias máquinas) e guarda só um HMAC do IP, nunca o endereço.
- **Sessão no aparelho:** o token fica no cofre do sistema (Android Keystore, com RSA + AES-GCM) e o backup do Google não o leva para outro aparelho. Sair da conta, senha trocada ou sessão vencida apagam o token.
- Toda a comunicação externa é cifrada: HTTPS entre celular e servidor, HTTPS com o Gemini, STARTTLS com o Gmail.
- Contêineres com usuário sem privilégios, sistema de arquivos somente leitura e sem permissões extras do Linux.
- O Android só aceita atualizar o app com um APK assinado pela **mesma chave**, o que impede um APK falso de substituir o original.
- Segredos fora do Git (`.env`, cofre do Fly, chave de assinatura).

## Documentação

| Assunto | Onde |
| --- | --- |
| Especificação das telas e regras de negócio | [`API/CLAUDE.md`](API/CLAUDE.md) |
| Arquitetura da API e decisões (ADRs) | [`API/docs/arquitetura/`](API/docs/arquitetura/indice.md), [`API/docs/adr/`](API/docs/adr/) |
| Plano do assistente de voz | [`API/docs/arquitetura/plano_assistente_de_voz.md`](API/docs/arquitetura/plano_assistente_de_voz.md) |
| Operação, backup e checklist de produção | [`API/docs/operacao/operacao.md`](API/docs/operacao/operacao.md) |
| Auditorias das fases | [`API/docs/auditorias/`](API/docs/auditorias/) |

## Limitações conhecidas

- **Só Android.** O projeto iOS existe, mas não há distribuição para iPhone (exigiria conta de desenvolvedor da Apple e um Mac).
- A sessão dura 24 horas (validade do token): depois disso o login é pedido de novo. Renovar a sessão sem pedir a senha exigiria um token de renovação, que não existe.
- O limite de login é por IP: quem divide um IP (rede de empresa, internet móvel) divide as 5 tentativas, e não há limite por conta. A recuperação de senha e o cadastro não têm limite por IP na API.
- O backup do banco é o snapshot diário automático do volume do Fly (guardado por 5 dias); não há cópia externa agendada.
- O CI só valida o código: o deploy no Fly.io e a publicação do APK continuam manuais.

## Integrantes

- José Antonio
- Paulo Henrique da Silva Domingos
- Júlio César da Silva Andrade
