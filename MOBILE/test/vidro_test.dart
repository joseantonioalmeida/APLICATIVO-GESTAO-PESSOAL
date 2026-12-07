// Barras de vidro: o conteúdo não fica preso embaixo delas, o que está por
// trás de um menu vira sólido e nada é desenhado sob os botões do Android.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/models/modelos.dart';
import 'package:agefin/shell/rotas.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

const _tela = Size(390, 844);

/// Rola a tela visível até o fim.
Future<void> _ateOFim(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.drag(
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, -600),
    );
    await assentar(t);
  }
}

/// Topo da barra de navegação, que flutua sobre o conteúdo.
double _topoDoMenu(WidgetTester t) =>
    t.getRect(find.byKey(BarraNavegacao.chaveDaCapsula)).top;

/// Aparelho com a barra do sistema de [altura]; [gestos] reserva as laterais.
void _barraDoSistema(
  WidgetTester t, {
  required double altura,
  required bool gestos,
}) {
  final fisico = FakeViewPadding(bottom: altura * 2);
  t.view.padding = fisico;
  t.view.viewPadding = fisico;
  t.view.systemGestureInsets = gestos
      ? FakeViewPadding(left: 60, right: 60, bottom: altura * 2)
      : FakeViewPadding(bottom: altura * 2);
  addTearDown(t.view.resetPadding);
  addTearDown(t.view.resetViewPadding);
  addTearDown(t.view.resetSystemGestureInsets);
}

void main() {
  setUpAll(iniciarLocale);

  testWidgets('o último item de cada aba passa acima das barras', (t) async {
    await abrirApp(t, tamanho: _tela);
    for (final aba in [Aba.inicio, Aba.atividades, Aba.importancias]) {
      escopo(t).navegacao.irPara(aba);
      await assentar(t);
      await _ateOFim(t);
      final ultimo = t.getRect(find.byType(LinhaLista).hitTestable().last);
      expect(ultimo.bottom, lessThanOrEqualTo(_topoDoMenu(t)), reason: '$aba');
    }
    escopo(t).navegacao.irPara(Aba.financeiro);
    await assentar(t);
    await _ateOFim(t);
    expect(
      t.getRect(find.byType(Bloco).hitTestable().last).bottom,
      lessThanOrEqualTo(_topoDoMenu(t)),
    );
    await encerrar(t);
  });

  testWidgets('nos cadastros o último campo passa acima do rodapé', (t) async {
    await abrirApp(t, tamanho: const Size(360, 640));
    abrirFormImportancia(contexto(t));
    await assentar(t);
    await _ateOFim(t);
    expect(
      t.getRect(find.text('Mais detalhes')).bottom,
      lessThan(t.getRect(find.text('Salvar importância')).top),
    );
    await encerrar(t);
  });

  testWidgets('com um menu aberto, os vidros de trás ficam sólidos', (t) async {
    await abrirApp(t, tamanho: _tela);
    // A cápsula das abas e o "+".
    expect(vidrosAtivos(t), hasLength(2));
    await t.tap(find.byTooltip(rotuloAdicionar));
    await assentar(t);
    // Só o painel é vidro.
    expect(vidrosAtivos(t), hasLength(1));
    await encerrar(t);
  });

  testWidgets('aviso sobre um painel: só o aviso fica de vidro', (t) async {
    await abrirApp(t, tamanho: _tela);
    final c = await escopo(t).repositorio
        .consultarMovimentacoes(const FiltroMov(ano: 2025, mes: 9));
    abrirDetalheMovimentacao(contexto(t), c.itens[1].id);
    await assentar(t);
    expect(find.byType(CorpoDoPainel), findsOneWidget);
    expect(vidrosAtivos(t), hasLength(1));
    confirmarExclusaoMovimentacao(contexto(t), c.itens[1]);
    await assentar(t);
    expect(find.byType(AvisoDeVidro), findsOneWidget);
    expect(vidrosAtivos(t), hasLength(1));
    // Dentro do vidro, nada de outro vidro.
    esperarVidroNasRegras(t);
    await encerrar(t);
  });

  testWidgets('painéis e avisos são de vidro', (t) async {
    await abrirApp(t, tamanho: _tela);
    final repo = escopo(t).repositorio;
    final atividades = await repo.consultarAtividades(
      FiltroAtividades(data: escopo(t).hoje),
    );
    final importancia = (await repo.proximasImportancias()).first;
    final lancamento = (await repo.consultarMovimentacoes(
      const FiltroMov(ano: 2025, mes: 9),
    )).itens[1];
    final casos = <String, Future<void> Function()>{
      'adicionar': () => t.tap(find.byTooltip(rotuloAdicionar)),
      'filtros': () async {
        escopo(t).navegacao.irPara(Aba.atividades);
        await assentar(t);
        await t.tap(find.text('Filtros'));
      },
      'assistente': () async {
        await t.tap(find.byTooltip(rotuloAdicionar));
        await assentar(t);
        await t.tap(find.text('Falar com a assistente').last);
      },
      'detalhe da atividade': () async {
        abrirDetalheAtividade(contexto(t), atividades.itens.first.id);
      },
      'detalhe da importância': () async {
        abrirDetalheImportancia(contexto(t), importancia.id);
      },
      'detalhe do lançamento': () async {
        abrirDetalheMovimentacao(contexto(t), lancamento.id);
      },
      'excluir lançamento': () async {
        confirmarExclusaoMovimentacao(contexto(t), lancamento);
      },
      'descartar cadastro': () async {
        confirmarDescarte(contexto(t), 'Descartar?');
      },
    };
    for (final MapEntry(key: nome, value: abrir) in casos.entries) {
      await abrir();
      await assentar(t);
      expect(
        find.byType(PlacaDeVidro).hitTestable(),
        findsOneWidget,
        reason: nome,
      );
      expect(vidrosAtivos(t), hasLength(1), reason: nome);
      Navigator.of(contexto(t)).popUntil((r) => r.isFirst);
      await assentar(t);
    }
    await encerrar(t);
  });

  // Filtros e o resumo por dia abrem baixos e crescem ao serem puxados.
  for (final (nome, abrir, aoTopo)
      in <(String, Future<void> Function(WidgetTester), bool)>[
        (
          'filtros de atividades',
          (t) async {
            escopo(t).navegacao.irPara(Aba.atividades);
            await assentar(t);
            await t.tap(find.text('Filtros'));
            await assentar(t);
          },
          false,
        ),
        (
          'resumo do mês por dia',
          (t) async {
            escopo(t).navegacao.irPara(Aba.financeiro);
            await assentar(t);
            t
                .widget<TextButton>(
                  find.widgetWithText(TextButton, 'Ver valores por dia'),
                )
                .onPressed!();
            await assentar(t);
          },
          true,
        ),
      ]) {
    testWidgets('$nome: abre baixo, cresce ao puxar e volta', (t) async {
      await abrirApp(t, tamanho: const Size(384, 832));
      await abrir(t);
      Rect placa() => t.getRect(find.byType(PlacaDeVidro));
      final baixo = placa().height;
      expect(baixo, moreOrLessEquals(alturaDoPainelBaixo, epsilon: 1));
      // Puxando pela alça.
      Offset alca() => placa().topCenter + const Offset(0, 14);
      await t.dragFrom(alca(), const Offset(0, -500));
      await assentar(t);
      final alto = placa().height;
      expect(alto, greaterThan(baixo + 200));
      if (aoTopo) expect(placa().top, lessThanOrEqualTo(10));
      // E de volta.
      await t.dragFrom(alca(), Offset(0, alto - baixo));
      await assentar(t);
      expect(placa().height, moreOrLessEquals(baixo, epsilon: 1));
      // Rolando o conteúdo também cresce.
      await t.dragFrom(placa().center, const Offset(0, -400));
      await assentar(t);
      expect(placa().height, greaterThan(baixo + 200));
      expect(t.takeException(), isNull);
      // Puxando bem para baixo, fecha.
      await t.dragFrom(alca(), const Offset(0, 700));
      await assentar(t);
      expect(find.byType(PlacaDeVidro), findsNothing);
      await encerrar(t);
    });
  }

  testWidgets('painel que já é baixo não ganha espaço vazio', (t) async {
    await abrirApp(t, tamanho: const Size(384, 832));
    abrirMovimentacoes(contexto(t), ano: 2025, mes: 9);
    await assentar(t);
    await t.tap(find.text('Filtros'));
    await assentar(t);
    final antes = t.getRect(find.byType(PlacaDeVidro));
    expect(antes.height, lessThanOrEqualTo(alturaDoPainelBaixo + 1));
    await t.dragFrom(
      antes.topCenter + const Offset(0, 14),
      const Offset(0, -400),
    );
    await assentar(t);
    expect(t.getRect(find.byType(PlacaDeVidro)).height, antes.height);
    // O botão de aplicar está à vista sem rolar.
    expect(find.text('Mostrar movimentações').hitTestable(), findsOneWidget);
    await encerrar(t);
  });

  testWidgets('os únicos botões soltos são os do menu de baixo', (t) async {
    await abrirApp(t, tamanho: _tela);
    for (final aba in Aba.values) {
      escopo(t).navegacao.irPara(aba);
      await assentar(t);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(vidrosAtivos(t), hasLength(2), reason: '$aba');
      // Nada de botões na barra do topo.
      if (aba != Aba.inicio) {
        expect(
          find.descendant(
            of: find.byType(AppBar).hitTestable(),
            matching: find.byType(IconButton),
          ),
          findsNothing,
          reason: '$aba',
        );
      }
    }
    // As ações rápidas são conteúdo: rolam junto com a tela.
    escopo(t).navegacao.irPara(Aba.inicio);
    await assentar(t);
    final antes = t.getRect(find.byType(AcoesRapidas)).top;
    await t.drag(
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, -100),
    );
    await assentar(t);
    expect(t.getRect(find.byType(AcoesRapidas)).top, lessThan(antes));
    await encerrar(t);
  });

  testWidgets('3 botões do Android: nada é desenhado por baixo', (t) async {
    _barraDoSistema(t, altura: 48, gestos: false);
    await abrirApp(t, tamanho: _tela);
    final limite = _tela.height - 48;
    expect(
      t.getRect(find.byType(BarraNavegacao)).bottom,
      lessThanOrEqualTo(limite),
    );
    // Telas, painéis e cadastros terminam no mesmo limite.
    expect(t.getRect(find.byType(Navigator).first).bottom, limite);
    await t.tap(find.byTooltip(rotuloAdicionar));
    await assentar(t);
    expect(
      t.getRect(find.byType(BottomSheet)).bottom,
      lessThanOrEqualTo(limite),
    );
    await encerrar(t);
  });

  testWidgets('3 botões com o teclado aberto: sem folga sobrando', (t) async {
    _barraDoSistema(t, altura: 48, gestos: false);
    await abrirApp(t, tamanho: _tela);
    abrirFormAtividade(contexto(t));
    await assentar(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
    addTearDown(t.view.resetViewInsets);
    await assentar(t);
    final cancelar = t.getRect(find.widgetWithText(TextButton, 'Cancelar'));
    expect(cancelar.bottom, closeTo(_tela.height - 300, 1));
    await encerrar(t);
  });

  testWidgets('navegação por gestos: o app vai até a borda', (t) async {
    _barraDoSistema(t, altura: 24, gestos: true);
    await abrirApp(t, tamanho: _tela);
    expect(t.getRect(find.byType(Navigator).first).bottom, _tela.height);
    // A barra flutua acima da alça do sistema.
    final barra = t.getRect(find.byKey(BarraNavegacao.chaveDaCapsula));
    expect(barra.bottom, _tela.height - 24);
    await encerrar(t);
  });
}
