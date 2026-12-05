import 'package:flutter/material.dart';

import '../core/formatadores.dart';
import '../core/theme.dart';
import '../models/modelos.dart';
import '../shell/rotas.dart';
import '../state/app_scope.dart';
import '../widgets/comuns.dart';
import '../widgets/linhas.dart';

/// Folha inferior padrão para detalhes de um registro.
Future<void> _abrirFolha(
  BuildContext context,
  Widget Function(BuildContext) construir,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (ctx, rolagem) => ListView(
        controller: rolagem,
        padding: const EdgeInsets.fromLTRB(
          Espaco.tela,
          0,
          Espaco.tela,
          Espaco.x24,
        ),
        children: [construir(ctx)],
      ),
    ),
  );
}

/// Corpo de um painel: nome, situação, dados e ações.
class _Painel extends StatelessWidget {
  const _Painel({
    required this.nome,
    required this.destaque,
    required this.dados,
    required this.acoes,
    required this.excluir,
  });
  final String nome;

  /// Situação ou valor, logo abaixo do nome.
  final List<Widget> destaque;
  final List<Widget> dados;
  final List<Widget> acoes;

  /// Ação que apaga, separada das demais.
  final Widget excluir;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(nome, style: Tipo.tituloTela)),
      const SizedBox(height: Espaco.x4),
      Wrap(
        spacing: Espaco.x12,
        runSpacing: Espaco.x4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: destaque,
      ),
      const SizedBox(height: Espaco.x8),
      for (var i = 0; i < dados.length; i++) ...[
        if (i > 0) const Divider(),
        dados[i],
      ],
      const SizedBox(height: Espaco.x16),
      for (final a in acoes) ...[a, const SizedBox(height: Espaco.x8)],
      const Divider(),
      const SizedBox(height: Espaco.x8),
      excluir,
    ],
  );
}

/// Ação principal que grava: mostra "Salvando…" até haver resposta e não
/// aceita um segundo toque nesse meio tempo.
class _AcaoQueGrava extends StatefulWidget {
  const _AcaoQueGrava(this.texto, this.gravar);
  final String texto;
  final Future<void> Function() gravar;

  @override
  State<_AcaoQueGrava> createState() => _AcaoQueGravaState();
}

class _AcaoQueGravaState extends State<_AcaoQueGrava> {
  bool _gravando = false;

  @override
  Widget build(BuildContext context) => BotaoPrimario(
    texto: widget.texto,
    textoCarregando: 'Salvando…',
    carregando: _gravando,
    onPressed: () async {
      setState(() => _gravando = true);
      await widget.gravar();
      if (mounted) setState(() => _gravando = false);
    },
  );
}

// ------------------------------------------------------------------- Avisos
/// Abre o registro de um aviso (sino ou notificação do aparelho): a
/// atividade no seu dia ou a importância, com as ações de concluir/pagar.
/// Abrir não conclui nem paga nada (4.1.9).
Future<void> abrirAviso(
  BuildContext context, {
  required TipoAviso tipo,
  required String referenciaId,
  DateTime? data,
  bool disponivel = true,
}) async {
  if (!disponivel) {
    mostrarMensagem(
      context,
      tipo == TipoAviso.atividade
          ? 'Esta atividade não está mais disponível.'
          : 'Esta importância não está mais disponível.',
      erro: true,
    );
    return;
  }
  final escopo = AppScope.of(context);
  if (tipo == TipoAviso.importancia) {
    escopo.navegacao.ir(
      IntencaoAba(
        Aba.importancias,
        filtroImportancia: FiltroImportancia.todos,
        destaqueId: referenciaId,
      ),
    );
    await abrirDetalheImportancia(context, referenciaId);
    return;
  }
  try {
    await escopo.repositorio.obterAtividade(referenciaId);
  } on ErroApp catch (e) {
    if (context.mounted) mostrarMensagem(context, e.mensagem, erro: true);
    return;
  }
  if (!context.mounted) return;
  escopo.navegacao.ir(
    IntencaoAba(Aba.atividades, data: data, limparFiltros: true),
  );
  await abrirDetalheAtividade(context, referenciaId);
}

// ---------------------------------------------------------------- Atividade
Future<void> abrirDetalheAtividade(BuildContext context, String id) {
  return _abrirFolha(
    context,
    (ctx) => BlocoAsync<Atividade>(
      alturaCarregando: 200,
      mensagemErro: 'Não foi possível carregar a atividade. Tente novamente',
      carregar: () => AppScope.of(ctx).repositorio.obterAtividade(id),
      construir: (c, a) => _DetalheAtividade(a),
    ),
  );
}

class _DetalheAtividade extends StatelessWidget {
  const _DetalheAtividade(this.a);
  final Atividade a;

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final nav = Navigator.of(context);
    // Só fecha o painel quando a mudança foi confirmada.
    Future<void> alternar() async {
      try {
        await escopo.repositorio.alterarConclusaoAtividade(a.id, !a.concluida);
        escopo.dados.mudou();
        if (nav.mounted) {
          nav.pop();
          mostrarMensagem(
            nav.context,
            a.concluida ? 'Atividade reaberta' : 'Atividade concluída',
          );
        }
      } on ErroApp catch (e) {
        if (context.mounted) mostrarMensagem(context, e.mensagem, erro: true);
      }
    }

    return _Painel(
      nome: a.nome,
      destaque: [
        Situacao(
          a.concluida ? 'Concluída' : 'Pendente',
          a.concluida ? Tom.sucesso : Tom.atencao,
        ),
      ],
      dados: [
        LinhaDado('Categoria', a.categoria),
        LinhaDado('Prioridade', a.prioridade.rotulo),
        LinhaDado('Data', Fmt.dataCompleta(a.data)),
        LinhaDado('Horário', '${Fmt.hora(a.inicio)} – ${Fmt.hora(a.fim)}'),
        LinhaDado('Duração', Fmt.duracao(a.duracaoMin)),
        if (a.concluida)
          LinhaDado(
            'Concluída em',
            '${Fmt.data(a.concluidaEm!)} às '
                '${Fmt.hora(a.concluidaEm!.hour * 60 + a.concluidaEm!.minute)}',
          ),
        LinhaDado(
          'Repetição',
          a.periodicidade == Periodicidade.nenhuma
              ? 'Não repete'
              : a.periodicidade.rotulo,
        ),
        if (a.descricao.isNotEmpty) LinhaDado('Descrição', a.descricao),
      ],
      acoes: [
        _AcaoQueGrava(
          a.concluida ? 'Reabrir atividade' : 'Concluir atividade',
          alternar,
        ),
        BotaoSecundario(
          texto: 'Editar atividade',
          onPressed: () {
            nav.pop();
            abrirFormAtividade(nav.context, editar: a);
          },
        ),
      ],
      excluir: BotaoDestrutivo(
        texto: 'Excluir atividade',
        onPressed: () async {
          final escopoSerie = await confirmarExclusaoAtividade(context, a);
          if (escopoSerie == null) return;
          try {
            await escopo.repositorio.excluirAtividade(a.id, escopoSerie);
            escopo.dados.mudou();
            if (nav.mounted) {
              nav.pop();
              mostrarMensagem(nav.context, 'Atividade excluída');
            }
          } on ErroApp catch (e) {
            if (context.mounted) {
              mostrarMensagem(context, e.mensagem, erro: true);
            }
          }
        },
      ),
    );
  }
}

// -------------------------------------------------------------- Importância
Future<void> abrirDetalheImportancia(BuildContext context, String id) async {
  final escopo = AppScope.of(context);
  // Se a importância foi excluída, informa em vez de abrir uma folha vazia.
  try {
    await escopo.repositorio.obterImportancia(id);
  } on ErroApp catch (e) {
    if (context.mounted) mostrarMensagem(context, e.mensagem, erro: true);
    return;
  }
  if (!context.mounted) return;
  await _abrirFolha(
    context,
    (ctx) => BlocoAsync<Importancia>(
      alturaCarregando: 200,
      mensagemErro: 'Não foi possível carregar a importância. Tente novamente',
      carregar: () => AppScope.of(ctx).repositorio.obterImportancia(id),
      construir: (c, i) => _DetalheImportancia(i),
    ),
  );
}

class _DetalheImportancia extends StatelessWidget {
  const _DetalheImportancia(this.i);
  final Importancia i;

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final nav = Navigator.of(context);
    final prazo = PrazoImportancia.de(i, escopo.hoje);
    final situacao = i.paga
        ? 'Concluída · Pago'
        : (i.concluida ? 'Concluída' : 'Pendente');

    Future<void> alternar() async {
      try {
        await escopo.repositorio.alterarConclusaoImportancia(
          i.id,
          !i.concluida,
        );
        escopo.dados.mudou();
        if (nav.mounted) {
          nav.pop();
          mostrarMensagem(
            nav.context,
            i.concluida ? 'Importância reaberta' : 'Importância concluída',
          );
        }
      } on ErroApp catch (e) {
        if (context.mounted) mostrarMensagem(context, e.mensagem, erro: true);
      }
    }

    final lembrete = i.lembrete;
    return _Painel(
      nome: i.nome,
      destaque: [
        Situacao(situacao, i.concluida ? Tom.sucesso : Tom.atencao),
        if (prazo != null) Situacao(prazo.texto, prazo.tom),
      ],
      dados: [
        LinhaDado('Categoria', i.categoria),
        LinhaDado(
          'Data',
          '${Fmt.dataCompleta(i.data)}'
              '${i.horario != null ? ' · ${Fmt.hora(i.horario!)}' : ''}',
        ),
        if (i.descricao.isNotEmpty) LinhaDado('Referência', i.descricao),
        if (i.temDespesa)
          LinhaDado('Valor previsto', Fmt.moeda(i.valorPrevisto))
        else
          const LinhaDado('Despesa', 'Sem despesa'),
        if (i.paga) ...[
          LinhaDado('Valor pago', Fmt.moeda(i.valorPago ?? 0)),
          if (i.dataPagamento != null)
            LinhaDado('Data do pagamento', Fmt.data(i.dataPagamento!)),
        ],
        LinhaDado(
          'Repetição',
          i.periodicidade == Periodicidade.nenhuma
              ? 'Não repete'
              : i.periodicidade.rotulo,
        ),
        if (lembrete != null)
          LinhaDado(
            'Lembrete',
            '${lembrete.diasAntes == 0 ? 'No dia' : '${lembrete.diasAntes} '
                          'dia${lembrete.diasAntes == 1 ? '' : 's'} antes'} '
                'às ${Fmt.hora(lembrete.horario)}',
          ),
      ],
      acoes: [
        if (i.temDespesa && !i.paga && !i.concluida)
          BotaoPrimario(
            texto: 'Registrar pagamento',
            onPressed: () {
              nav.pop();
              // O painel fechado deixa de existir: segue pelo navegador.
              registrarPagamento(nav.context, i);
            },
          ),
        if (i.paga)
          BotaoPrimario(
            texto: 'Ver despesa',
            onPressed: () {
              nav.pop();
              if (i.movimentacaoId != null) {
                abrirDetalheMovimentacao(nav.context, i.movimentacaoId!);
              }
            },
          ),
        if (!i.temDespesa)
          _AcaoQueGrava(
            i.concluida ? 'Reabrir importância' : 'Marcar como concluída',
            alternar,
          ),
        BotaoSecundario(
          texto: 'Editar importância',
          onPressed: () {
            nav.pop();
            abrirFormImportancia(nav.context, editar: i);
          },
        ),
      ],
      excluir: BotaoDestrutivo(
        texto: 'Excluir importância',
        onPressed: () async {
          final alcance = await confirmarExclusaoImportancia(context, i);
          if (alcance == null) return;
          try {
            await escopo.repositorio.excluirImportancia(i.id, alcance);
            escopo.dados.mudou();
            if (nav.mounted) {
              nav.pop();
              mostrarMensagem(nav.context, 'Importância excluída');
            }
          } on ErroApp catch (e) {
            if (context.mounted) {
              mostrarMensagem(context, e.mensagem, erro: true);
            }
          }
        },
      ),
    );
  }
}

/// "Registrar pagamento": abre direto o cadastro da despesa, preenchido com
/// os dados da importância (11.5.5).
///
/// Usa o contexto do navegador: quem chama costuma ser um painel que se
/// fecha em seguida, e o fluxo continua depois.
Future<void> registrarPagamento(BuildContext origem, Importancia i) async {
  final context = Navigator.of(origem).context;
  final salvo = await abrirFormDespesa(context, importancia: i);
  if (salvo == true && context.mounted) {
    abrirDetalheImportancia(context, i.id);
  }
}

// ------------------------------------------------------------ Movimentação
Future<void> abrirDetalheMovimentacao(BuildContext context, String id) {
  return _abrirFolha(
    context,
    (ctx) => BlocoAsync<Movimentacao>(
      alturaCarregando: 200,
      mensagemErro: 'Não foi possível carregar o lançamento. Tente novamente',
      carregar: () => AppScope.of(ctx).repositorio.obterMovimentacao(id),
      construir: (c, m) => _DetalheMovimentacao(m),
    ),
  );
}

class _DetalheMovimentacao extends StatelessWidget {
  const _DetalheMovimentacao(this.m);
  final Movimentacao m;

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final nav = Navigator.of(context);
    final nome = m.receita ? 'receita' : 'despesa';
    return _Painel(
      nome: m.nome,
      destaque: [
        Text(
          Fmt.moedaComSinal(m.valor, entrada: m.receita),
          style: Tipo.tituloTela.copyWith(
            color: m.receita ? context.cores.sucesso : context.cores.texto,
          ),
        ),
      ],
      dados: [
        LinhaDado('Tipo', m.tipo.rotulo),
        LinhaDado('Categoria', m.categoria),
        LinhaDado(m.receita ? 'Recebimento' : 'Pagamento', Fmt.data(m.data)),
        if (m.descricao.isNotEmpty) LinhaDado('Descrição', m.descricao),
        if (m.contraparte.isNotEmpty)
          LinhaDado(m.receita ? 'Origem' : 'Destinatário', m.contraparte),
        if (m.forma != null)
          LinhaDado(
            m.receita ? 'Forma de recebimento' : 'Forma de pagamento',
            m.forma!,
          ),
        if (m.importanciaId != null)
          const LinhaDado('Importância', 'Vinculada a uma importância'),
      ],
      acoes: [
        if (m.importanciaId != null)
          BotaoPrimario(
            texto: 'Ver importância',
            onPressed: () {
              nav.pop();
              abrirDetalheImportancia(nav.context, m.importanciaId!);
            },
          ),
        BotaoSecundario(
          texto: 'Editar $nome',
          onPressed: () {
            nav.pop();
            abrirFormMovimentacao(nav.context, m);
          },
        ),
      ],
      excluir: BotaoDestrutivo(
        texto: 'Excluir $nome',
        onPressed: () async {
          final ok = await confirmarExclusaoMovimentacao(context, m);
          if (!ok) return;
          try {
            await escopo.repositorio.excluirMovimentacao(m.id);
            escopo.dados.mudou();
            if (nav.mounted) {
              nav.pop();
              mostrarMensagem(
                nav.context,
                m.receita ? 'Receita excluída' : 'Despesa excluída',
              );
            }
          } on ErroApp catch (e) {
            if (context.mounted) {
              mostrarMensagem(context, e.mensagem, erro: true);
            }
          }
        },
      ),
    );
  }
}

// -------------------------------------------------------------- Confirmações
/// Pergunta o alcance de uma edição/exclusão em série (5.4.4).
Future<EscopoSerie?> perguntarEscopo(
  BuildContext context, {
  required String titulo,
  required String confirmar,
  String? mensagem,
  bool perigo = false,
}) {
  var escolhido = EscopoSerie.somenteEsta;
  return showDialog<EscopoSerie>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(titulo),
        scrollable: true,
        actionsAlignment: MainAxisAlignment.center,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (mensagem != null) ...[
              Text(mensagem),
              const SizedBox(height: 8),
            ],
            RadioGroup<EscopoSerie>(
              groupValue: escolhido,
              onChanged: (v) => setState(() => escolhido = v ?? escolhido),
              child: const Column(
                children: [
                  RadioListTile<EscopoSerie>(
                    contentPadding: EdgeInsets.zero,
                    value: EscopoSerie.somenteEsta,
                    title: Text('Somente esta ocorrência'),
                  ),
                  RadioListTile<EscopoSerie>(
                    contentPadding: EdgeInsets.zero,
                    value: EscopoSerie.estaEProximas,
                    title: Text('Esta e as próximas pendentes'),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: perigo
                ? FilledButton.styleFrom(backgroundColor: ctx.cores.erro)
                : null,
            onPressed: () => Navigator.pop(ctx, escolhido),
            child: Text(confirmar),
          ),
        ],
      ),
    ),
  );
}

/// Devolve o alcance escolhido, ou null se o usuário cancelou.
Future<EscopoSerie?> confirmarExclusaoAtividade(
  BuildContext context,
  Atividade a,
) async {
  if (a.serieId != null && !a.concluida) {
    return perguntarEscopo(
      context,
      titulo: 'Excluir atividade recorrente',
      mensagem:
          'Excluir "${a.nome}" não pode ser desfeito. Escolha o que '
          'apagar:',
      confirmar: 'Excluir atividade',
      perigo: true,
    );
  }
  final ok = await confirmar(
    context,
    titulo: 'Excluir a atividade "${a.nome}"?',
    mensagem: 'Não é possível desfazer.',
    confirmarTexto: 'Excluir atividade',
    cancelarTexto: 'Manter atividade',
    perigo: true,
  );
  return ok ? EscopoSerie.somenteEsta : null;
}

Future<EscopoSerie?> confirmarExclusaoImportancia(
  BuildContext context,
  Importancia i,
) async {
  final consequencia = i.paga
      ? 'A despesa já registrada será mantida no Financeiro, sem vínculo.'
      : 'Não é possível desfazer.';
  if (i.serieId != null && !i.concluida) {
    return perguntarEscopo(
      context,
      titulo: 'Excluir a importância "${i.nome}"?',
      mensagem: consequencia,
      confirmar: 'Excluir importância',
      perigo: true,
    );
  }
  final ok = await confirmar(
    context,
    titulo: 'Excluir a importância "${i.nome}"?',
    mensagem: consequencia,
    confirmarTexto: 'Excluir importância',
    cancelarTexto: 'Manter importância',
    perigo: true,
  );
  return ok ? EscopoSerie.somenteEsta : null;
}

Future<bool> confirmarExclusaoMovimentacao(
  BuildContext context,
  Movimentacao m,
) {
  final nome = m.receita ? 'receita' : 'despesa';
  final partes = <String>[
    '${Fmt.moeda(m.valor)}, em ${Fmt.data(m.data)}.',
    'Os totais serão atualizados.',
    if (m.importanciaId != null)
      'A importância vinculada voltará a ficar pendente.',
  ];
  return confirmar(
    context,
    titulo: 'Excluir a $nome "${m.nome}"?',
    mensagem: partes.join('\n'),
    confirmarTexto: 'Excluir $nome',
    cancelarTexto: 'Manter $nome',
    perigo: true,
  );
}
