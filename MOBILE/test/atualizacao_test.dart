// Aviso de atualização do APK (passo 5): comparação de versões, download
// seguro e o diálogo exibido ao abrir o app.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:agefin/atualizacao/atualizacao.dart';
import 'package:agefin/atualizacao/aviso_atualizacao.dart';
import 'package:agefin/app.dart';
import 'package:agefin/avisos/avisos_aparelho.dart';
import 'package:agefin/core/theme.dart';
import 'package:agefin/data/repositorio_memoria.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

const _v2 = VersaoApp(
  codigo: 2,
  nome: '0.2.0',
  apkUrl: 'https://exemplo.com/Agefin-0.2.0.apk',
  novidades: 'Aviso de atualização',
);

class _RepoComVersao extends RepositorioMemoria {
  _RepoComVersao(this.versao);
  final VersaoApp? versao;

  @override
  Future<VersaoApp?> versaoMaisRecente() async => versao;
}

class _AparelhoFalso implements AtualizadorAparelho {
  _AparelhoFalso(
    this.instalada, [
    this.resultado = ResultadoInstalacao.iniciada,
  ]);
  final int? instalada;
  final ResultadoInstalacao resultado;

  @override
  Future<int?> versaoInstalada() async => instalada;

  @override
  Future<String> pastaDownload() async => Directory.systemTemp.path;

  @override
  Future<ResultadoInstalacao> instalar(String caminhoApk) async => resultado;
}

Future<ControleAtualizacao> _abrir(
  WidgetTester t, {
  required VersaoApp? publicada,
  required int? instalada,
  BaixarApk? baixar,
}) async {
  final controle = ControleAtualizacao(
    repositorio: _RepoComVersao(publicada),
    aparelho: _AparelhoFalso(instalada),
    baixar: baixar,
  );
  addTearDown(controle.dispose);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTema.claro(),
      builder: (_, child) =>
          CamadaAtualizacao(controle: controle, child: child!),
      home: const Scaffold(body: Text('tela do app')),
    ),
  );
  await controle.verificar();
  await t.pumpAndSettle();
  return controle;
}

void main() {
  group('haAtualizacao', () {
    test('só quando o publicado é maior que o instalado', () {
      expect(haAtualizacao(_v2, 1), isTrue);
      expect(haAtualizacao(_v2, 2), isFalse);
      expect(haAtualizacao(_v2, 3), isFalse);
      expect(haAtualizacao(null, 1), isFalse);
      // Plataforma sem atualização (web, iOS): nunca avisa.
      expect(haAtualizacao(_v2, null), isFalse);
    });
  });

  group('baixarApk', () {
    late Directory pasta;
    setUp(() => pasta = Directory.systemTemp.createTempSync('apk'));
    tearDown(() => pasta.deleteSync(recursive: true));

    MockClient servidor(List<List<int>> blocos, {int? tamanho, int st = 200}) {
      return MockClient.streaming((_, _) async {
        return http.StreamedResponse(
          Stream.fromIterable(blocos),
          st,
          contentLength: tamanho,
        );
      });
    }

    test('grava o arquivo e informa o progresso', () async {
      final progresso = <double?>[];
      final arquivo = await baixarApk(
        'https://exemplo.com/a.apk',
        '${pasta.path}/a.apk',
        aoProgredir: progresso.add,
        cliente: servidor([
          [1, 2],
          [3, 4],
        ], tamanho: 4),
      );
      expect(await arquivo.readAsBytes(), [1, 2, 3, 4]);
      expect(progresso, [0.5, 1.0]);
      expect(File('${pasta.path}/a.apk.parcial').existsSync(), isFalse);
    });

    test('download incompleto não deixa arquivo para instalar', () async {
      await expectLater(
        baixarApk(
          'https://exemplo.com/a.apk',
          '${pasta.path}/a.apk',
          cliente: servidor([
            [1, 2],
          ], tamanho: 10),
        ),
        throwsA(isA<HttpException>()),
      );
      expect(pasta.listSync(), isEmpty);
    });

    test('erro do servidor não grava nada', () async {
      await expectLater(
        baixarApk(
          'https://exemplo.com/a.apk',
          '${pasta.path}/a.apk',
          cliente: servidor([], st: 404),
        ),
        throwsA(isA<HttpException>()),
      );
      expect(pasta.listSync(), isEmpty);
    });
  });

  group('aviso ao abrir', () {
    testWidgets('versão nova: oferece atualizar', (t) async {
      await _abrir(t, publicada: _v2, instalada: 1);
      expect(find.text('Nova versão disponível'), findsOneWidget);
      expect(
        find.text('A versão 0.2.0 da Agefin está disponível.'),
        findsOneWidget,
      );
      expect(find.text('Aviso de atualização'), findsOneWidget);
      expect(find.text('Atualizar'), findsOneWidget);
      // "Agora não" fecha sem baixar nada.
      await t.tap(find.text('Agora não'));
      await t.pumpAndSettle();
      expect(find.text('Nova versão disponível'), findsNothing);
      expect(find.text('Baixando atualização'), findsNothing);
    });

    testWidgets('mesma versão: não avisa', (t) async {
      await _abrir(t, publicada: _v2, instalada: 2);
      expect(find.text('Nova versão disponível'), findsNothing);
    });

    testWidgets('nada publicado: não avisa', (t) async {
      await _abrir(t, publicada: null, instalada: 1);
      expect(find.text('Nova versão disponível'), findsNothing);
    });

    testWidgets('plataforma sem atualização: não avisa', (t) async {
      await _abrir(t, publicada: _v2, instalada: null);
      expect(find.text('Nova versão disponível'), findsNothing);
    });

    testWidgets('não some sozinho nem com popUntil do navegador', (t) async {
      await _abrir(t, publicada: _v2, instalada: 1);
      final nav = Navigator.of(t.element(find.text('tela do app')));
      // É o que o app faz ao entrar, sair ou terminar de restaurar a sessão.
      nav.popUntil((r) => r.isFirst);
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(find.text('Nova versão disponível'), findsOneWidget);
    });

    testWidgets(
      'no app real: o aviso cobre o login e Agora não libera a tela',
      (t) async {
        await iniciarLocale();
        final repo = _RepoComVersao(_v2);
        await t.pumpWidget(
          AgefinApp(
            repositorio: repo,
            relogio: relogioFixo,
            avisosAparelho: AvisosIndisponiveis(),
            atualizador: _AparelhoFalso(1),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Nova versão disponível'), findsOneWidget);
        expect(find.byType(PlacaDeVidro), findsOneWidget);
        // O aviso cobre o login; "Agora não" libera a tela.
        await t.tap(find.text('Agora não'));
        await t.pumpAndSettle();
        expect(find.text('Nova versão disponível'), findsNothing);
        expect(find.text('Entrar na sua conta'), findsOneWidget);
      },
    );

    testWidgets('a camada bloqueia toques na tela de baixo', (t) async {
      await _abrir(t, publicada: _v2, instalada: 1);
      expect(find.byType(ModalBarrier), findsWidgets);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.text('Nova versão disponível'), findsOneWidget);
    });

    testWidgets('atualizar baixa e abre o instalador', (t) async {
      var baixou = false;
      final controle = await _abrir(
        t,
        publicada: _v2,
        instalada: 1,
        baixar: (url, destino, {aoProgredir}) async {
          baixou = true;
          expect(url, _v2.apkUrl);
          return File(destino);
        },
      );
      await t.tap(find.text('Atualizar'));
      await t.pumpAndSettle();
      expect(baixou, isTrue);
      expect(controle.fase, FaseAtualizacao.nenhuma);
      expect(find.text('Baixando atualização'), findsNothing);
    });

    testWidgets('falha no download mostra aviso e pode fechar', (t) async {
      await _abrir(
        t,
        publicada: _v2,
        instalada: 1,
        baixar: (url, destino, {aoProgredir}) async =>
            throw const HttpException('sem rede'),
      );
      await t.tap(find.text('Atualizar'));
      await t.pumpAndSettle();
      expect(find.text('Não foi possível atualizar'), findsOneWidget);
      await t.tap(find.text('Fechar'));
      await t.pumpAndSettle();
      expect(find.text('Não foi possível atualizar'), findsNothing);
    });
  });

  testWidgets('aviso em vidro, e o menu de baixo fica sólido', (t) async {
    await iniciarLocale();
    final repo = _RepoComVersao(_v2);
    await repo.entrar('julio@email.com', 'Senha@123');
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpWidget(
      AgefinApp(
        repositorio: repo,
        relogio: relogioFixo,
        avisosAparelho: AvisosIndisponiveis(),
        atualizador: _AparelhoFalso(1),
      ),
    );
    await t.pumpAndSettle();
    // Só o aviso é vidro.
    expect(find.byType(PlacaDeVidro), findsOneWidget);
    expect(vidrosAtivos(t), hasLength(1));
    esperarVidroNasRegras(t);
    await t.tap(find.text('Agora não'));
    await t.pumpAndSettle();
    // A cápsula das abas e o "+" voltam a ser vidro.
    expect(find.byType(PlacaDeVidro), findsNothing);
    expect(vidrosAtivos(t), hasLength(2));
    await encerrar(t);
  });

  // As quatro fases, no aparelho estreito e com letra grande.
  for (final escala in [1.0, 2.0]) {
    testWidgets('todas as fases em vidro, sem estouro (letra ${escala}x)', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = escala;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      Future<void> conferir(String titulo) async {
        expect(find.text(titulo), findsOneWidget);
        expect(find.byType(PlacaDeVidro), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      final download = Completer<File>();
      final controle = ControleAtualizacao(
        repositorio: _RepoComVersao(_v2),
        aparelho: _AparelhoFalso(1, ResultadoInstalacao.semPermissao),
        baixar: (url, destino, {aoProgredir}) => download.future,
      );
      addTearDown(controle.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTema.escuro(),
          builder: (_, child) =>
              CamadaAtualizacao(controle: controle, child: child!),
          home: const Scaffold(body: Text('tela do app')),
        ),
      );
      await controle.verificar();
      await t.pump(const Duration(seconds: 1));
      await conferir('Nova versão disponível');
      unawaited(controle.aceitar());
      await t.pump(const Duration(seconds: 1));
      await conferir('Baixando atualização');
      download.complete(File('x.apk'));
      await t.pump(const Duration(seconds: 1));
      await conferir('Permita a instalação');
    });
  }

  testWidgets('botões do aviso não ficam colados', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await _abrir(t, publicada: _v2, instalada: 1);
    esperarBotoesSeparados(t);
  });
}
