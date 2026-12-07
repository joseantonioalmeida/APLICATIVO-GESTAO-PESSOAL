import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/categorias.dart';
import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../data/cliente_api.dart' show mensagemSemConexao;
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/linhas.dart';

/// Consulta completa de movimentações do mês (9.1.6).
class MovimentacoesScreen extends StatefulWidget {
  const MovimentacoesScreen({
    super.key,
    required this.ano,
    required this.mes,
    this.tipo,
    this.categoria,
  });
  final int ano;
  final int mes;
  final TipoMov? tipo;
  final String? categoria;

  @override
  State<MovimentacoesScreen> createState() => _MovimentacoesScreenState();
}

class _MovimentacoesScreenState extends State<MovimentacoesScreen> {
  static const _pagina = 10;
  late TipoMov? _tipo = widget.tipo;
  late String? _categoria = widget.categoria;
  String _termo = '';
  final _busca = TextEditingController();
  Timer? _debounce;

  List<Movimentacao> _itens = [];
  int _total = 0;
  bool _carregando = true;
  bool _carregandoMais = false;
  Object? _erro;
  int _geracao = 0;
  AppScope? _escopo;
  bool _iniciado = false;

  FiltroMov get _filtro => FiltroMov(
    ano: widget.ano,
    mes: widget.mes,
    busca: _termo,
    tipo: _tipo,
    categoria: _categoria,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = AppScope.of(context);
    if (_escopo != e) {
      _escopo?.dados.removeListener(_aoMudar);
      _escopo = e;
      e.dados.addListener(_aoMudar);
    }
    if (!_iniciado) {
      _iniciado = true;
      _carregar();
    }
  }

  @override
  void dispose() {
    _escopo?.dados.removeListener(_aoMudar);
    _debounce?.cancel();
    _busca.dispose();
    super.dispose();
  }

  void _aoMudar() => _carregar(preservar: true);

  Future<void> _carregar({bool preservar = false}) async {
    final e = _escopo;
    if (e == null || !mounted) return;
    final g = ++_geracao;
    final qtd = preservar ? _itens.length : 0;
    setState(() {
      _carregando = !preservar || _itens.isEmpty;
      _erro = null;
    });
    try {
      final c = await e.repositorio.consultarMovimentacoes(
        _filtro,
        limite: qtd > _pagina ? qtd : _pagina,
      );
      if (!mounted || g != _geracao) return;
      setState(() {
        _itens = c.itens;
        _total = c.total;
        _carregando = false;
      });
    } catch (er) {
      if (!mounted || g != _geracao) return;
      setState(() {
        _erro = er;
        // Só uma atualização do mesmo filtro mantém a lista na tela.
        if (!preservar) {
          _itens = [];
          _total = 0;
        }
        _carregando = false;
      });
    }
  }

  Future<void> _carregarMais() async {
    final e = _escopo;
    if (e == null || _carregandoMais) return;
    setState(() => _carregandoMais = true);
    try {
      final c = await e.repositorio.consultarMovimentacoes(
        _filtro,
        deslocamento: _itens.length,
        limite: _pagina,
      );
      if (!mounted) return;
      final ids = _itens.map((m) => m.id).toSet();
      setState(() {
        _itens = [..._itens, ...c.itens.where((m) => !ids.contains(m.id))];
        _total = c.total;
      });
    } catch (_) {
      if (mounted) {
        mostrarMensagem(
          context,
          'Não foi possível carregar mais lançamentos',
          erro: true,
        );
      }
    } finally {
      if (mounted) setState(() => _carregandoMais = false);
    }
  }

  void _limpar() {
    _debounce?.cancel();
    _busca.clear();
    setState(() {
      _termo = '';
      _tipo = null;
      _categoria = null;
    });
    _carregar();
  }

  static List<String> _categoriasDe(TipoMov? tipo) => switch (tipo) {
    TipoMov.receita => Categorias.receitas,
    TipoMov.despesa => Categorias.despesas,
    null => {...Categorias.despesas, ...Categorias.receitas}.toList()..sort(),
  };

  Future<void> _filtrar() async {
    final r = await abrirFiltros<(TipoMov?, String?)>(
      context,
      inicial: (_tipo, _categoria),
      limpo: (null, null),
      textoAplicar: 'Mostrar movimentações',
      construir: (ctx, v, mudar) => [
        GrupoFiltro(
          'Tipo',
          child: Segmentado<TipoMov?>(
            opcoes: const [null, TipoMov.receita, TipoMov.despesa],
            valor: v.$1,
            rotuloDe: (t) => switch (t) {
              null => 'Todas',
              TipoMov.receita => 'Receitas',
              TipoMov.despesa => 'Despesas',
            },
            // Categoria de um tipo não vale para o outro.
            aoMudar: (t) =>
                mudar((t, _categoriasDe(t).contains(v.$2) ? v.$2 : null)),
          ),
        ),
        GrupoFiltro(
          'Categoria',
          child: CampoSelecao<String>(
            titulo: 'Categoria',
            valor: v.$2 ?? 'Todas',
            opcoes: ['Todas', ..._categoriasDe(v.$1)],
            rotuloDe: (c) => c,
            aoEscolher: (c) => mudar((v.$1, c == 'Todas' ? null : c)),
          ),
        ),
      ],
    );
    if (r == null || !mounted) return;
    setState(() {
      _tipo = r.$1;
      _categoria = r.$2;
    });
    _carregar();
  }

  Future<void> _excluir(Movimentacao m) async {
    final ok = await confirmarExclusaoMovimentacao(context, m);
    if (!ok || !mounted) return;
    final e = _escopo!;
    try {
      await e.repositorio.excluirMovimentacao(m.id);
      e.dados.mudou();
      if (mounted) {
        mostrarMensagem(
          context,
          m.receita ? 'Receita excluída' : 'Despesa excluída',
        );
      }
    } on ErroApp catch (er) {
      if (mounted) mostrarMensagem(context, er.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtrado = _filtro.filtrado;
    final erro = _erro;
    final semConexao = erro is ErroApp && erro.mensagem == mensagemSemConexao;
    final ativos = [
      if (_tipo != null)
        FiltroAtivo(_tipo == TipoMov.receita ? 'Receitas' : 'Despesas', () {
          setState(() => _tipo = null);
          _carregar();
        }),
      if (_categoria != null)
        FiltroAtivo(_categoria!, () {
          setState(() => _categoria = null);
          _carregar();
        }),
    ];
    final palavra = _total == 1 ? 'movimentação' : 'movimentações';
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: barraDoTopo(
        context,
        leading: const BotaoVoltar(),
        titulo: Semantics(header: true, child: const Text('Movimentações')),
      ),
      body: PuxarParaAtualizar(
        onRefresh: () => _carregar(preservar: true),
        child: Builder(
          builder: (ctx) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: comBarras(
              ctx,
              const EdgeInsets.fromLTRB(
                Espaco.tela,
                Espaco.x8,
                Espaco.tela,
                Espaco.x24,
              ),
            ),
            children: [
              Text(Fmt.mesAno(widget.ano, widget.mes), style: Tipo.titulo),
              const SizedBox(height: Espaco.x12),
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
                botao: BotaoFiltros(ativos: ativos.length, onTap: _filtrar),
              ),
              ResumoFiltros(filtros: ativos),
              const SizedBox(height: Espaco.x12),
              if (!_carregando && _total > 0)
                Padding(
                  padding: const EdgeInsets.only(
                    left: Espaco.x4,
                    bottom: Espaco.x8,
                  ),
                  child: Text(
                    filtrado
                        ? '$_total $palavra '
                              '${_total == 1 ? 'encontrada' : 'encontradas'}'
                        : '$_total $palavra no mês',
                    style: Tipo.secundario.copyWith(
                      color: context.cores.textoSecundario,
                    ),
                  ),
                ),
              if (erro != null && _itens.isNotEmpty)
                AvisoDesatualizado(
                  semConexao: semConexao,
                  onTentar: () => _carregar(preservar: true),
                ),
              if (_carregando)
                const EstadoCarregando(altura: 200)
              else if (erro != null && _itens.isEmpty)
                EstadoErro(
                  mensagem: 'Não foi possível carregar suas movimentações.',
                  semConexao: semConexao,
                  onTentar: _carregar,
                )
              else if (_itens.isEmpty)
                filtrado
                    ? EstadoVazio(
                        mensagem: 'Nada encontrado',
                        porque:
                            'Nenhuma movimentação combina com a busca ou os '
                            'filtros.',
                        acao: 'Limpar filtros',
                        onAcao: _limpar,
                        icone: Icons.search_off,
                      )
                    : EstadoVazio(
                        mensagem: 'Nenhuma movimentação neste mês',
                        porque: 'Registre o que você recebeu ou pagou.',
                        acao: 'Cadastrar receita',
                        onAcao: () => abrirFormReceita(context),
                        icone: Icons.receipt_long_outlined,
                      )
              else ...[
                Secao(
                  children: [
                    for (final m in _itens)
                      LinhaMovimentacao(
                        mov: m,
                        detalhada: true,
                        onTap: () => abrirDetalheMovimentacao(context, m.id),
                        onMenu: (v) => v == 'editar'
                            ? abrirFormMovimentacao(context, m)
                            : _excluir(m),
                      ),
                  ],
                ),
                if (_itens.length < _total)
                  _carregandoMais
                      ? const EstadoCarregando(altura: 64)
                      : TextButton(
                          onPressed: _carregarMais,
                          child: Text(
                            'Carregar mais (${_total - _itens.length})',
                          ),
                        ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
