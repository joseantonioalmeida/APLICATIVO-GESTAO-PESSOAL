import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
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
