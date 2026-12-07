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

/// Tela 5 - Atividades (lista de tarefas).
class AtividadesScreen extends StatefulWidget {
  const AtividadesScreen({super.key});

  @override
  State<AtividadesScreen> createState() => _AtividadesScreenState();
}

class _AtividadesScreenState extends State<AtividadesScreen> {
  static const _tamanhoPagina = 10;

  late FiltroAtividades _filtro;
  bool _iniciado = false;
  bool _seguindoHoje = true;

  final _busca = TextEditingController();
  Timer? _debounce;
  Timer? _relogio;

  List<Atividade> _itens = [];
  ConsultaAtividades? _consulta;
  PendenciasAnteriores _pendencias = const PendenciasAnteriores(quantidade: 0);
  bool _carregando = true;
  bool _carregandoMais = false;
  Object? _erro;
  int _geracao = 0;
  final _processando = <String>{};

  AppScope? _escopo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = AppScope.of(context);
    if (_escopo != e) {
      _escopo?.navegacao.removeListener(_aoNavegar);
      _escopo?.dados.removeListener(_aoMudarDados);
      _escopo = e;
      e.navegacao.addListener(_aoNavegar);
      e.dados.addListener(_aoMudarDados);
    }
    if (!_iniciado) {
      _iniciado = true;
      _filtro = FiltroAtividades(data: e.hoje);
      _relogio = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _verificarDia(),
      );
      _aoNavegar();
      _carregar();
    }
  }

  @override
  void dispose() {
    _escopo?.navegacao.removeListener(_aoNavegar);
    _escopo?.dados.removeListener(_aoMudarDados);
    _debounce?.cancel();
    _relogio?.cancel();
    _busca.dispose();
    super.dispose();
  }

  void _aoMudarDados() => _carregar(preservar: true);

  void _aoNavegar() {
    final e = _escopo;
    if (e == null) return;
    final it = e.navegacao.consumir(Aba.atividades);
    if (it == null) return;
    setState(() {
      var f = _filtro;
      if (it.limparFiltros) {
        f = f.limpo();
        _busca.clear();
      }
      if (it.situacao != null) f = f.copiar(situacao: it.situacao);
      if (it.data != null) {
        f = f.copiar(data: Fmt.somenteData(it.data!));
        _seguindoHoje = Fmt.mesmoDia(it.data!, e.hoje);
      }
      _filtro = f;
    });
    _carregar();
  }

  void _verificarDia() {
    final e = _escopo;
    if (e == null || !mounted) return;
    if (_seguindoHoje && !Fmt.mesmoDia(_filtro.data, e.hoje)) {
      setState(() => _filtro = _filtro.copiar(data: e.hoje));
      _carregar();
    }
  }

  Future<void> _carregar({bool preservar = false}) async {
    final e = _escopo;
    if (e == null) return;
    final g = ++_geracao;
    final quantidade = preservar ? _itens.length : 0;
    setState(() {
      _carregando = !preservar || _consulta == null;
      _erro = null;
    });
    try {
      final c = await e.repositorio.consultarAtividades(
        _filtro,
        limite: quantidade > _tamanhoPagina ? quantidade : _tamanhoPagina,
      );
      final p = await e.repositorio.pendenciasAnteriores();
      if (!mounted || g != _geracao) return;
      setState(() {
        _consulta = c;
        _itens = c.itens;
        _pendencias = p;
        _carregando = false;
      });
    } catch (er) {
      if (!mounted || g != _geracao) return;
      setState(() {
        _erro = er;
        _carregando = false;
        // Só uma atualização do mesmo filtro mantém a lista na tela.
        if (!preservar) {
          _consulta = null;
          _itens = [];
        }
      });
    }
  }

  Future<void> _carregarMais() async {
    final e = _escopo;
    if (e == null || _carregandoMais || _consulta == null) return;
    setState(() => _carregandoMais = true);
    try {
      final c = await e.repositorio.consultarAtividades(
        _filtro,
        deslocamento: _itens.length,
        limite: _tamanhoPagina,
      );
      if (!mounted) return;
      final ids = _itens.map((a) => a.id).toSet();
      setState(() {
        _itens = [..._itens, ...c.itens.where((a) => !ids.contains(a.id))];
        _consulta = ConsultaAtividades(
          itens: _itens,
          total: c.total,
          concluidas: c.concluidas,
          pendentes: c.pendentes,
          minutos: c.minutos,
        );
      });
    } catch (_) {
      if (mounted) {
        mostrarMensagem(
          context,
          'Não foi possível carregar mais atividades',
          erro: true,
        );
      }
    } finally {
      if (mounted) setState(() => _carregandoMais = false);
    }
  }

  void _mudar(FiltroAtividades f, {bool? seguirHoje}) {
    setState(() {
      _filtro = f;
      if (seguirHoje != null) _seguindoHoje = seguirHoje;
    });
    _carregar();
  }

  void _irParaData(DateTime d) {
    final dia = Fmt.somenteData(d);
    _mudar(_filtro.copiar(data: dia), seguirHoje: false);
  }

  Future<void> _escolherData() async {
    final r = await showDatePicker(
      context: context,
      initialDate: _filtro.data,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('pt', 'BR'),
    );
    if (r != null) _irParaData(r);
  }

  Future<void> _alternar(Atividade a) async {
    if (_processando.contains(a.id)) return;
    final e = _escopo!;
    setState(() => _processando.add(a.id));
    try {
      await e.repositorio.alterarConclusaoAtividade(a.id, !a.concluida);
      e.dados.mudou();
      if (mounted) {
        mostrarMensagem(
          context,
          a.concluida ? 'Atividade reaberta' : 'Atividade concluída',
        );
      }
    } on ErroApp catch (er) {
      if (mounted) mostrarMensagem(context, er.mensagem, erro: true);
    } catch (_) {
      if (mounted) {
        mostrarMensagem(
          context,
          'Não foi possível confirmar a alteração. Verifique e tente novamente',
          erro: true,
        );
      }
    } finally {
      if (mounted) setState(() => _processando.remove(a.id));
    }
  }

  Future<void> _excluir(Atividade a) async {
    final escopo = await confirmarExclusaoAtividade(context, a);
    if (escopo == null || !mounted) return;
    final e = _escopo!;
    try {
      await e.repositorio.excluirAtividade(a.id, escopo);
      e.dados.mudou();
      if (mounted) mostrarMensagem(context, 'Atividade excluída');
    } on ErroApp catch (er) {
      if (mounted) mostrarMensagem(context, er.mensagem, erro: true);
    }
  }

  Future<void> _filtrar() async {
    final f = _filtro;
    final r = await abrirFiltros<FiltroAtividades>(
      context,
      inicial: f,
      limpo: FiltroAtividades(data: f.data, busca: f.busca),
      textoAplicar: 'Mostrar atividades',
      construir: (ctx, v, mudar) => [
        GrupoFiltro(
          'Situação',
          child: Segmentado<SituacaoFiltro>(
            opcoes: SituacaoFiltro.values,
            valor: v.situacao,
            rotuloDe: (o) => o.rotulo,
            aoMudar: (o) => mudar(v.copiar(situacao: o)),
          ),
        ),
        GrupoFiltro(
          'Prioridade',
          child: Segmentado<Prioridade?>(
            opcoes: const [null, ...Prioridade.values],
            valor: v.prioridade,
            rotuloDe: (o) => o?.rotulo ?? 'Todas',
            aoMudar: (o) => mudar(v.copiar(prioridade: o)),
          ),
        ),
        GrupoFiltro(
          'Categoria',
          child: CampoSelecao<String>(
            titulo: 'Categoria',
            valor: v.categoria ?? 'Todas',
            opcoes: const ['Todas', ...Categorias.atividades],
            rotuloDe: (c) => c,
            aoEscolher: (c) =>
                mudar(v.copiar(categoria: c == 'Todas' ? null : c)),
          ),
        ),
        GrupoFiltro(
          'Ordenar por',
          child: Segmentado<OrdemAtividade>(
            opcoes: OrdemAtividade.values,
            valor: v.ordem,
            rotuloDe: (o) => o.rotulo,
            aoMudar: (o) => mudar(v.copiar(ordem: o)),
          ),
        ),
      ],
    );
    if (r != null && mounted) _mudar(r);
  }

  void _limparFiltros() {
    _busca.clear();
    _mudar(_filtro.limpo());
  }

  List<FiltroAtivo> _filtrosAtivos() {
    final f = _filtro;
    return [
      if (f.situacao != SituacaoFiltro.todas)
        FiltroAtivo(
          f.situacao.rotulo,
          () => _mudar(_filtro.copiar(situacao: SituacaoFiltro.todas)),
        ),
      if (f.prioridade != null)
        FiltroAtivo(
          'Prioridade ${f.prioridade!.rotulo.toLowerCase()}',
          () => _mudar(_filtro.copiar(prioridade: null)),
        ),
      if (f.categoria != null)
        FiltroAtivo(
          f.categoria!,
          () => _mudar(_filtro.copiar(categoria: null)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final f = _filtro;
    escopo.navegacao.diaDasAtividades = f.data;
    final c = _consulta;
    final ehHoje = Fmt.mesmoDia(f.data, escopo.hoje);
    final ativos = _filtrosAtivos();
    final semConexao =
        _erro is ErroApp && (_erro! as ErroApp).mensagem == mensagemSemConexao;

    return TelaAba(
      titulo: 'Atividades',
      child: PuxarParaAtualizar(
        onRefresh: () => _carregar(preservar: true),
        child: Builder(
          builder: (ctx) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: comBarras(
              ctx,
              const EdgeInsets.fromLTRB(
                Espaco.tela,
                Espaco.x4,
                Espaco.tela,
                Espaco.x24,
              ),
            ),
            children: [
              BarraPeriodo(
                texto: ehHoje
                    ? 'Hoje, ${Fmt.dataExtensa(f.data)}'
                    : '${Fmt.diaSemana(f.data)}, ${Fmt.dataExtensa(f.data)}',
                anterior: () => _irParaData(
                  DateTime(f.data.year, f.data.month, f.data.day - 1),
                ),
                proximo: () => _irParaData(
                  DateTime(f.data.year, f.data.month, f.data.day + 1),
                ),
                escolher: _escolherData,
                dicaAnterior: 'Dia anterior',
                dicaProximo: 'Próximo dia',
                dicaEscolher: 'Escolher data',
              ),
              if (!ehHoje)
                Center(
                  child: TextButton(
                    onPressed: () => _mudar(
                      _filtro.copiar(data: escopo.hoje),
                      seguirHoje: true,
                    ),
                    child: const Text('Voltar para hoje'),
                  ),
                ),
              const SizedBox(height: Espaco.x8),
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
                      if (mounted) _mudar(_filtro.copiar(busca: t));
                    });
                  },
                ),
                botao: BotaoFiltros(ativos: ativos.length, onTap: _filtrar),
              ),
              ResumoFiltros(filtros: ativos),
              const SizedBox(height: Espaco.x12),
              if (c != null && c.total > 0)
                Padding(
                  padding: const EdgeInsets.only(
                    left: Espaco.x4,
                    bottom: Espaco.x12,
                  ),
                  child: Text(
                    '${c.concluidas} de ${c.total} '
                    '${c.total == 1 ? 'concluída' : 'concluídas'} · '
                    '${Fmt.duracaoCompacta(c.minutos)} planejadas',
                    style: Tipo.corpoForte,
                  ),
                ),
              if (_pendencias.quantidade > 0) ...[
                Bloco(
                  padding: const EdgeInsets.symmetric(horizontal: Espaco.x16),
                  child: LinhaLista(
                    titulo: _pendencias.quantidade == 1
                        ? '1 pendência de dias anteriores'
                        : '${_pendencias.quantidade} pendências de dias '
                              'anteriores',
                    detalhes: const [Situacao('Ver pendências', Tom.atencao)],
                    seta: true,
                    onTap: () {
                      _busca.clear();
                      _mudar(
                        FiltroAtividades(
                          data: _pendencias.maisAntiga!,
                          situacao: SituacaoFiltro.pendentes,
                          ordem: f.ordem,
                        ),
                        seguirHoje: false,
                      );
                    },
                  ),
                ),
                const SizedBox(height: Espaco.x12),
              ],
              if (_erro != null && c != null)
                AvisoDesatualizado(
                  semConexao: semConexao,
                  onTentar: () => _carregar(preservar: true),
                ),
              if (_carregando)
                const EstadoCarregando(altura: 160)
              else if (_erro != null && c == null)
                EstadoErro(
                  mensagem: 'Não foi possível carregar suas atividades.',
                  semConexao: semConexao,
                  onTentar: _carregar,
                )
              else if (c != null && c.total == 0)
                f.filtrado
                    ? EstadoVazio(
                        mensagem: 'Nada encontrado',
                        porque:
                            'Nenhuma atividade combina com a busca ou os '
                            'filtros.',
                        acao: 'Limpar filtros',
                        onAcao: _limparFiltros,
                        icone: Icons.search_off,
                      )
                    : const EstadoVazio(
                        mensagem: 'Nenhuma atividade nesta data',
                        porque: 'Toque em + para planejar o dia.',
                        icone: Icons.event_available_outlined,
                      )
              else if (c != null) ...[
                Secao(children: [for (final a in _itens) _item(context, a)]),
                if (c.temMais)
                  _carregandoMais
                      ? const EstadoCarregando(altura: 64)
                      : TextButton(
                          onPressed: _carregarMais,
                          child: Text(
                            'Carregar mais atividades '
                            '(${c.total - _itens.length})',
                          ),
                        ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, Atividade a) {
    final secundario = Tipo.secundario.copyWith(
      color: context.cores.textoSecundario,
    );
    return LinhaLista(
      titulo: a.nome,
      inicio: ControleConclusao(
        concluida: a.concluida,
        ocupado: _processando.contains(a.id),
        onTap: () => _alternar(a),
      ),
      detalhes: [
        Text(
          a.descricao.isEmpty ? a.categoria : '${a.categoria} · ${a.previa}',
          style: secundario,
        ),
        Text(
          '${Fmt.hora(a.inicio)}–${Fmt.hora(a.fim)} · '
          'Prioridade ${a.prioridade.rotulo.toLowerCase()}',
          style: secundario,
        ),
        Situacao(
          a.concluida ? 'Concluída' : 'Pendente',
          a.concluida ? Tom.sucesso : Tom.atencao,
        ),
        if (a.periodicidade != Periodicidade.nenhuma)
          Text(a.periodicidade.textoRepete, style: secundario),
      ],
      onTap: () => abrirDetalheAtividade(context, a.id),
      fim: MenuDeOpcoes(
        dica: 'Mais opções de ${a.nome}',
        onSelected: (v) => v == 'editar'
            ? abrirFormAtividade(context, editar: a)
            : _excluir(a),
        opcoes: const [
          ('editar', 'Editar atividade'),
          ('excluir', 'Excluir atividade'),
        ],
      ),
    );
  }
}
