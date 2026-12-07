import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:agefin/widgets/vidro.dart';
import 'package:agefin/app.dart';
import 'package:agefin/avisos/avisos_aparelho.dart';
import 'package:agefin/data/repositorio_memoria.dart';
import 'package:agefin/state/app_scope.dart';

/// Segunda-feira, 29/09/2025, 10:00 - a mesma data dos protótipos.
final agoraFixo = DateTime(2025, 9, 29, 10, 0);
DateTime relogioFixo() => agoraFixo;

/// Prepara locale e fontes (o flutter_test não carrega a fonte do sistema:
/// usa a Roboto e os ícones que vêm com o Flutter, como no Android).
Future<void> iniciarLocale() async {
  await initializeDateFormatting('pt_BR');
  final raiz = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final pasta = '$raiz/bin/cache/artifacts/material_fonts';
  Future<void> carregar(String familia, List<String> arquivos) async {
    final fonte = FontLoader(familia);
    for (final nome in arquivos) {
      final arquivo = File('$pasta/$nome');
      if (!arquivo.existsSync()) continue;
      final bytes = arquivo.readAsBytesSync();
      fonte.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await fonte.load();
  }

  await carregar('Roboto', [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]);
  await carregar('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

/// Cria o app com o repositório em memória e relógio fixo.
Future<RepositorioMemoria> abrirApp(
  WidgetTester tester, {
  bool logado = true,
  bool demonstracao = true,
  Size tamanho = const Size(390, 844),
}) async {
  tester.view.physicalSize = tamanho * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // A luz do cartão de saldo se move sem parar; com "reduzir movimento" a
  // tela assenta. O movimento tem teste próprio (visual_test.dart).
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  final repo = RepositorioMemoria(
    relogio: relogioFixo,
    demonstracao: demonstracao,
    aleatorio: Random(7), // código de recuperação previsível nos goldens
  );
  if (logado) await repo.entrar('julio@email.com', 'Senha@123');
  await tester.pumpWidget(
    AgefinApp(
      repositorio: repo,
      relogio: relogioFixo,
      avisosAparelho: AvisosIndisponiveis(),
    ),
  );
  await assentar(tester);
  return repo;
}

/// Avança alguns quadros (sem esperar timers periódicos).
Future<void> assentar(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

BuildContext contexto(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

AppScope escopo(WidgetTester tester) => AppScope.of(contexto(tester));

/// Desmonta a árvore (cancela os timers periódicos das telas).
Future<void> encerrar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
}

/// Nenhum par de botões à vista pode ficar a menos de 8 um do outro.
void esperarBotoesSeparados(WidgetTester t) {
  final botoes = find
      .byWidgetPredicate(
        (w) => w is FilledButton || w is OutlinedButton || w is TextButton,
      )
      .hitTestable();
  final areas = <Rect>[];
  for (var i = 0; i < botoes.evaluate().length; i++) {
    var area = t.getRect(botoes.at(i));
    // Só o que aparece livre: a rolagem esconde o que passa da sua borda, e
    // o conteúdo pode passar por baixo das barras de vidro.
    final rolagem = Scrollable.maybeOf(t.element(botoes.at(i)));
    if (rolagem != null) {
      final barras = MediaQuery.paddingOf(rolagem.context);
      area = area.intersect(
        barras.deflateRect(t.getRect(find.byWidget(rolagem.widget))),
      );
      if (area.width <= 0 || area.height <= 0) continue;
    }
    areas.add(area);
  }
  for (var i = 0; i < areas.length; i++) {
    for (var j = i + 1; j < areas.length; j++) {
      final a = areas[i], b = areas[j];
      // Distância em cada eixo (negativa quando se sobrepõem nele).
      final x = max(a.left, b.left) - min(a.right, b.right);
      final y = max(a.top, b.top) - min(a.bottom, b.bottom);
      expect(max(x, y), greaterThanOrEqualTo(8), reason: 'colados: $a e $b');
    }
  }
}

/// Áreas dos vidros que estão de fato translúcidos na tela.
List<Rect> vidrosAtivos(WidgetTester t) {
  final filtros = find.descendant(
    of: find.byType(Vidro),
    matching: find.byWidgetPredicate((w) => w is BackdropFilter && w.enabled),
  );
  return [
    for (var i = 0; i < filtros.evaluate().length; i++)
      t.getRect(filtros.at(i)),
  ];
}

/// As duas regras do vidro: nunca um sobre o outro e nunca em conteúdo.
void esperarVidroNasRegras(WidgetTester t) {
  final areas = vidrosAtivos(t);
  for (var i = 0; i < areas.length; i++) {
    for (var j = i + 1; j < areas.length; j++) {
      final comum = areas[i].intersect(areas[j]);
      expect(
        comum.width > 0.5 && comum.height > 0.5,
        isFalse,
        reason: 'vidro sobre vidro: ${areas[i]} e ${areas[j]}',
      );
    }
  }
  // Conteúdo é o que rola. A lista do próprio menu "⋮" não conta.
  for (final vidro in find.byType(Vidro).evaluate()) {
    if (vidro.findAncestorWidgetOfExactType<PopupMenuButton<String>>() !=
        null) {
      continue;
    }
    final rolagem = Scrollable.maybeOf(vidro);
    final menu = ModalRoute.of(vidro) is PopupRoute;
    expect(rolagem == null || menu, isTrue, reason: 'vidro em conteúdo');
  }
}
