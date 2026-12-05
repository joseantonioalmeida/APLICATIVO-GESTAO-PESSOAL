# Agefin — Plano de redesenho (fonte única)

Data: 04/12/2026. **Situação: implementado (lotes 0 a 8), sem commit. Resultado na seção 14.**

## 0. Decisões tomadas (04/12/2026)

| # | Decisão |
|---|---|
| D1 | Cor de ação **B**: `#0F4D25` no tema claro. |
| D2 | **Tema claro e escuro**, com botão para trocar. Padrão: o tema do sistema. A escolha fica guardada no aparelho. |
| D3 | Logo original não recebida: o "A com check" é redesenhado em vetor e mostrado ao usuário. |
| D4 | Saudação da assistente: "Seja bem-vindo à Agefin, o que você deseja?" (trocada a pedido do usuário); na voz "a-je-fin". |
| D5 | Mudanças M1 a M6 (seção 9) aprovadas. |

O verde-menta da logo (`#6EEE95`) tem 1,45:1 no branco: no tema claro fica **só** dentro da logo e do ícone.

## 1. Marca Agefin

- **Nome:** Agefin (Agenda + Finanças).
- **Ícone:** "A" branco com check menta sobre quadrado verde `#013212`.
- **Muda:** nome no Android, iOS e web; título do app; logotipo do login; ícone do app, ícone web, favicon, abertura e ícone de notificação; textos da atualização e do aviso de privacidade; nome do arquivo baixado; saudação da assistente (API e app); instrução da assistente à IA; remetente e texto do e-mail de recuperação; testes; `README.md`; descrição das telas em `API/CLAUDE.md`.
- **Não muda** (para quem já instalou receber a atualização e continuar conectado): `applicationId` e `namespace` (`br.com.minhavida.minhavida`), endereço da API, nomes no Fly.io e no banco, chave que guarda o acesso (`minhavida.token_acesso`).
- **Atualização posterior (pedido do usuário):** o nome antigo também saiu dos documentos antigos, dos nomes de três arquivos em `API/docs`, do pacote Dart (`agefin`) e do banco de testes (`agefin_teste`).
- **Pronúncia:** o app troca "Agefin" por "a-je-fin" apenas no texto enviado à voz. Precisa ser ouvido no aparelho: os hífens podem causar pausas.
- **Publicação:** exige `fly deploy` (feito por você) e APK novo (0.4.0).

## 2. Diagnóstico

### 2.1 Telas e estados

✓ existe · parcial · ✗ falta · — não se aplica

| Tela | Vazio | Carregando | Erro | Sem conexão | Sucesso | Sem permissão |
|---|---|---|---|---|---|---|
| Login, Criar conta | — | parcial¹ | ✓ | parcial² | ✓ | — |
| Recuperar senha (3 telas) | — | parcial¹ | parcial | parcial² | ✓ | — |
| Restauração de sessão | — | ✓ | ✓ | ✓ | ✓ | — |
| Início | parcial³ | parcial⁴ | ✓ | parcial² | ✓ | parcial⁵ |
| Atividades | parcial³ | parcial⁴ | ✓ | parcial² | ✓ | — |
| Importâncias | parcial³ | parcial⁴ | ✓ | parcial² | ✓ | — |
| Financeiro | parcial³ | parcial⁶ | ✓ | parcial² | ✓ | — |
| Movimentações | parcial³ | parcial⁴ | ✓ | parcial² | ✓ | — |
| 4 formulários | — | parcial¹ | ✓ | parcial² | ✓ | — |
| Painéis de detalhe | — | parcial⁴ | ✓ | parcial² | ✓ | — |
| Assistente de voz | — | ✓ | ✓ | parcial² | parcial⁷ | ✓ (microfone) |
| Notificações | parcial³ | parcial⁴ | ✓ | parcial² | — | parcial⁵ |
| Perfil | — | — | — | — | — | — |
| Aviso de atualização | — | ✓ | ✓ | ✓ | ✓ | ✓ (instalação) |

1. O botão troca o texto por um círculo; "Salvando…" nunca aparece (`widgets/comuns.dart:730-787`).
2. Mensagem genérica; não há tela própria nem dados guardados no aparelho.
3. Frase dentro de moldura, sem título e sem o porquê (`widgets/comuns.dart:975-1012`).
4. Só um círculo, sem texto (`widgets/comuns.dart:922-944`). Há limite de 20 s (`data/cliente_api.dart:25`), então não gira para sempre.
5. Notificações negadas: um aviso passageiro, sem caminho para ativar (`shell/main_shell.dart:83-91`).
6. Ao trocar de mês, os valores do mês anterior ficam na tela até chegar o novo (`widgets/comuns.dart:1066-1131`).
7. Mostra "Concluído" para qualquer fim de conversa, inclusive cancelada (`screens/assistente/painel_assistente.dart:245-249`).

### 2.2 Sinais de "feito com IA" e problemas (caminhos em `MOBILE/lib`)

**Geral**
- Muitos tamanhos de letra (10 a 36), pesos 500 a 800, espaçamento de letra variado (`core/theme.dart:99-168`).
- Raios de 1,5 a 24, sendo 22 o mais comum; cartões em tudo (`widgets/comuns.dart:857-895`).
- Links feitos com `GestureDetector`, sem área de toque de 48 dp (lista por tela abaixo).
- Bordas quase invisíveis: 1,12:1 sobre o cartão; círculo de concluir 1,77:1; texto de dica 3,73:1.
- Botão do microfone cobre conteúdo (visto nas capturas do Início e do Financeiro).

**Início** (`screens/home/home_screen.dart`)
- Sino 44 dp (270-300); avatar sem descrição (240); concluir com 28 dp (759-801).
- Cor solta `0xFF3A4256` (801).
- Dois cartões lado a lado iguais (365-447); "Saída" repete o que o título já diz (385-396).
- Data completa repetida no topo e no bloco "Hoje" (visto na captura).
- Quebras forçadas "Ver\ncalendário", "Ver\npendências", "Nova\natividade" (578, 663, 933-949).
- Atalhos em quatro quadrados iguais (891-958).
- Estados vazios dentro de cartão (587, 990, 1024).

**Atividades** (`screens/atividades/atividades_screen.dart`)
- Três caixas de filtro soltas + busca + ícone de categoria de 19 px (313-345, 619-631).
- Cartão com quatro números (702-760).
- "sem filtros" é ruído (375). Links "Limpar filtros", "Hoje", "Ver pendências" com alvo pequeno (381, 552, 788).

**Importâncias** (`screens/importancias/importancias_screen.dart`)
- Subtítulo de enfeite e quebras forçadas (180-182, 213).
- Chips rolando de lado, 36 dp (274-291).
- Ícone decorativo que muda de sentido (cartão de crédito para "atrasada") (555-571).
- Vazio filtrado sem ação (336).
- Formulário: "Repetir" na edição não faz nada e não explica (`importancia_form_screen.dart:340-342`).

**Financeiro e Movimentações** (`screens/financeiro/`)
- Duas ações principais coloridas lado a lado (`financeiro_screen.dart:135-152`).
- Cartão dentro de cartão no gráfico (497-536); "Resumo do\nmês" (481).
- Ícone decorativo por categoria (673); botão de 30 dp (545); links pequenos (174, 288, 729).
- Eixo "2,5k" sem "R$", letra de 10 px; leitor de tela só ouve o título do gráfico (`grafico_mes.dart`).
- "encontrada(s)" (`movimentacoes_screen.dart:380`); chips de 36 dp (296-370).
- Escolher importância sem tratar falha de conexão (`movimentacao_form_screen.dart:229-236`). **É defeito.**

**Detalhes e confirmações** (`screens/detalhes.dart`)
- Coluna de rótulo fixa em 118 px: quebra com letra grande (61-62).
- "Reabrir", "Editar", "Excluir" sem dizer o quê (246-250, 366, 380-384).
- "Deseja excluir esta importância?" não cita o nome (599, 605).

**Acesso** (`screens/auth/`)
- "Bem-vindo de volta" (`login_screen.dart:81`).
- Botão "Enviar" (`recuperacao_screens.dart:105, 294`).
- "Esqueceu a senha?" com alvo pequeno (`login_screen.dart:113`); voltar com 40 dp (`widgets/comuns.dart:832-851`).
- "servidor" (`restauracao_screen.dart:52`).

**Perfil e Notificações** (`screens/perfil/`)
- Nome e e-mail aparecem duas vezes no Perfil.
- Uma moldura por notificação; não lida marcada por peso e ponto vermelho (`notificacoes_screen.dart:84-110`).

**Assistente e atualização**
- "enviado ao servidor do MinhaVida e ao provedor de IA" (`painel_assistente.dart:11-14`).
- "Seus dados ficam guardados no servidor" (`atualizacao/aviso_atualizacao.dart:189-192`).

**Componentes**
- Seleção sem valor parece preenchida (`widgets/comuns.dart:326-332`).
- Ícones de 18 px para data e limpar hora (534-547, 632-636).
- Seleção indicada só por cor/borda no término da repetição (`widgets/formulario.dart:137-150`).
- Nome cortado em uma linha (`widgets/linhas.dart:58`).

Emoji, degradê, brilho e vidro: **não encontrados**.

### 2.3 Auditoria de movimento (design-motion-principles)

Peso: produtividade (pouco movimento, rápido).

| Animação | Onde | Veredito |
|---|---|---|
| Marcar conclusão, 150 ms | `home_screen.dart:791` | Manter; aumentar o alvo. |
| Destaque do registro, 250 ms | `importancias_screen.dart:539` | Reduzir para 200 ms; destaque também descrito ao leitor de tela. |
| Troca de tela, folhas, avisos (padrão do Flutter) | `shell/rotas.dart` | Manter (familiar e coerente). |
| Ondulação de toque | todo o app | Trocar por realce discreto. |
| Atraso de 600 ms no aviso de código | `recuperacao_screens.dart:197` | Só em demonstração; manter. |

Não há mola, quique nem enfeite. O código não trata "reduzir movimento"; o Flutter encurta parte das animações sozinho — **não verificado em aparelho**.

### 2.4 Sugestão do ui-ux-pro-max

Sugeriu vidro, tema escuro, azul `#1E40AF` e fontes manuscritas: **descartado** (contraria suas regras). Aproveitado: erro junto do campo, manter o que foi digitado após falha, fonte do sistema.

## 3. Princípios

1. Informação, erro e pendência antes de decoração; estado com texto + ícone.
2. Uso real: sol, uma mão, pressa, rede instável.
3. Resposta imediata e verdade sobre o progresso.
4. Identidade própria (verde Agefin), linguagem inspirada na Apple.
5. Nada que custe quadros em listas.

Onde as skills divergem das suas regras, valem as suas (sem azul `#0066cc`, sem degradê ou sombra, sem sucesso antecipado).

## 4. Tokens

### Cores

| Token | Claro | Contraste (superfície / fundo) | Escuro | Contraste (superfície / fundo) |
|---|---|---|---|---|
| fundo | `#F2F3F5` | — | `#101214` | — |
| superfície | `#FFFFFF` | — | `#1A1D21` | — |
| selecionado | `#E3EEE6` | — | `#203328` | — |
| texto | `#16181C` | 17,77 / 16,01 | `#ECEEF1` | 14,55 / 16,15 |
| textoSecundário | `#555B66` | 6,83 / 6,15 | `#A8AEB8` | 7,58 / 8,41 |
| ação | `#0F4D25` | 9,96 / 8,97 | `#86D3A0` | 9,54 / 10,58 |
| sobre a ação | `#FFFFFF` | 9,96 | `#06210F` | 9,61 |
| sucesso | `#1B6E3A` | 6,29 / 5,67 | `#7FCF98` | 9,09 / 10,08 |
| erro | `#B3261E` | 6,54 / 5,89 | `#FF9C92` | 8,39 / 9,32 |
| atenção | `#8A5300` | 6,33 / 5,70 | `#E8B563` | 9,04 / 10,03 |
| informação | `#1D5C99` | 6,90 / 6,22 | `#8FC1F2` | 8,92 / 9,90 |
| bordaControle | `#868C96` | 3,38 / 3,05 | `#737B87` | ≥3 (teste automático) |
| linha (só separador) | `#D9DCE1` | decorativa | `#2C3137` | decorativa |

Marca e "sucesso" são verdes: sucesso sempre leva ícone e palavra; valores levam sinal (+/−).

**Botão de tema:** bloco "Aparência" no Perfil, com três opções: Sistema (padrão), Claro e Escuro.

### Tipo (fonte do sistema; sai a Plus Jakarta Sans)

| Uso | Tamanho / peso |
|---|---|
| valor principal | 32 / 700, espaçamento −0,5 |
| título de tela | 24 / 700, −0,3 |
| barra e título de seção | 17 / 600 |
| corpo | 16 / 400 (destaque 600) |
| secundário | 14 / 400 |
| legenda (mínimo) | 12 / 400 |

### Espaço, raio, altura

- Espaço: 2, 4, 8, 12, 16, 24, 32. Margem de tela: 20.
- Raio: 8 (selos), 12 (controles), 14 (blocos e diálogos). Botões em pílula.
- Ação: 48 de altura; alvo mínimo 48×48. Sem sombra.

## 5. Componentes padrão

| Componente (nome no código) | Regra |
|---|---|
| `BotaoPrimario` / `BotaoSecundario` / `BotaoDestrutivo` | Um principal por tela; texto durante o envio; destrutivo separado. |
| `Secao`, `TituloSecao`, `Bloco` | Título fora; bloco raio 14 e linha fina. Nunca bloco dentro de bloco. |
| `LinhaLista`, `LinhaDado` | Título primeiro; valor desce quando a letra é grande. |
| `TelaAba`, `BarraAcao`, `BarraPeriodo` | Título central; ação principal fixa embaixo. |
| `abrirFiltros`, `BotaoFiltros`, `ResumoFiltros` | Um botão "Filtros" e resumo removível. |
| `painelAcoes`, `abrirFolha` | Verbo + objeto; indisponível mostra o motivo. |
| `FormularioScaffold`, `MaisDetalhes` | Erro junto do campo; exemplo e formato abaixo dele. |
| `Segmentado` | Marcado: fundo ação e ícone ✓. |
| `EstadoVazio` / `EstadoErro` / `EstadoCarregando` / `AvisoDesatualizado` | Título, porquê, ação; "sem conexão" separado. |
| `confirmar` | Cita o objeto e a consequência. |

Movimento: até 200 ms, só para orientar, interrompível, respeitando "reduzir movimento". Nenhuma animação nova.

## 6. As 18 leis

| Lei | Decisão | Onde | Não se aplica | Prova |
|---|---|---|---|---|
| Hick | Um "Adicionar" e um "Filtros" no lugar de várias opções soltas | Início, listas | Perfil e atualização: já têm 1 ou 2 escolhas | captura |
| Fitts | Alvos ≥48; ação principal embaixo | todas | — | teste de alvo |
| Jakob | Manter 5 abas, setas de mês, folhas inferiores | todas | — | captura |
| Proximidade | Título da seção junto do seu bloco; 24 entre seções | todas | atualização: um só grupo | captura |
| Miller | Resumos em até 4 itens; formulário em seções | Atividades, formulários | atualização, assistente: uma informação por vez | captura |
| Doherty | Retorno ao toque <100 ms; carregando com texto | todas | Perfil: não carrega dados | teste; tempo em aparelho **pendente** |
| Von Restorff | Só atrasado/erro e a ação principal se destacam | todas | — | captura |
| Posição serial | Mais usado primeiro: saldo, atrasadas, hoje | Início, listas, painéis | acesso: ordem fixa do preenchimento | captura |
| Pico-fim | Confirmação clara ao concluir, só após resposta | formulários, assistente, senha | listas e Perfil: não há fim de tarefa | teste |
| Zeigarnik | "4 de 6 concluídas", passo 1 de 3, pendências | Início, Atividades, recuperação | Financeiro, Perfil: não há tarefa em aberto | captura |
| Prägnanz | Menos molduras, formas e pesos | todas | — | captura antes/depois |
| Semelhança | Mesmo componente para a mesma função | todas | — | revisão do código |
| Conectividade uniforme | Itens relacionados no mesmo bloco | listas, detalhes, formulários | acesso, atualização: poucos elementos | captura |
| Tesler | O app calcula duração, saldo e preenche pagamento | formulários, Financeiro | Perfil, Notificações: nada a calcular | testes atuais |
| Postel | Aceitar espaços, vírgula/ponto, colar código | formulários, acesso | telas só de leitura | teste |
| Parkinson | Opcionais recolhidos para encurtar o cadastro | formulários | demais: não são tarefa com prazo | captura |
| Occam | Retirar o que repete (data, nome, rótulos) | Início, Perfil, listas | — | captura |
| Pareto | Ordem dos lotes pela jornada mais usada (suposição: não há dados de uso) | plano | telas isoladas: lei de priorização | seção 8 |

## 7. Os 17 tópicos (apple-design)

| Tópico | Decisão | Não se aplica / pendente | Prova |
|---|---|---|---|
| 1 Resposta | Realce no toque; botão em "Salvando…" | — | teste |
| 2 Manipulação direta | Manter arraste das folhas e do gráfico | não criar gestos novos | teste manual |
| 3 Interrupção | Nada bloqueia toque; folhas fecháveis | — | teste manual |
| 4 Molas | Só as do Flutter | sem animação própria com mola: sem função | revisão |
| 5 Continuidade de velocidade | Padrão das folhas e listas | sem gesto próprio de arremesso | — |
| 6 Projeção de impulso | Padrão da rolagem | idem | — |
| 7 Coerência espacial | Folha sobe e desce; telas entram e saem pelo mesmo lado | — | teste manual |
| 8 Indicar direção | Alça nas folhas, setas nas linhas que abrem | — | captura |
| 9 Limites elásticos | Padrão da plataforma | nada próprio | — |
| 10 Gestos | Toque e arraste padrão; alvos ≥48 | — | teste de alvo |
| 11 Fluidez por quadro | Sem blur ou sombra | medição p95 **pendente** (aparelho físico) | medição |
| 12 Materiais e profundidade | Superfícies planas | vidro e blur: proibidos | captura |
| 13 Retorno multissensorial | Voz da assistente continua | vibração: não será criada nesta fase | teste manual |
| 14 Movimento reduzido e acessibilidade | Respeitar a preferência; descrições; letra a 200% | leitor de tela real **pendente** | testes |
| 15 Tipografia | Escala da seção 4 | — | teste + captura |
| 16 Fundamentos | Princípios da seção 3 | — | revisão final |
| 17 Processo | Lotes pequenos, antes/depois | — | relatório |

## 8. Plano por tela e ordem de entrega

| Lote | Conteúdo: problema → decisão | Leis / tópicos | Prova |
|---|---|---|---|
| 0 Marca | nome antigo → Agefin (seção 1) | Jakob / 16 | testes de API e app; captura; ouvir a voz |
| 1 Tema e tokens | valores soltos, tema escuro → tokens claros | Prägnanz / 15 | teste de contraste |
| 2 Componentes | seção 5; "Salvando…"; vazio, erro, carregando | Doherty, Semelhança / 1, 14 | testes de componente |
| 3 Início | cartões iguais e atalhos → saldo, alertas, hoje, "Adicionar" | Hick, Posição serial, Occam | capturas, alvo, 200% |
| 4 Atividades + formulário | filtros soltos e 4 números → "Filtros" e uma linha de resumo | Hick, Miller | idem |
| 5 Financeiro, Movimentações, receita/despesa | duas ações coloridas → "Adicionar lançamento"; gráfico com R$ e texto; defeito de conexão | Hick, Fitts | idem |
| 6 Importâncias + formulário | chips e ícones → "Filtros", situação em texto; motivo do "Repetir" bloqueado | Von Restorff | idem |
| 7 Detalhes, confirmações, assistente | rótulos genéricos → verbo + objeto; "Concluído" só quando concluiu; texto sem jargão | Pico-fim / 3, 7 | testes |
| 8 Acesso, Perfil, Notificações, atualização | saudação genérica, "Enviar", repetição, jargão → textos específicos | Occam, Zeigarnik | testes + revisão final |

Cada lote: tema/componentes primeiro, sem valores soltos nas telas; ajustar e rodar os testes afetados; sem commit.

## 9. Mudanças de comportamento e conflitos (precisam de aprovação)

A especificação das telas (`API/CLAUDE.md`) descreve parte do que muda. Ela será atualizada junto, com sua aprovação.

| # | Mudança |
|---|---|
| M1 | Filtros de Atividades, Importâncias e Movimentações passam para a folha "Filtros" (hoje ficam à vista). |
| M2 | Atalhos do Início viram um botão "Adicionar" + links nas seções; as mesmas ações continuam existindo. |
| M3 | Campos opcionais recolhidos em "Mais detalhes". Sugiro isto no lugar do assistente por etapas, mesmo com 8 ou 9 campos. |
| M4 | "Enviar" vira "Enviar código" e "Confirmar código" (a especificação pede "Enviar"). |
| M5 | Falha ao atualizar mantém os dados antigos na tela com aviso; trocar de mês não mostra valores do mês anterior. |
| M6 | O número do cartão "Tempo planejado" e os demais viram uma linha: "4 de 6 concluídas · 10h30 planejadas". |

Mantido: "Olá, {Nome}!" no Início (a especificação pede e usa o seu nome).

## 10. Antes e depois (3 telas principais)

**Início**

```
ANTES                              DEPOIS
Olá, Júlio!          (sino)(JC)    Olá, Júlio!            (sino)(JC)
Segunda-feira, 29 de…              Segunda-feira, 29 de setembro
Setembro de 2025
[ Saldo atual  R$ 2.269,26 ]       SETEMBRO
[Despesas ] [Pendentes]            [ Saldo atual         R$ 2.269,26 ]
[ ⚠ 1 atrasada   Ver ]             [ Despesas do mês     R$ 1.230,40 ]
[ Hoje + data de novo ]            [ ⚠ 1 importância atrasada      > ]
[ atalhos □□□□ ]                   HOJE · 4 de 6 concluídas
                                   [ ○ Ler um livro · 20:00–21:30    ]
                                   [ ○ Jogar um pouco · 22:00–23:30  ]
                                   (        Adicionar        )
```

**Atividades**

```
ANTES                              DEPOIS
Atividades   (+ Nova atividade)            Atividades
< 29 de setembro >  (Hoje)         <  Hoje, 29 de setembro  >
[Buscar               ≡]           [Buscar atividade]      (Filtros)
[Situação][Prioridade][Ordem]      4 de 6 concluídas · 10h30 planejadas
[ 6 | 4 | 2 | 10h30 ]              [ ⏱ 2 pendências anteriores     > ]
[ 2 pendências      Ver ]          [ ✓ Estudar para a prova          ]
Hoje 29/09 · sem filtros           [   08:00–10:00 · Alta · Concluída]
[ lista ]                          (      Nova atividade      )
```

**Financeiro**

```
ANTES                              DEPOIS
Financeiro                                 Financeiro
< Setembro de 2025 >               <    Setembro de 2025    >
[ Saldo acumulado + 2 colunas ]    [ Saldo acumulado   R$ 2.269,26   ]
[+ receita]  [+ despesa]           [ Receitas        + R$ 2.450,75   ]
[ Resumo do mês                    [ Despesas        − R$ 1.230,40   ]
   [gráfico] [caixa do dia] ]      RESUMO DO MÊS
[ Categorias com ícones ]          [ gráfico em R$ · dia selecionado ]
                                   (   Adicionar lançamento   )
```

## 11. Verificação em cada lote

- Contraste de texto (≥4,5) e bordas (≥3) por teste.
- Letra a 200% sem corte ou sobreposição; alvos ≥48; descrições para leitor de tela.
- Tab, Enter e Esc nos diálogos e campos testados no navegador real.
- Capturas antes/depois em 360×640, 390×844 e 1280×800 com os mesmos dados.
- Quadros p95 nas listas longas antes/depois (exige aparelho).
- Revisão da tela contra os sinais da seção 2.2.

## 12. O que NÃO foi verificado

- Aparelho físico, leitor de tela real, iOS/Safari, desempenho (quadros p95).
- Skills: guias, referências, modelos e código dos scripts de `design-motion-principles` e `ui-ux-pro-max` foram lidos. Não foram lidos os catálogos de dados (fontes, ícones, paletas etc., cerca de 4 MB, usados só pela busca) nem os testes dos scripts.
- `laws-of-ux`: o repositório não tem arquivo de licença (MIT só declarada no cabeçalho da skill).

## 13. Achados durante a implementação

- Movimentações estourava a largura em 360 e 390 (fileira de chips de tipo), antes de qualquer mudança. Corrigido.
- Atividades: falha de conexão ao conferir horários sobrepostos não era tratada. Corrigido.
- "Vincular a uma importância": falha de conexão não era tratada e o mês vinha do relógio do aparelho. Corrigido.
- Painéis de detalhe fechavam mesmo quando a gravação falhava. Corrigido.
- Assistente mostrava "Concluído" mesmo quando a conversa era cancelada. Corrigido.
- Letra a 200%: "Importâncias" partia ao meio no menu inferior. Corrigido.
- Ordem real do Início: saldo, atrasadas, hoje, resumo do dia, movimentações, próximas importâncias.
- Em 1280×800 o conteúdo ocupa a largura toda, como já ocorria antes. Não alterado.

## 14. Resultado (04/12/2026)

- `flutter analyze`: sem problemas. `flutter test`: 163 passaram, 2 pulados (integração com a API).
- API (só testes afetados): 46 passaram; ruff e pyright limpos.
- APK de depuração compilado. APK de lançamento não gerado.
- Testes novos: `tema_test.dart`, `acessibilidade_test.dart` (200%, alvos, nomes, contraste, dois temas), `teclado_test.dart` (Esc, Tab, Enter na confirmação).
- Exceção: contraste automático desligado só na tela do código (o verificador mede o serrilhado; os pixels reais dão 6,1:1).
- Capturas antes/depois em `docs/capturas/`.
- Leis (seção 6) e tópicos (seção 7): aplicados como descrito. Pendentes: tempo de resposta e quadros p95 (aparelho), leitor de tela real, gestos e transições com "reduzir movimento" no aparelho.
- Teclado no navegador real: não testado.
