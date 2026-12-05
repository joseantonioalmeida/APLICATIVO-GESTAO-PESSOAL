import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/linhas.dart';

/// Tela 4 - Início.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _timer;
  DateTime? _hojeVisto;
  final _processando = <String>{};

  @override
  void initState() {
    super.initState();
    // Acompanha a virada do dia com a tela aberta.
    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _verificarDia(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _verificarDia() {
    if (!mounted) return;
    final hoje = AppScope.of(context).hoje;
    if (_hojeVisto != null && !Fmt.mesmoDia(_hojeVisto!, hoje)) {
      setState(() => _hojeVisto = hoje);
      AppScope.of(context).dados.mudou();
    }
  }

  Future<void> _alternar(Atividade a) async {
    if (_processando.contains(a.id)) return;
    final escopo = AppScope.of(context);
    setState(() => _processando.add(a.id));
    try {
      await escopo.repositorio.alterarConclusaoAtividade(a.id, !a.concluida);
      escopo.dados.mudou();
      if (mounted) {
        mostrarMensagem(
          context,
          a.concluida ? 'Atividade reaberta' : 'Atividade concluída',
        );
      }
    } on ErroApp catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _processando.remove(a.id));
    }
  }

  Future<void> _adicionar(DateTime hoje) => painelAcoes(
    context,
    titulo: 'Adicionar',
    acoes: [
      Acao(
        'Nova atividade',
        Icons.format_list_bulleted,
        () => abrirFormAtividade(context, data: hoje),
      ),
      Acao(
        'Nova importância',
        Icons.event_outlined,
        () => abrirFormImportancia(context),
      ),
      Acao('Nova receita', Icons.south_west, () => abrirFormReceita(context)),
      Acao('Nova despesa', Icons.north_east, () => abrirFormDespesa(context)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final hoje = escopo.hoje;
    _hojeVisto ??= hoje;
    final chaveDia = '${hoje.year}-${hoje.month}-${hoje.day}';
    final nav = escopo.navegacao;
    final repo = escopo.repositorio;
    const entreSecoes = SizedBox(height: Espaco.x24);

    return Scaffold(
      bottomNavigationBar: BarraAcao(
        child: BotaoPrimario(
          texto: 'Adicionar',
          icone: Icons.add,
          onPressed: () => _adicionar(hoje),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => escopo.dados.mudou(),
          child: RolagemDeBlocos(
            padding: const EdgeInsets.fromLTRB(
              Espaco.tela,
              Espaco.x16,
              Espaco.tela,
              Espaco.x24,
            ),
            children: [
              _Cabecalho(hoje: hoje, chave: chaveDia),
              const SizedBox(height: Espaco.x12),
              BlocoAsync<ResumoFinanceiro>(
                chave: chaveDia,
                carregar: () => repo.resumoMes(hoje.year, hoje.month),
                mensagemErro:
                    'Não foi possível carregar seus dados financeiros.',
                construir: (ctx, r) => _IndicadoresMes(resumo: r, hoje: hoje),
              ),
              BlocoAsync<int>(
                chave: chaveDia,
                alturaCarregando: 0,
                carregar: repo.totalAtrasadas,
                construir: (ctx, n) => n == 0
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: Espaco.x12),
                        child: _AvisoAtrasadas(quantidade: n),
                      ),
              ),
              const SizedBox(height: Espaco.x16),
              BlocoAsync<_DadosHoje>(
                chave: chaveDia,
                mensagemErro: 'Não foi possível carregar suas atividades.',
                carregar: () async {
                  // Em paralelo: uma não depende da outra.
                  final (c, p) = await (
                    repo.consultarAtividades(
                      FiltroAtividades(data: hoje),
                      limite: 1000,
                    ),
                    repo.pendenciasAnteriores(),
                  ).wait;
                  return _DadosHoje(c, p);
                },
                construir: (ctx, d) => _SecaoHoje(
                  hoje: hoje,
                  dados: d,
                  processando: _processando,
                  aoAlternar: _alternar,
                ),
              ),
              entreSecoes,
              BlocoAsync<ResumoDia>(
                chave: chaveDia,
                carregar: () => repo.resumoDia(hoje),
                mensagemErro:
                    'Não foi possível carregar seus dados financeiros.',
                construir: (ctx, r) => _ResumoDia(resumo: r),
              ),
              entreSecoes,
              BlocoAsync<ConsultaMov>(
                chave: chaveDia,
                mensagemErro: 'Não foi possível carregar suas movimentações.',
                carregar: () => repo.consultarMovimentacoes(
                  FiltroMov(ano: hoje.year, mes: hoje.month),
                  limite: 5,
                ),
                construir: (ctx, c) => _MovimentacoesRecentes(
                  consulta: c,
                  verTodas: () => nav.ir(
                    IntencaoAba(
                      Aba.financeiro,
                      ano: hoje.year,
                      mes: hoje.month,
                      abrirMovimentacoes: true,
                    ),
                  ),
                ),
              ),
              entreSecoes,
              BlocoAsync<List<Importancia>>(
                chave: chaveDia,
                mensagemErro: 'Não foi possível carregar suas importâncias.',
                carregar: () => repo.proximasImportancias(limite: 3),
                construir: (ctx, l) => _ProximasImportancias(
                  itens: l,
                  hoje: hoje,
                  verTodas: () => nav.ir(
                    const IntencaoAba(
                      Aba.importancias,
                      filtroImportancia: FiltroImportancia.todos,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DadosHoje {
  _DadosHoje(this.consulta, this.pendencias);
  final ConsultaAtividades consulta;
  final PendenciasAnteriores pendencias;
}

// ---------------------------------------------------------------- Cabeçalho
class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.hoje, required this.chave});
  final DateTime hoje;
  final String chave;

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final u = escopo.repositorio.usuario;
    final c = context.cores;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Olá, ${u?.primeiroNome ?? ''}!',
                  style: Tipo.tituloTela,
                ),
              ),
              const SizedBox(height: Espaco.x4),
              Text(
                Fmt.dataCompleta(hoje),
                style: Tipo.secundario.copyWith(color: c.textoSecundario),
              ),
            ],
          ),
        ),
        const SizedBox(width: Espaco.x8),
        // Atualiza sozinho (a cada minuto, ao voltar ao app e após mudanças).
        ListenableBuilder(
          listenable: escopo.avisos,
          builder: (ctx, _) => _Sino(naoLidas: escopo.avisos.naoLidas),
        ),
        const SizedBox(width: Espaco.x8),
        Semantics(
          container: true,
          button: true,
          label: 'Abrir perfil',
          child: InkResponse(
            onTap: () => escopo.navegacao.irPara(Aba.perfil),
            radius: alturaAcao / 2,
            child: Container(
              width: alturaAcao,
              height: alturaAcao,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.selecionado,
                shape: BoxShape.circle,
              ),
              child: ExcludeSemantics(
                child: Text(
                  u?.iniciais ?? '',
                  textScaler: TextScaler.noScaling,
                  style: Tipo.corpoForte.copyWith(color: c.acao),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Sino extends StatelessWidget {
  const _Sino({required this.naoLidas});
  final int naoLidas;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return IconButton(
      onPressed: () => abrirNotificacoes(context),
      icon: Badge(
        isLabelVisible: naoLidas > 0,
        backgroundColor: c.erro,
        textColor: c.sobreAcao,
        label: ExcludeSemantics(
          child: Text(naoLidas > 99 ? '99+' : '$naoLidas'),
        ),
        child: Icon(
          Icons.notifications_none,
          semanticLabel: naoLidas > 0
              ? 'Notificações, $naoLidas não lidas'
              : 'Notificações',
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Indicadores
class _IndicadoresMes extends StatelessWidget {
  const _IndicadoresMes({required this.resumo, required this.hoje});
  final ResumoFinanceiro resumo;
  final DateTime hoje;

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navegacao;
    final secundario = Tipo.secundario.copyWith(
      color: context.cores.textoSecundario,
    );
    return Secao(
      titulo: Fmt.mesAno(hoje.year, hoje.month),
      padding: EdgeInsets.zero,
      children: [
        MergeSemantics(
          child: InkWell(
            onTap: () => nav.ir(
              IntencaoAba(Aba.financeiro, ano: hoje.year, mes: hoje.month),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Espaco.x16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Saldo atual', style: secundario),
                  ValorDestaque(
                    Fmt.moeda(resumo.saldoAcumulado),
                    negativo: resumo.saldoAcumulado < 0,
                  ),
                  const SizedBox(height: Espaco.x4),
                  if (resumo.saldoAnterior != 0)
                    Text(
                      'Saldo anterior ${Fmt.moeda(resumo.saldoAnterior)}',
                      style: secundario,
                    ),
                  Text(
                    'Receitas ${Fmt.moeda(resumo.receitas)} – '
                    'Despesas ${Fmt.moeda(resumo.despesas)}',
                    style: secundario,
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
          child: LinhaLista(
            titulo: 'Despesas do mês',
            detalhes: [
              Text(
                textoComparacao(resumo.compDespesas, gasto: true),
                style: secundario,
              ),
            ],
            valor: Text(Fmt.moeda(resumo.despesas), style: Tipo.corpoForte),
            seta: true,
            onTap: () => nav.ir(
              IntencaoAba(
                Aba.financeiro,
                ano: hoje.year,
                mes: hoje.month,
                tipoMov: TipoMov.despesa,
                abrirMovimentacoes: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Aumento de gastos de 8,0% vs. 01–29/08", "Sem base de comparação"...
String textoComparacao(Comparacao c, {required bool gasto}) {
  if (c.mensagem != null) return c.mensagem!;
  final p = c.percentual;
  if (p == null) return '';
  final vs = ' vs. ${c.intervalo}';
  if (p == 0) return 'Estável$vs';
  if (p > 0) {
    return '${gasto ? 'Aumento de gastos de' : 'Aumento de'} ${Fmt.percentual(p)}$vs';
  }
  return '${gasto ? 'Redução de gastos de' : 'Redução de'} ${Fmt.percentual(p)}$vs';
}

class _AvisoAtrasadas extends StatelessWidget {
  const _AvisoAtrasadas({required this.quantidade});
  final int quantidade;

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navegacao;
    final cor = context.cores.erro;
    return Bloco(
      borda: cor,
      padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
      child: LinhaLista(
        titulo: quantidade == 1
            ? 'Você tem 1 importância atrasada'
            : 'Você tem $quantidade importâncias atrasadas',
        detalhes: const [Situacao('Ver atrasadas', Tom.erro)],
        seta: true,
        onTap: () => nav.ir(
          const IntencaoAba(
            Aba.importancias,
            filtroImportancia: FiltroImportancia.atrasados,
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- Hoje
class _SecaoHoje extends StatelessWidget {
  const _SecaoHoje({
    required this.hoje,
    required this.dados,
    required this.processando,
    required this.aoAlternar,
  });
  final DateTime hoje;
  final _DadosHoje dados;
  final Set<String> processando;
  final ValueChanged<Atividade> aoAlternar;

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navegacao;
    final c = dados.consulta;
    final todas = [...c.itens];
    // Pendentes primeiro; depois concluídas; por horário inicial.
    todas.sort((a, b) {
      if (a.concluida != b.concluida) return a.concluida ? 1 : -1;
      return a.inicio.compareTo(b.inicio);
    });
    final previa = todas.take(3).toList();
    final p = dados.pendencias;
    void verTodas() =>
        nav.ir(IntencaoAba(Aba.atividades, data: hoje, limparFiltros: true));

    final pendencias = p.quantidade == 0
        ? null
        : LinhaLista(
            titulo: p.quantidade == 1
                ? '1 pendência de dias anteriores'
                : '${p.quantidade} pendências de dias anteriores',
            detalhes: const [Situacao('Ver pendências', Tom.atencao)],
            seta: true,
            onTap: () => nav.ir(
              IntencaoAba(
                Aba.atividades,
                data: p.maisAntiga,
                situacao: SituacaoFiltro.pendentes,
                limparFiltros: true,
              ),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloSecao('Hoje', acao: 'Ver todas as atividades', onAcao: verTodas),
        if (c.total == 0) ...[
          EstadoVazio(
            mensagem: 'Nenhuma atividade para hoje',
            porque: 'O que você planejar para hoje aparece aqui.',
            acao: 'Nova atividade',
            onAcao: () => abrirFormAtividade(context, data: hoje),
            icone: Icons.event_available_outlined,
          ),
          if (pendencias != null) Secao(children: [pendencias]),
        ] else
          Secao(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Espaco.x12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c.concluidas} de ${c.total} atividades concluídas',
                      style: Tipo.corpoForte,
                    ),
                    const SizedBox(height: Espaco.x8),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: c.concluidas / c.total,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(Raio.selo),
                        backgroundColor: context.cores.linha,
                      ),
                    ),
                    if (c.pendentes == 0) ...[
                      const SizedBox(height: Espaco.x8),
                      const Situacao(
                        'Todas as atividades de hoje foram concluídas',
                        Tom.sucesso,
                      ),
                    ],
                  ],
                ),
              ),
              for (final a in previa)
                LinhaLista(
                  titulo: a.nome,
                  inicio: ControleConclusao(
                    concluida: a.concluida,
                    ocupado: processando.contains(a.id),
                    onTap: () => aoAlternar(a),
                  ),
                  detalhes: [
                    Text(
                      '${a.categoria} · ${Fmt.hora(a.inicio)} – '
                      '${Fmt.hora(a.fim)}',
                      style: Tipo.secundario.copyWith(
                        color: context.cores.textoSecundario,
                      ),
                    ),
                    Situacao(
                      a.concluida ? 'Concluída' : 'Pendente',
                      a.concluida ? Tom.sucesso : Tom.atencao,
                    ),
                  ],
                  onTap: () => abrirDetalheAtividade(context, a.id),
                ),
              ?pendencias,
            ],
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ Resumo do dia
class _ResumoDia extends StatelessWidget {
  const _ResumoDia({required this.resumo});
  final ResumoDia resumo;

  @override
  Widget build(BuildContext context) {
    final saldo = resumo.saldo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Secao(
          titulo: 'Resumo financeiro do dia',
          children: [
            LinhaDado(
              'Receitas de hoje',
              '+ ${Fmt.moeda(resumo.receitas)}',
              tom: resumo.receitas > 0 ? Tom.sucesso : null,
            ),
            LinhaDado('Despesas de hoje', Fmt.moeda(resumo.despesas)),
            LinhaDado(
              'Saldo do dia',
              saldo < 0 ? '− ${Fmt.moeda(-saldo)}' : Fmt.moeda(saldo),
              tom: saldo < 0 ? Tom.erro : null,
            ),
          ],
        ),
        const TextoAjuda(
          'Importâncias que vencem hoje e ainda não foram pagas não entram '
          'nas despesas.',
        ),
      ],
    );
  }
}

class _MovimentacoesRecentes extends StatelessWidget {
  const _MovimentacoesRecentes({
    required this.consulta,
    required this.verTodas,
  });
  final ConsultaMov consulta;
  final VoidCallback verTodas;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloSecao(
          'Movimentações recentes',
          acao: 'Ver movimentações',
          onAcao: verTodas,
        ),
        if (consulta.itens.isEmpty)
          const EstadoVazio(
            mensagem: 'Nenhuma movimentação neste mês',
            porque: 'Receitas e despesas cadastradas aparecem aqui.',
            icone: Icons.receipt_long_outlined,
          )
        else
          Secao(
            children: [
              for (final m in consulta.itens)
                LinhaMovimentacao(
                  mov: m,
                  onTap: () => abrirDetalheMovimentacao(context, m.id),
                ),
            ],
          ),
      ],
    );
  }
}

class _ProximasImportancias extends StatelessWidget {
  const _ProximasImportancias({
    required this.itens,
    required this.hoje,
    required this.verTodas,
  });
  final List<Importancia> itens;
  final DateTime hoje;
  final VoidCallback verTodas;

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloSecao(
          'Próximas importâncias',
          acao: 'Ver importâncias',
          onAcao: verTodas,
        ),
        BlocoAsync<int>(
          chave: '${hoje.year}-${hoje.month}',
          alturaCarregando: 0,
          carregar: () =>
              escopo.repositorio.totalPendentesDoMes(hoje.year, hoje.month),
          construir: (ctx, n) => Padding(
            padding: const EdgeInsets.only(bottom: Espaco.x8),
            child: Bloco(
              padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
              child: LinhaLista(
                titulo: 'Importâncias pendentes',
                detalhes: [
                  Text(
                    'Neste mês, com as atrasadas',
                    style: Tipo.secundario.copyWith(
                      color: context.cores.textoSecundario,
                    ),
                  ),
                ],
                valor: Text(
                  n == 1 ? '1 pendente' : '$n pendentes',
                  style: Tipo.corpoForte,
                ),
                seta: true,
                onTap: () => escopo.navegacao.ir(
                  const IntencaoAba(
                    Aba.importancias,
                    filtroImportancia: FiltroImportancia.mes,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (itens.isEmpty)
          const EstadoVazio(
            mensagem: 'Nada para os próximos dias',
            porque: 'Não há importância vencendo hoje nem depois.',
            icone: Icons.event_outlined,
          )
        else
          Secao(children: [for (final i in itens) _linha(context, i)]),
      ],
    );
  }

  Widget _linha(BuildContext context, Importancia imp) {
    final prazo = PrazoImportancia.de(imp, hoje)!;
    final quando = imp.horario == null
        ? Fmt.data(imp.data)
        : '${Fmt.data(imp.data)} · ${Fmt.hora(imp.horario!)}';
    return LinhaLista(
      titulo: imp.nome,
      detalhes: [
        Text(
          imp.temDespesa ? quando : '$quando · Sem despesa',
          style: Tipo.secundario.copyWith(color: context.cores.textoSecundario),
        ),
        Situacao(prazo.texto, prazo.tom),
      ],
      valor: imp.temDespesa
          ? Text(Fmt.moeda(imp.valorPrevisto), style: Tipo.corpoForte)
          : null,
      onTap: () => abrirDetalheImportancia(context, imp.id),
    );
  }
}
