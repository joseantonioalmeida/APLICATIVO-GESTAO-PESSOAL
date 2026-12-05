import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/linhas.dart';
import '../home/home_screen.dart' show textoComparacao;
import 'grafico_mes.dart';

/// Tela 9 - Financeiro.
class FinanceiroScreen extends StatefulWidget {
  const FinanceiroScreen({super.key});

  @override
  State<FinanceiroScreen> createState() => _FinanceiroScreenState();
}

class _FinanceiroScreenState extends State<FinanceiroScreen> {
  late int _ano;
  late int _mes;
  bool _iniciado = false;
  int? _diaSelecionado;
  AppScope? _escopo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = AppScope.of(context);
    if (_escopo != e) {
      _escopo?.navegacao.removeListener(_aoNavegar);
      _escopo = e;
      e.navegacao.addListener(_aoNavegar);
    }
    if (!_iniciado) {
      _iniciado = true;
      _ano = e.hoje.year;
      _mes = e.hoje.month;
      WidgetsBinding.instance.addPostFrameCallback((_) => _aoNavegar());
    }
  }

  @override
  void dispose() {
    _escopo?.navegacao.removeListener(_aoNavegar);
    super.dispose();
  }

  void _aoNavegar() {
    final e = _escopo;
    if (e == null || !mounted) return;
    final it = e.navegacao.consumir(Aba.financeiro);
    if (it == null) return;
    setState(() {
      if (it.ano != null && it.mes != null) {
        _ano = it.ano!;
        _mes = it.mes!;
        _diaSelecionado = null;
      }
    });
    if (it.abrirMovimentacoes) {
      abrirMovimentacoes(
        context,
        ano: _ano,
        mes: _mes,
        tipo: it.tipoMov,
        categoria: it.categoriaMov,
      );
    }
  }

  void _mudarMes(int delta) {
    final d = DateTime(_ano, _mes + delta);
    setState(() {
      _ano = d.year;
      _mes = d.month;
      _diaSelecionado = null;
    });
  }

  Future<void> _adicionar() => painelAcoes(
    context,
    titulo: 'Adicionar lançamento',
    acoes: [
      Acao('Nova receita', Icons.south_west, () => abrirFormReceita(context)),
      Acao('Nova despesa', Icons.north_east, () => abrirFormDespesa(context)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final repo = escopo.repositorio;
    final chave = '$_ano-$_mes';

    return TelaAba(
      titulo: 'Financeiro',
      acaoPrincipal: BotaoPrimario(
        texto: 'Adicionar lançamento',
        icone: Icons.add,
        onPressed: _adicionar,
      ),
      child: RefreshIndicator(
        onRefresh: () async => escopo.dados.mudou(),
        child: RolagemDeBlocos(
          padding: const EdgeInsets.fromLTRB(
            Espaco.tela,
            Espaco.x4,
            Espaco.tela,
            Espaco.x24,
          ),
          children: [
            BarraPeriodo(
              texto: Fmt.mesAno(_ano, _mes),
              anterior: () => _mudarMes(-1),
              proximo: () => _mudarMes(1),
              dicaAnterior: 'Mês anterior',
              dicaProximo: 'Próximo mês',
            ),
            const SizedBox(height: Espaco.x8),
            BlocoAsync<ResumoFinanceiro>(
              chave: chave,
              limparAoMudarChave: true,
              alturaCarregando: 380,
              mensagemErro: 'Não foi possível carregar seus dados financeiros.',
              carregar: () => repo.resumoMes(_ano, _mes),
              construir: (ctx, r) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Saldo(resumo: r),
                  const SizedBox(height: Espaco.x24),
                  _Grafico(
                    resumo: r,
                    selecionado: _diaSelecionado ?? _diaPadrao(r, escopo.hoje),
                    aoSelecionar: (d) => setState(() => _diaSelecionado = d),
                  ),
                  const SizedBox(height: Espaco.x24),
                  _CategoriasDespesas(resumo: r),
                ],
              ),
            ),
            const SizedBox(height: Espaco.x24),
            TituloSecao(
              'Últimas movimentações',
              acao: 'Ver todas',
              onAcao: () => abrirMovimentacoes(context, ano: _ano, mes: _mes),
            ),
            BlocoAsync<ConsultaMov>(
              chave: chave,
              limparAoMudarChave: true,
              mensagemErro: 'Não foi possível carregar suas movimentações.',
              carregar: () => repo.consultarMovimentacoes(
                FiltroMov(ano: _ano, mes: _mes),
                limite: 5,
              ),
              construir: (ctx, c) => c.itens.isEmpty
                  ? const EstadoVazio(
                      mensagem: 'Nenhuma movimentação neste mês',
                      porque: 'Use "Adicionar lançamento" para registrar.',
                      icone: Icons.receipt_long_outlined,
                    )
                  : Secao(
                      children: [
                        for (final m in c.itens)
                          LinhaMovimentacao(
                            mov: m,
                            detalhada: true,
                            onTap: () =>
                                abrirDetalheMovimentacao(context, m.id),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  int _diaPadrao(ResumoFinanceiro r, DateTime hoje) {
    if (r.ano == hoje.year && r.mes == hoje.month) return hoje.day;
    final comMov = r.dias.where((d) => d.receitas > 0 || d.despesas > 0);
    return comMov.isEmpty ? 1 : comMov.last.dia;
  }
}

/// Valor com sinal de menos legível quando negativo.
String _comSinal(int centavos) =>
    centavos < 0 ? '− ${Fmt.moeda(-centavos)}' : Fmt.moeda(centavos);

class _Saldo extends StatelessWidget {
  const _Saldo({required this.resumo});
  final ResumoFinanceiro resumo;

  @override
  Widget build(BuildContext context) {
    final secundario = Tipo.secundario.copyWith(
      color: context.cores.textoSecundario,
    );
    Widget linha(String titulo, String valor, Comparacao c, bool gasto) =>
        LinhaLista(
          titulo: titulo,
          detalhes: [Text(textoComparacao(c, gasto: gasto), style: secundario)],
          valor: Text(
            valor,
            style: Tipo.corpoForte.copyWith(
              color: gasto ? null : context.cores.sucesso,
            ),
          ),
        );
    return Secao(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Espaco.x12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Saldo acumulado', style: secundario),
              ValorDestaque(
                _comSinal(resumo.saldoAcumulado),
                negativo: resumo.saldoAcumulado < 0,
              ),
              if (resumo.saldoAnterior != 0)
                Text(
                  'Saldo anterior ${_comSinal(resumo.saldoAnterior)}',
                  style: secundario,
                ),
            ],
          ),
        ),
        linha(
          'Receitas',
          '+ ${Fmt.moeda(resumo.receitas)}',
          resumo.compReceitas,
          false,
        ),
        linha(
          'Despesas',
          '− ${Fmt.moeda(resumo.despesas)}',
          resumo.compDespesas,
          true,
        ),
        TextButton(
          onPressed: () => _detalhes(context),
          child: const Text('Ver detalhes do saldo'),
        ),
      ],
    );
  }

  void _detalhes(BuildContext context) {
    abrirFolha<void>(
      context,
      titulo: 'Detalhes do saldo',
      construir: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            Fmt.mesAno(resumo.ano, resumo.mes),
            style: Tipo.secundario.copyWith(color: ctx.cores.textoSecundario),
          ),
          LinhaDado(
            'Saldo dos meses anteriores',
            _comSinal(resumo.saldoAnterior),
          ),
          const Divider(),
          LinhaDado('Total de receitas', Fmt.moeda(resumo.receitas)),
          const Divider(),
          LinhaDado('Total de despesas', '− ${Fmt.moeda(resumo.despesas)}'),
          const Divider(),
          LinhaDado('Saldo acumulado', _comSinal(resumo.saldoAcumulado)),
          const TextoAjuda(
            'Saldo acumulado = saldo dos meses anteriores + receitas − '
            'despesas do mês: o dinheiro de um mês é levado para o seguinte. '
            'Considera apenas recebimentos e pagamentos já registrados, não '
            'os valores previstos em Importâncias.',
          ),
        ],
      ),
    );
  }
}

class _Grafico extends StatelessWidget {
  const _Grafico({
    required this.resumo,
    required this.selecionado,
    required this.aoSelecionar,
  });
  final ResumoFinanceiro resumo;
  final int selecionado;
  final ValueChanged<int> aoSelecionar;

  String _data(int dia) =>
      '${dia.toString().padLeft(2, '0')}/'
      '${resumo.mes.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final dia = resumo.dias[(selecionado - 1).clamp(0, resumo.dias.length - 1)];
    return Secao(
      titulo: 'Resumo do mês',
      divisores: false,
      padding: const EdgeInsets.all(Espaco.x16),
      children: [
        Wrap(
          spacing: Espaco.x16,
          runSpacing: Espaco.x4,
          children: [
            _Legenda('Receitas (1ª barra)', context.cores.sucesso),
            _Legenda('Despesas (2ª barra)', context.cores.erro),
          ],
        ),
        const SizedBox(height: Espaco.x12),
        GraficoMes(
          resumo: resumo,
          selecionado: selecionado,
          aoSelecionar: aoSelecionar,
        ),
        const SizedBox(height: Espaco.x12),
        Text('Dia ${_data(dia.dia)}', style: Tipo.corpoForte),
        Text(
          'Receitas ${Fmt.moeda(dia.receitas)} · '
          'Despesas ${Fmt.moeda(dia.despesas)}',
          style: Tipo.secundario,
        ),
        const SizedBox(height: Espaco.x4),
        TextButton(
          onPressed: () => _valoresEmTexto(context),
          child: const Text('Ver valores por dia'),
        ),
      ],
    );
  }

  void _valoresEmTexto(BuildContext context) {
    abrirFolha<void>(
      context,
      titulo: 'Resumo do mês · ${Fmt.mesAno(resumo.ano, resumo.mes)}',
      construir: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final d in resumo.dias)
            LinhaDado(
              _data(d.dia),
              'Receitas ${Fmt.moeda(d.receitas)} · '
              'Despesas ${Fmt.moeda(d.despesas)}',
              forte: Tipo.secundario,
            ),
        ],
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda(this.texto, this.cor);
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: cor),
      const SizedBox(width: Espaco.x4),
      Flexible(child: Text(texto, style: Tipo.legenda)),
    ],
  );
}

class _CategoriasDespesas extends StatelessWidget {
  const _CategoriasDespesas({required this.resumo});
  final ResumoFinanceiro resumo;

  @override
  Widget build(BuildContext context) {
    final cats = resumo.categorias;
    final maior = cats.isEmpty ? 1 : cats.first.total;

    Widget linha(CategoriaTotal c, {BuildContext? folha}) => LinhaLista(
      titulo: c.categoria,
      valor: Text(Fmt.moeda(c.total), style: Tipo.corpoForte),
      seta: true,
      detalhes: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: Espaco.x4),
            child: LinearProgressIndicator(
              value: resumo.despesas == 0 ? 0 : c.total / maior,
              minHeight: 4,
              backgroundColor: context.cores.linha,
            ),
          ),
        ),
      ],
      onTap: () {
        if (folha != null) Navigator.pop(folha);
        abrirMovimentacoes(
          context,
          ano: resumo.ano,
          mes: resumo.mes,
          tipo: TipoMov.despesa,
          categoria: c.categoria,
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloSecao(
          'Categorias de despesas',
          acao: cats.length > 5 ? 'Ver categorias' : null,
          onAcao: () => abrirFolha<void>(
            context,
            titulo: 'Categorias de despesas',
            construir: (ctx) =>
                Column(children: [for (final c in cats) linha(c, folha: ctx)]),
          ),
        ),
        if (cats.isEmpty)
          const EstadoVazio(
            mensagem: 'Nenhuma despesa neste mês',
            porque: 'As categorias aparecem quando houver despesas.',
            icone: Icons.pie_chart_outline,
          )
        else
          Secao(children: [for (final c in cats.take(5)) linha(c)]),
      ],
    );
  }
}
