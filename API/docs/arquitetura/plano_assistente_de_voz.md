# Plano de arquitetura da assistente de voz do MinhaVida

Proposta registrada em 23 de novembro de 2026. A primeira entrega proposta é cadastrar uma atividade inteira por voz em um aparelho Android. O escopo completo inclui atividades, importâncias, receitas e despesas, com validação posterior em web e iOS.

## Experiência no aplicativo

A pessoa toca no botão, ouve **“Olá, como posso ajudar?”** e responde com suas próprias palavras. Pode começar dizendo apenas o que quer cadastrar ou informar vários dados na primeira frase. A assistente aproveita o que já entendeu, pergunta uma coisa por vez, lê o resumo e aceita correções ou cancelamento. A pessoa consegue concluir a conversa sem tocar a cada turno nem abrir o formulário manual.

Colocar um botão flutuante de microfone no canto inferior direito do **Início**, acima da aba Perfil, a cerca de 16 pixels lógicos da borda direita e da barra inferior. Usar a cor de destaque do aplicativo e o rótulo acessível **“Cadastrar por voz”**. Nas abas Atividades, Financeiro e Importâncias, manter a mesma posição. Implementar uma vez na estrutura compartilhada de navegação e reservar espaço ao fim da rolagem para que o botão não cubra o conteúdo. [Estrutura de navegação Flutter](../../../MOBILE/lib/shell/main_shell.dart)

Ao tocar, abrir um painel inferior que mostre a pergunta atual, o estado de escuta, a transcrição da resposta e a ação de encerrar. Pausar o microfone durante a reprodução da voz. Ao terminar a pergunta, iniciar a escuta automaticamente e detectar o fim da fala. Permitir resposta digitada para continuar do mesmo ponto em ambiente barulhento ou quando a permissão do microfone for negada.

## Conversas de referência

Se a pessoa disser **“Quero cadastrar uma atividade”**, começar com **“Qual é o nome da atividade?”**. Se ela responder **“Estudar matemática”**, pode-se sugerir Estudo. Se a categoria estiver em aberto, oferecer as opções do catálogo, por exemplo Trabalho, Estudo, Saúde, Pessoal, Lazer ou Outros, conforme as opções realmente disponíveis. Perguntar a prioridade — baixa, média ou alta — e obter a data e os horários que ainda faltarem.

| Quem fala | Exemplo com vários campos na mesma resposta |
|---|---|
| Pessoa | Quero estudar matemática amanhã, com prioridade alta. |
| Assistente | Posso colocar na categoria Estudo? |
| Pessoa | Pode. Vai ser das sete às oito da noite. |
| Assistente | Estudar matemática amanhã, das 19h às 20h, categoria Estudo, prioridade alta. Posso salvar? |
| Pessoa | Muda para prioridade média. |
| Assistente | Certo. Estudar matemática amanhã, das 19h às 20h, categoria Estudo, prioridade média. Posso salvar? |
| Pessoa | Sim. |
| Assistente, após a API confirmar a gravação | Atividade cadastrada. |

O primeiro “pode” responde à pergunta sobre a categoria. Somente o “sim” após o resumo completo autoriza a gravação. “Cancela” encerra o rascunho antes de salvar. Uma resposta pode resolver vários campos mesmo quando a assistente fez apenas uma pergunta.

## Regras dos quatro cadastros

| Intenção | Dados e comportamento |
|---|---|
| Atividade | Obter nome, categoria, prioridade, data, horário inicial e final. O horário final deve ser posterior ao inicial. Aproveitar descrição ou repetição quando informadas. Se a API indicar sobreposição, explicar o conflito e perguntar como proceder. |
| Importância | Obter nome, categoria e data do compromisso. Resolver se há despesa prevista e, quando houver, obter o valor previsto. Aproveitar horário, lembrete e repetição quando a pessoa os mencionar. |
| Receita | Obter nome, valor recebido, categoria e data do recebimento. “Recebi dois mil de salário hoje” informa nome, valor e data. Consultar o catálogo de receitas para resolver a categoria. |
| Despesa | Obter nome, valor pago, categoria e data do pagamento. “Gastei cinquenta reais no mercado hoje” indica despesa, R$ 50,00, mercado e a data. Sugerir uma categoria válida e incluir o valor no resumo. |

“Tenho que pagar a internet sexta” descreve uma obrigação. Se a sexta-feira estiver no futuro, perguntar **“Quer criar uma importância para lembrar desse pagamento?”**. Registrar um pagamento futuro como despesa alteraria o saldo antes da hora. Usar o fuso do usuário para resolver “hoje”, “amanhã” e dias da semana. Quando houver ambiguidade de data, horário, intenção ou valor, esclarecer antes de salvar. [Atividades](../../src/api_gestao_pessoal/schemas/atividade.py) · [Importâncias](../../src/api_gestao_pessoal/schemas/importancia.py) · [Formulário financeiro](../../../MOBILE/lib/screens/financeiro/movimentacao_form_screen.dart)

## Arquitetura proposta

| Camada | Tecnologia e responsabilidade |
|---|---|
| Interface e áudio | Flutter captura uma resposta por vez, apresenta a transcrição e lê a próxima pergunta com a voz do aparelho em português brasileiro. A mesma conversa aceita texto. |
| Transcrição | A FastAPI envia cada trecho ao modelo OpenAI `gpt-4o-mini-transcribe`. Avaliar o reconhecimento de nomes próprios, valores em reais, centavos e horários. |
| Interpretação | Usar inicialmente `gpt-4.1-mini` pela API Responses com saída estruturada. Enviar a frase, a pergunta em aberto, os campos do rascunho e as opções pertinentes. Receber intenção, campos informados ou corrigidos e a ação solicitada pela pessoa. |
| Controle da conversa | A FastAPI associa a sessão ao usuário autenticado, consulta categorias reais, resolve datas, valida os campos e escolhe a próxima pergunta. O estado da conversa determina o significado de uma confirmação. |
| Persistência | Manter rascunhos temporários no PostgreSQL existente. Na confirmação, reaproveitar os serviços e validações do cadastro manual. Atualizar a tela e anunciar o sucesso após a resposta da API. |

A separação entre transcrição, interpretação e validação permite identificar se um erro como “quinze” em vez de “cinquenta” ocorreu ao ouvir a fala ou ao preparar o lançamento. A leitura do resumo oferece à pessoa uma oportunidade de corrigir o valor. [Arquiteturas de voz](https://developers.openai.com/api/docs/guides/voice-agents) · [Modelo de interpretação](https://developers.openai.com/api/docs/models/gpt-4.1-mini) · [Saídas estruturadas](https://developers.openai.com/api/docs/guides/structured-outputs?api-mode=responses)

### Sessão, confirmação e falhas

1. **Iniciar.** Criar uma sessão autenticada de curta duração com rascunho vazio. Abrir com a saudação.
2. **Responder.** Interpretar áudio ou texto no contexto da pergunta atual. Atualizar a versão do rascunho, validar as alterações e perguntar pelo próximo dado necessário. Se o áudio for incompreensível, pedir que a pessoa repita ou digite, preservando o que já foi entendido.
3. **Revisar.** Quando o rascunho estiver válido, gerar o resumo a partir dos campos que serão salvos. Uma correção invalida o resumo anterior e exige nova leitura e confirmação.
4. **Confirmar.** Aceitar a autorização apenas no estado de revisão e para a versão lida. Usar a proteção de idempotência já presente no cadastro. Se a rede cair após a gravação, repetir a mesma operação com a mesma chave para recuperar o resultado e evitar duplicação.
5. **Cancelar.** Encerrar a sessão e descartar o rascunho pendente. Expirar rascunhos abandonados.

As operações propostas para a API são **iniciar**, **responder** e **cancelar**. Uma resposta de confirmação passa pelas regras da etapa de revisão. O modelo interpreta a fala e a API controla a autorização e a gravação. [Repositório utilizado pelos formulários Flutter](../../../MOBILE/lib/data/repositorio.dart) · [Idempotência na API](../../src/api_gestao_pessoal/services/idempotencia.py)

## Infraestrutura, privacidade e custos

Durante o desenvolvimento, usar FastAPI e PostgreSQL no computador local. A mesma arquitetura pode ser hospedada posteriormente no Fly.io. A chave da API da OpenAI fica apenas no servidor, em configuração local ou em segredo da hospedagem. Informar ao usuário, ao ativar o microfone, que a fala será enviada ao provedor para transcrição. Descartar o áudio no MinhaVida após processá-lo. Para acompanhar o piloto, medir duração, falhas, latência e custo por cadastro concluído, sem registrar o áudio ou o conteúdo financeiro nos logs técnicos.

A referência consultada para o planejamento foi **US$ 0,003 por minuto de áudio transcrito**. Mil cadastros com 30 segundos de fala capturada cada correspondem a 500 minutos, ou aproximadamente **US$ 1,50 apenas em transcrição**. Somar o consumo do modelo de texto e a hospedagem para estimar o total. A síntese de voz do aparelho evita a cobrança de uma chamada de síntese à OpenAI a cada pergunta. Revisar os preços antes de liberar o piloto. [Preços da API](https://developers.openai.com/api/docs/pricing)

## Treinamento e avaliação

Começar com instruções em português, exemplos e esquema de saída estruturada. Usar o vocabulário do próprio MinhaVida. “Me lembra do aluguel dia dez”, “paguei o aluguel hoje” e “recebi o aluguel hoje” devem levar, respectivamente, à investigação de um compromisso, uma despesa e uma receita. Se a fala permitir mais de uma interpretação, fazer uma pergunta curta que distinga as opções.

Montar uma bateria inicial de **80 conversas em português brasileiro** distribuídas entre os quatro cadastros. Incluir áudio de pessoas com sotaques variados, nomes próprios, valores com centavos, datas relativas, correção após o resumo, confirmação de categoria, cancelamento, ruído e perda de conexão. Registrar para cada caso a intenção esperada, os campos reconhecidos, a pergunta adequada e se houve gravação. Medir separadamente transcrição, interpretação e aplicação das regras. Reavaliar treinamento específico apenas se houver erros recorrentes de interpretação depois de ajustar os exemplos e as instruções.

## Ordem de implementação e critérios de aceite

| Etapa | Entrega verificável |
|---|---|
| 1. Conversa por texto para atividades | Criar a sessão e concluir o exemplo de matemática com categoria, horários, correção, resumo e confirmação. Exercitar cancelamento e conflito de agenda com os serviços reais. |
| 2. Voz no Android | Colocar o botão no Início e validar em aparelho físico a saudação, a reabertura do microfone após cada pergunta, o reconhecimento de horários e a alternativa digitada quando o microfone estiver indisponível. Confirmar que a atividade aparece na agenda. |
| 3. Quatro intenções | Incluir importâncias, receitas e despesas, disponibilizar o botão nas abas previstas e testar especialmente a diferença entre compromisso futuro e pagamento já realizado. |
| 4. Web, iOS e piloto | Validar em cada plataforma permissões, vozes em português, interrupções e recuperação após falha de rede. Medir qualidade, tempo entre turnos e custo real por cadastro. |

Para liberar o piloto, comprovar que o app só grava após a confirmação do último resumo, que cancelar antes da gravação deixa os dados intactos e que repetir uma confirmação após falha de rede produz apenas um registro. O primeiro marco de ponta a ponta é tocar no microfone em um Android, informar uma atividade, corrigir um detalhe por voz, confirmar e encontrar a atividade correta na agenda.
