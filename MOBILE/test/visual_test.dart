// Cartão de saldo (luz em movimento e botão do olho), resumo do dia que abre
// e microfone novo.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/data/preferencia_valores.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

/// Pixels do cartão de saldo no quadro atual.
Future<List<int>> _foto(WidgetTester t) async {
  final alvo = t.renderObject<RenderRepaintBoundary>(
    find
        .descendant(
          of: find.byType(CartaoLuz),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  return (await t.runAsync(() async {
    final imagem = await alvo.toImage();
    final dados = await imagem.toByteData(format: ui.ImageByteFormat.rawRgba);
    imagem.dispose();
    return dados!.buffer.asUint8List().toList();
  }))!;
}

void main() {
  setUpAll(iniciarLocale);

  testWidgets('a luz do saldo se move', (t) async {
    await abrirApp(t);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    final antes = await _foto(t);
    await t.pump(const Duration(seconds: 2));
    expect(await _foto(t), isNot(antes));
    await encerrar(t);
  });

  testWidgets('com "reduzir movimento" a luz fica parada', (t) async {
    await abrirApp(t);
    final antes = await _foto(t);
    await t.pump(const Duration(seconds: 3));
    expect(await _foto(t), antes);
    // Sem animação pendente em lugar nenhum do Início.
    expect(t.binding.hasScheduledFrame, isFalse);
    await encerrar(t);
  });

  testWidgets('fora do Início a luz não gasta bateria', (t) async {
    await abrirApp(t);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    escopo(t).navegacao.irPara(Aba.importancias);
    await assentar(t);
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
    await encerrar(t);
  });

  testWidgets('o olho oculta e mostra os valores do Início', (t) async {
    await abrirApp(t);
    expect(find.text('R\$ 2.269,26'), findsOneWidget);

    await t.tap(find.byTooltip('Ocultar valores'));
    await assentar(t);
    expect(find.text('R\$ 2.269,26'), findsNothing);
    expect(
      find.textContaining(RegExp(r'R\$ \d'), skipOffstage: false),
      findsNothing,
      reason: 'nenhum valor pode sobrar no Início',
    );

    await t.tap(find.byTooltip('Mostrar valores'));
    await assentar(t);
    expect(find.text('R\$ 2.269,26'), findsOneWidget);
    await encerrar(t);
  });

  test('a escolha de ocultar é guardada', () {
    final salvos = <bool>[];
    final controle = ControleValores(guardar: (v) async => salvos.add(v));
    controle
      ..alternar()
      ..alternar();
    expect(salvos, [true, false]);
  });

  testWidgets('o resumo financeiro do dia abre e fecha', (t) async {
    await abrirApp(t);
    expect(find.text('Receitas de hoje'), findsNothing);
    final titulo = find.text('Resumo financeiro do dia');
    await t.ensureVisible(titulo);
    await assentar(t);
    await t.tap(titulo);
    await assentar(t);
    expect(find.text('Receitas de hoje'), findsOneWidget);
    expect(find.text('Saldo do dia'), findsOneWidget);
    await t.tap(titulo);
    await assentar(t);
    expect(find.text('Receitas de hoje'), findsNothing);
    await encerrar(t);
  });

  testWidgets('o microfone usa o ícone de traço', (t) async {
    await abrirApp(t);
    expect(
      find.descendant(
        of: find.byType(AcoesRapidas),
        matching: find.byType(IconeMicrofone),
      ),
      findsOneWidget,
    );
    await encerrar(t);
  });

  testWidgets('o Início tem as ações rápidas, na ordem', (t) async {
    await abrirApp(t, tamanho: const Size(390, 844));
    var anterior = -1.0;
    for (final nome in [
      'Assistente',
      'Nova\natividade',
      'Nova\nimportância',
      'Nova\nreceita',
      'Nova\ndespesa',
    ]) {
      final alvo = find.descendant(
        of: find.byType(AcoesRapidas),
        matching: find.text(nome),
      );
      expect(alvo, findsOneWidget, reason: nome);
      final centro = t.getCenter(alvo);
      expect(centro.dx, greaterThan(anterior), reason: nome);
      // Todas à vista, sem rolar.
      expect(centro.dx, lessThan(390), reason: nome);
      anterior = centro.dx;
    }
    await t.tap(find.text('Nova\nreceita'));
    await assentar(t);
    expect(find.text('Salvar receita'), findsOneWidget);
    await encerrar(t);
  });
}
