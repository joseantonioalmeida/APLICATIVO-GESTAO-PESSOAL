import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../data/cliente_api.dart' show mensagemSemConexao;
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/linhas.dart';

/// Tela 7 - Importâncias.
class ImportanciasScreen extends StatefulWidget {
  const ImportanciasScreen({super.key});

  @override
  State<ImportanciasScreen> createState() => _ImportanciasScreenState();
}

class _ImportanciasScreenState extends State<ImportanciasScreen> {
  FiltroImportancia _filtro = FiltroImportancia.todos;
  late int _ano;
  late int _mes;
  bool _iniciado = false;

  final _busca = TextEditingController();
  String _termo = '';
  Timer? _debounce;
  Timer? _relogio;
  Timer? _tempoDestaque;
  DateTime? _diaVisto;
  String? _destaqueId;

  List<Importancia>? _itens;
  bool _carregando = true;
  Object? _erro;

  /// Filtro, mês e busca que produziram [_itens].
  Object? _consultaDosItens;
  int _geracao = 0;
  AppScope? _escopo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = AppScope.of(context);
    if (_escopo != e) {
      _escopo?.navegacao.removeListener(_aoNavegar);
      _escopo?.dados.removeListener(_carregar);
      _escopo = e;
      e.navegacao.addListener(_aoNavegar);
      e.dados.addListener(_carregar);
    }
    if (!_iniciado) {
      _iniciado = true;
      _ano = e.hoje.year;
      _mes = e.hoje.month;
      _diaVisto = e.hoje;
      _relogio = Timer.periodic(const Duration(seconds: 20), (_) {
        final es = _escopo;
        if (es == null || !mounted) return;
        if (_diaVisto != null && !Fmt.mesmoDia(_diaVisto!, es.hoje)) {
          setState(() => _diaVisto = es.hoje);
          _carregar();
        }
      });
      _aoNavegar();
      _carregar();
    }
  }

  @override
  void dispose() {
    _escopo?.navegacao.removeListener(_aoNavegar);
    _escopo?.dados.removeListener(_carregar);
    _debounce?.cancel();
    _relogio?.cancel();
    _tempoDestaque?.cancel();
    _busca.dispose();
    super.dispose();
  }

  void _aoNavegar() {
    final e = _escopo;
    if (e == null) return;
    final it = e.navegacao.consumir(Aba.importancias);
    if (it == null) return;
    setState(() {
      if (it.filtroImportancia != null) {
        _filtro = it.filtroImportancia!;
        _busca.clear();
        _termo = '';
        _ano = e.hoje.year;
        _mes = e.hoje.month;
      }
      _destaqueId = it.destaqueId;
    });
    _tempoDestaque?.cancel();
    if (it.destaqueId != null) {
      _tempoDestaque = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _destaqueId = null);
      });
    }
    _carregar();
  }

  Future<void> _carregar() async {
    final e = _escopo;
    if (e == null || !mounted) return;
    final g = ++_geracao;
    final consulta = (_filtro, _ano, _mes, _termo);
    setState(() {
      _carregando = _itens == null;
      _erro = null;
    });
    try {
      final r = await e.repositorio.consultarImportancias(
        _filtro,
        ano: _ano,
        mes: _mes,
        busca: _termo,
      );
      if (!mounted || g != _geracao) return;
      setState(() {
        _itens = r;
        _consultaDosItens = consulta;
        _carregando = false;
      });
    } catch (er) {
      if (!mounted || g != _geracao) return;
      setState(() {
        _erro = er;
        // Só mantém a lista se ela for da mesma consulta.
        if (_consultaDosItens != consulta) _itens = null;
        _carregando = false;
      });
    }
  }

  void _mudarFiltro(FiltroImportancia f) {
    setState(() {
      _filtro = f;
      _itens = null;
    });
    _carregar();
  }

  void _mudarMes(int delta) {
    final d = DateTime(_ano, _mes + delta);
    setState(() {
      _ano = d.year;
      _mes = d.month;
      _itens = null;
    });
    _carregar();
  }

  Future<void> _filtrar(bool mesAtual) async {
    final r = await abrirFiltros<FiltroImportancia>(
      context,
      inicial: _filtro,
      limpo: FiltroImportancia.todos,
      textoAplicar: 'Mostrar importâncias',
      construir: (ctx, v, mudar) => [
        GrupoFiltro(
          'Quais mostrar',
          child: Segmentado<FiltroImportancia>(
            opcoes: FiltroImportancia.values,
            valor: v,
            rotuloDe: (f) => _rotulo(f, mesAtual),
            aoMudar: mudar,
          ),
        ),
      ],
    );
    if (r != null && mounted && r != _filtro) _mudarFiltro(r);
  }

  String _rotulo(FiltroImportancia f, bool mesAtual) =>
      f == FiltroImportancia.mes && !mesAtual ? 'Mês selecionado' : f.rotulo;

  void _limparTudo() {
    _debounce?.cancel();
    _busca.clear();
    _termo = '';
    _mudarFiltro(FiltroImportancia.todos);
  }

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final hoje = escopo.hoje;
    final mesAtual = _ano == hoje.year && _mes == hoje.month;
    final itens = _itens;
    final filtrado = _filtro != FiltroImportancia.todos;
    final erro = _erro;
    final semConexao = erro is ErroApp && erro.mensagem == mensagemSemConexao;

    return TelaAba(
      titulo: 'Importâncias',
      child: PuxarParaAtualizar(
        onRefresh: _carregar,
        child: Builder(
          builder: (ctx) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: comBarras(
              ctx,
              const EdgeInsets.fromLTRB(
                Espaco.tela,
                Espaco.x12,
                Espaco.tela,
                Espaco.x24,
              ),
            ),
            children: [
              BuscaComFiltros(
                busca: CampoTexto(
                  dica: 'Buscar',
                  icone: Icons.search,
                  controller: _busca,
                  alturaCampo: alturaAcao,
                  acao: TextInputAction.search,
                  onChanged: (t) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 300), () {
                      if (!mounted) return;
                      setState(() => _termo = t);
                      _carregar();
                    });
                  },
                ),
                botao: BotaoFiltros(
                  ativos: filtrado ? 1 : 0,
                  onTap: () => _filtrar(mesAtual),
                ),
              ),
              ResumoFiltros(
                filtros: [
                  if (filtrado)
                    FiltroAtivo(
                      _rotulo(_filtro, mesAtual),
                      () => _mudarFiltro(FiltroImportancia.todos),
                    ),
                ],
              ),
              if (_filtro == FiltroImportancia.mes)
                BarraPeriodo(
                  texto: Fmt.mesAno(_ano, _mes),
                  anterior: () => _mudarMes(-1),
                  proximo: () => _mudarMes(1),
                  dicaAnterior: 'Mês anterior',
                  dicaProximo: 'Próximo mês',
                ),
              const SizedBox(height: Espaco.x16),
              if (erro != null && itens != null)
                AvisoDesatualizado(semConexao: semConexao, onTentar: _carregar),
              if (_carregando)
                const EstadoCarregando(altura: 200)
              else if (erro != null && itens == null)
                EstadoErro(
                  mensagem: 'Não foi possível carregar suas importâncias.',
                  semConexao: semConexao,
                  onTentar: _carregar,
                )
              else if (itens != null && itens.isEmpty)
                (_termo.trim().isEmpty && !filtrado)
                    ? const EstadoVazio(
                        mensagem: 'Nenhuma importância ainda',
                        porque:
                            'Cadastre contas e compromissos para ser '
                            'avisado no dia.',
                        icone: Icons.event_outlined,
                      )
                    : EstadoVazio(
                        mensagem: 'Nada encontrado',
                        porque:
                            'Nenhuma importância combina com a busca ou os '
                            'filtros.',
                        acao: 'Limpar filtros',
                        onAcao: _limparTudo,
                        icone: Icons.search_off,
                      )
              else if (itens != null)
                ..._grupos(itens, hoje),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _grupos(List<Importancia> itens, DateTime hoje) {
    final atrasadas = itens
        .where((i) => !i.concluida && i.data.isBefore(hoje))
        .toList();
    final doDia = itens
        .where((i) => !i.concluida && Fmt.mesmoDia(i.data, hoje))
        .toList();
    final proximas = itens
        .where((i) => !i.concluida && i.data.isAfter(hoje))
        .toList();
    final concluidas = itens.where((i) => i.concluida).toList();

    final w = <Widget>[];
    void grupo(String titulo, List<Importancia> l) {
      if (l.isEmpty) return;
      w.add(TituloSecao('$titulo · ${Fmt.pluralImportancias(l.length)}'));
      w.add(
        Secao(
          children: [
            for (final i in l)
              _ItemImportancia(
                imp: i,
                hoje: hoje,
                destaque: i.id == _destaqueId,
              ),
          ],
        ),
      );
      w.add(const SizedBox(height: Espaco.x24));
    }

    grupo('Atrasadas', atrasadas);
    grupo('Hoje', doDia);
    // Próximas, uma seção por mês.
    final porMes = <String, List<Importancia>>{};
    for (final i in proximas) {
      porMes.putIfAbsent('${i.data.year}-${i.data.month}', () => []).add(i);
    }
    for (final l in porMes.values) {
      grupo(Fmt.mesAnoData(l.first.data), l);
    }
    grupo('Concluídas', concluidas);
    return w;
  }
}

class _ItemImportancia extends StatelessWidget {
  const _ItemImportancia({
    required this.imp,
    required this.hoje,
    this.destaque = false,
  });
  final Importancia imp;
  final DateTime hoje;
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    final prazo = PrazoImportancia.de(imp, hoje);
    final secundario = Tipo.secundario.copyWith(
      color: context.cores.textoSecundario,
    );
    final quando = imp.horario == null
        ? Fmt.data(imp.data)
        : '${Fmt.data(imp.data)} · ${Fmt.hora(imp.horario!)}';
    final valor = imp.paga
        ? Fmt.moeda(imp.valorPago ?? imp.valorPrevisto)
        : (imp.temDespesa ? Fmt.moeda(imp.valorPrevisto) : null);
    return LinhaLista(
      titulo: imp.nome,
      destaque: destaque,
      detalhes: [
        Text('${imp.categoria} · $quando', style: secundario),
        if (imp.descricao.isNotEmpty) Text(imp.descricao, style: secundario),
        if (imp.periodicidade != Periodicidade.nenhuma)
          Text(imp.periodicidade.textoRepete, style: secundario),
        if (valor == null) Text('Sem despesa', style: secundario),
        if (imp.paga)
          const Situacao('Pago', Tom.sucesso)
        else if (imp.concluida)
          const Situacao('Concluída', Tom.sucesso)
        else if (prazo != null)
          Situacao(prazo.texto, prazo.tom, icone: prazo.icone),
        if (destaque) const Situacao('Salva agora', Tom.informacao),
      ],
      valor: valor == null ? null : Text(valor, style: Tipo.corpoForte),
      onTap: () => abrirDetalheImportancia(context, imp.id),
    );
  }
}
