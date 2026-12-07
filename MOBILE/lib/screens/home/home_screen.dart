import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../data/preferencia_valores.dart';
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/linhas.dart';
import '../adicionar.dart';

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
      body: SafeArea(
        bottom: false,
        child: PuxarParaAtualizar(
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
              entreSecoes,
              TituloSecao('Finanças', complemento: _Mes(hoje: hoje)),
              const SizedBox(height: Espaco.x8),
              BlocoAsync<ResumoFinanceiro>(
                chave: chaveDia,
                alturaCarregando: 240,
                carregar: () => repo.resumoMes(hoje.year, hoje.month),
                mensagemErro:
                    'Não foi possível carregar seus dados financeiros.',
                construir: (ctx, r) => _SaldoDoMes(resumo: r, hoje: hoje),
              ),
              // Fora do bloco acima: continuam à mão mesmo sem o saldo.
              const SizedBox(height: Espaco.x16),
              AcoesRapidas(acoesDeCadastro(context, data: hoje)),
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
              entreSecoes,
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
              const SizedBox(height: Espaco.x16),
              BlocoAsync<ResumoDia>(
                chave: chaveDia,
                alturaCarregando: 88,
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
                  style: Tipo.saudacao,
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
            onTap: () => abrirPerfil(context),
            radius: alturaAcao / 2,
            child: Container(
              width: alturaAcao,
              height: alturaAcao,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.selecionado,
                shape: BoxShape.circle,
                border: Border.all(color: c.destaqueBorda),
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

// ----------------------------------------------------------------- Finanças
class _Mes extends StatelessWidget {
  const _Mes({required this.hoje});
  final DateTime hoje;

  @override
  Widget build(BuildContext context) {
    final cor = context.cores.textoSecundario;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Icon(Icons.calendar_today_outlined, size: 18, color: cor),
        ),
        const SizedBox(width: Espaco.x8),
        Flexible(
          child: Text(
            Fmt.mesAno(hoje.year, hoje.month),
            style: Tipo.secundario.copyWith(
              color: cor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _SaldoDoMes extends StatelessWidget {
  const _SaldoDoMes({required this.resumo, required this.hoje});
  final ResumoFinanceiro resumo;
  final DateTime hoje;

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navegacao;
    void ver([TipoMov? tipo]) => nav.ir(
      IntencaoAba(
        Aba.financeiro,
        ano: hoje.year,
        mes: hoje.month,
        tipoMov: tipo,
        abrirMovimentacoes: tipo != null,
      ),
    );
    final saldo = resumo.saldoAcumulado;
    return CartaoSaldo(
      rotulo: 'Saldo atual',
      valor: saldo < 0 ? '− ${Fmt.moeda(-saldo)}' : Fmt.moeda(saldo),
      negativo: saldo < 0,
      onTap: ver,
      colunas: [
        ColunaSaldo(
          rotulo: 'Receitas do mês',
          valor: Fmt.moeda(resumo.receitas),
          entrada: true,
          onTap: () => ver(TipoMov.receita),
        ),
        ColunaSaldo(
          rotulo: 'Despesas do mês',
          valor: Fmt.moeda(resumo.despesas),
          entrada: false,
          onTap: () => ver(TipoMov.despesa),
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
    return Bloco(
      padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
      child: LinhaLista(
        titulo: quantidade == 1
            ? 'Você tem 1 importância atrasada'
            : 'Você tem $quantidade importâncias atrasadas',
        marca: SeloIcone(
          Icons.error_outline,
          cor: context.cores.erro,
          fundo: context.cores.neutro,
        ),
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
        TituloSecao('Hoje', acao: 'Ver atividades', onAcao: verTodas),
        const SizedBox(height: Espaco.x4),
        if (c.total == 0) ...[
          _SemAtividade(aoCriar: () => abrirFormAtividade(context, data: hoje)),
          if (pendencias != null) ...[
            const SizedBox(height: Espaco.x8),
            Secao(children: [pendencias]),
          ],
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
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(Raio.selo),
                        backgroundColor: context.cores.trilho,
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
                      '${a.categoria} · ${Fmt.hora(a.inicio)}–'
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

class _SemAtividade extends StatelessWidget {
  const _SemAtividade({required this.aoCriar});
  final VoidCallback aoCriar;

  @override
  Widget build(BuildContext context) {
    return Bloco(
      padding: const EdgeInsets.fromLTRB(
        Espaco.x16,
        Espaco.x16,
        Espaco.x16,
        Espaco.x8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SeloIcone(Icons.event_available_outlined),
          const SizedBox(width: Espaco.x12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: Espaco.x8),
                  child: Text(
                    'Nenhuma atividade para hoje',
                    style: Tipo.corpoForte,
                  ),
                ),
                TextButton.icon(
                  onPressed: aoCriar,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Nova atividade'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Resumo do dia
class _ResumoDia extends StatefulWidget {
  const _ResumoDia({required this.resumo});
  final ResumoDia resumo;

  @override
  State<_ResumoDia> createState() => _ResumoDiaState();
}

class _ResumoDiaState extends State<_ResumoDia> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.resumo;
    final c = context.cores;
    // AnimatedSize não aceita duração zero: sem movimento, sem animação.
    final semMovimento = MediaQuery.disableAnimationsOf(context);
    final duracao = semMovimento
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final saldo = r.saldo;
    final corpo = !_aberto
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(),
                LinhaDado(
                  'Receitas de hoje',
                  context.dinheiro('+ ${Fmt.moeda(r.receitas)}'),
                  tom: Tom.sucesso,
                ),
                const Divider(),
                LinhaDado(
                  'Despesas de hoje',
                  context.dinheiro(Fmt.moeda(r.despesas)),
                ),
                const Divider(),
                LinhaDado(
                  'Saldo do dia',
                  context.dinheiro(
                    saldo < 0 ? '− ${Fmt.moeda(-saldo)}' : Fmt.moeda(saldo),
                  ),
                  tom: saldo < 0 ? Tom.erro : null,
                  forte: Tipo.secao,
                ),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bloco(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MergeSemantics(
                child: Semantics(
                  button: true,
                  expanded: _aberto,
                  child: InkWell(
                    onTap: () => setState(() => _aberto = !_aberto),
                    child: Padding(
                      padding: const EdgeInsets.all(Espaco.x16),
                      child: Row(
                        children: [
                          const SeloIcone(
                            Icons.account_balance_wallet_outlined,
                          ),
                          const SizedBox(width: Espaco.x12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Resumo financeiro do dia',
                                  style: Tipo.corpoForte,
                                ),
                                Text(
                                  'Receitas e despesas de hoje',
                                  style: Tipo.secundario.copyWith(
                                    color: c.textoSecundario,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ExcludeSemantics(
                            child: AnimatedRotation(
                              turns: _aberto ? 0.25 : 0,
                              duration: duracao,
                              child: Icon(
                                Icons.chevron_right,
                                color: c.textoSecundario,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (semMovimento)
                corpo
              else
                AnimatedSize(
                  duration: duracao,
                  alignment: Alignment.topCenter,
                  child: corpo,
                ),
            ],
          ),
        ),
        if (_aberto)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Espaco.x4,
              Espaco.x8,
              Espaco.x4,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.info_outline,
                    size: 18,
                    color: c.textoSecundario,
                  ),
                ),
                const SizedBox(width: Espaco.x8),
                Expanded(
                  child: Text(
                    'Importâncias que vencem hoje só entram nas despesas '
                    'depois de pagas.',
                    style: Tipo.secundario.copyWith(color: c.textoSecundario),
                  ),
                ),
              ],
            ),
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
          acao: 'Ver todas',
          dica: 'Ver todas as movimentações',
          onAcao: verTodas,
        ),
        const SizedBox(height: Espaco.x4),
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
                  ocultavel: true,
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
          acao: 'Ver todas',
          dica: 'Ver todas as importâncias',
          onAcao: verTodas,
        ),
        const SizedBox(height: Espaco.x4),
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
                    'Neste mês, incluindo as atrasadas',
                    style: Tipo.secundario.copyWith(
                      color: context.cores.textoSecundario,
                    ),
                  ),
                ],
                valor: _Contagem(n),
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
        Situacao(prazo.texto, prazo.tom, icone: prazo.icone),
      ],
      valor: imp.temDespesa
          ? Text(
              context.dinheiro(Fmt.moeda(imp.valorPrevisto)),
              style: Tipo.corpoForte,
            )
          : null,
      onTap: () => abrirDetalheImportancia(context, imp.id),
    );
  }
}

/// Quantidade de importâncias pendentes, num selo.
class _Contagem extends StatelessWidget {
  const _Contagem(this.quantidade);
  final int quantidade;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: Espaco.x8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: quantidade == 0 ? c.neutro : c.atencaoFundo,
        borderRadius: BorderRadius.circular(Raio.selo),
      ),
      child: Text(
        '$quantidade',
        semanticsLabel: quantidade == 1
            ? '1 pendente'
            : '$quantidade pendentes',
        style: Tipo.corpoForte.copyWith(
          color: quantidade == 0 ? c.texto : c.atencao,
        ),
      ),
    );
  }
}
