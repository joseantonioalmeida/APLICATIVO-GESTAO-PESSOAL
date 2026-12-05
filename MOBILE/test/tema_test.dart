// Contraste das duas paletas e escolha de tema (padrão: o do sistema).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/core/theme.dart';
import 'package:agefin/data/preferencia_tema.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/voz/voz.dart';

import 'apoio/app_teste.dart';

double contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

Brightness _brilho(WidgetTester t) =>
    Theme.of(t.element(find.byType(Scaffold).first)).brightness;

void main() {
  setUpAll(iniciarLocale);

  for (final (nome, c) in [
    ('clara', Paleta.clara),
    ('escura', Paleta.escura),
  ]) {
    test('paleta $nome: texto com 4,5:1 e controles com 3:1', () {
      final textos = {
        'texto': c.texto,
        'textoSecundario': c.textoSecundario,
        'acao': c.acao,
        'sucesso': c.sucesso,
        'erro': c.erro,
        'atencao': c.atencao,
        'informacao': c.informacao,
      };
      for (final fundo in [c.fundo, c.superficie, c.selecionado]) {
        for (final MapEntry(:key, :value) in textos.entries) {
          expect(
            contraste(value, fundo),
            greaterThanOrEqualTo(4.5),
            reason: '$key sobre $fundo',
          );
        }
      }
      expect(contraste(c.sobreAcao, c.acao), greaterThanOrEqualTo(4.5));
      expect(contraste(c.sobreAcao, c.erro), greaterThanOrEqualTo(4.5));
      for (final fundo in [c.fundo, c.superficie]) {
        expect(contraste(c.bordaControle, fundo), greaterThanOrEqualTo(3));
      }
    });
  }

  testWidgets('sem escolha, segue o tema do sistema', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await abrirApp(t);
    expect(_brilho(t), Brightness.dark);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await assentar(t);
    expect(_brilho(t), Brightness.light);
    await encerrar(t);
  });

  testWidgets('o botão do Perfil troca o tema e volta ao do sistema', (
    t,
  ) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await abrirApp(t);
    escopo(t).navegacao.irPara(Aba.perfil);
    await assentar(t);
    for (final (rotulo, esperado) in [
      ('Escuro', Brightness.dark),
      ('Claro', Brightness.light),
      ('Sistema', Brightness.light),
    ]) {
      await t.ensureVisible(find.text(rotulo));
      await t.tap(find.text(rotulo));
      await assentar(t);
      expect(_brilho(t), esperado, reason: rotulo);
    }
    expect(escopo(t).tema.value, ThemeMode.system);
    await encerrar(t);
  });

  test('a escolha é entregue para ser guardada', () {
    final guardadas = <ThemeMode>[];
    final tema = ControleTema(guardar: (m) async => guardadas.add(m));
    tema.escolher(ThemeMode.dark);
    expect(tema.value, ThemeMode.dark);
    expect(guardadas, [ThemeMode.dark]);
  });

  test('a voz recebe a grafia que se pronuncia', () {
    expect(textoParaVoz('Bem-vindo à Agefin'), 'Bem-vindo à a-je-fin');
  });
}
