// Contraste das duas paletas e escolha de tema (padrão: o do sistema).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/widgets/vidro.dart';
import 'package:agefin/core/theme.dart';
import 'package:agefin/data/preferencia_tema.dart';
import 'package:agefin/shell/rotas.dart';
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
      // Ícones nos selos e o número de pendentes.
      expect(contraste(c.erro, c.neutro), greaterThanOrEqualTo(4.5));
      expect(contraste(c.atencao, c.atencaoFundo), greaterThanOrEqualTo(4.5));

      // Vidro: legível com qualquer coisa passando por baixo, do preto ao
      // branco.
      for (final atras in [Colors.black, Colors.white]) {
        final barra = Color.alphaBlend(
          Vidro.tinta(c, TomVidro.superficie),
          atras,
        );
        expect(contraste(c.texto, barra), greaterThanOrEqualTo(4.5));
        final topo = Color.alphaBlend(Vidro.tinta(c, TomVidro.fundo), atras);
        expect(contraste(c.texto, topo), greaterThanOrEqualTo(4.5));
        final mais = Color.alphaBlend(Vidro.tinta(c, TomVidro.acao), atras);
        expect(contraste(c.sobreAcao, mais), greaterThanOrEqualTo(4.5));
        // Vidro líquido: o shader ajusta a luminosidade e só então tinge.
        for (final tom in TomVidro.values) {
          final r = Vidro.receita(c, tom);
          double ajusta(double v) =>
              (v * r.multiplica + r.soma).clamp(0.0, 1.0);
          final fundo = Color.alphaBlend(
            r.tinta,
            Color.from(
              alpha: 1,
              red: ajusta(atras.r),
              green: ajusta(atras.g),
              blue: ajusta(atras.b),
            ),
          );
          expect(
            contraste(tom == TomVidro.acao ? c.sobreAcao : c.texto, fundo),
            greaterThanOrEqualTo(4.5),
            reason: 'vidro líquido ${tom.name} sobre $atras',
          );
        }
      }

      // Painéis e avisos têm texto corrido: todas as cores de texto, sobre o
      // preto e o branco já escurecidos pelo véu de trás.
      for (final atras in [Colors.black, Colors.white]) {
        final sob = Color.alphaBlend(veuDoVidro, atras);
        final r = Vidro.receita(c, TomVidro.superficie, espesso: true);
        double ajusta(double v) => (v * r.multiplica + r.soma).clamp(0.0, 1.0);
        final liquido = Color.alphaBlend(
          r.tinta,
          Color.from(
            alpha: 1,
            red: ajusta(sob.r),
            green: ajusta(sob.g),
            blue: ajusta(sob.b),
          ),
        );
        final fosco = Color.alphaBlend(
          Vidro.tinta(c, TomVidro.superficie, espesso: true),
          sob,
        );
        for (final painel in [liquido, fosco]) {
          for (final MapEntry(:key, :value) in {
            'texto': c.texto,
            'textoSecundario': c.textoSecundario,
            'acao': c.acao,
            'erro': c.erro,
            'sucesso': c.sucesso,
            'atencao': c.atencao,
          }.entries) {
            expect(
              contraste(value, painel),
              greaterThanOrEqualTo(4.5),
              reason: '$key no painel sobre $atras',
            );
          }
        }
      }

      // Cartão de saldo: no canto claro e com o feixe passando por cima.
      final comFeixe = Color.alphaBlend(c.feixe, c.destaqueTopo);
      final comBrilho = Color.alphaBlend(
        c.feixe.withValues(alpha: c.feixe.a * 0.6),
        comFeixe,
      );
      for (final fundo in [c.destaqueBase, c.destaqueTopo, comBrilho]) {
        expect(
          contraste(c.texto, fundo),
          greaterThanOrEqualTo(4.5),
          reason: 'texto sobre o cartão de saldo $fundo',
        );
        // Setas e ícones do cartão.
        for (final cor in [c.sucesso, c.erro]) {
          expect(contraste(cor, fundo), greaterThanOrEqualTo(3));
        }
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
    abrirPerfil(contexto(t));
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
