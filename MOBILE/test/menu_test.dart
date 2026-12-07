// Menu de baixo: o nome de cada aba cabe inteiro dentro do realce.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/core/theme.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

const _nomes = {
  Aba.inicio: 'Início',
  Aba.atividades: 'Atividades',
  Aba.financeiro: 'Financeiro',
  Aba.importancias: 'Importâncias',
};

void main() {
  // Com a fonte de verdade: a de teste é muito mais larga.
  setUpAll(iniciarLocale);

  for (final largura in [320.0, 360.0, 384.0, 412.0]) {
    for (final escala in [1.0, 1.3, 2.0]) {
      testWidgets('nomes dentro do realce: $largura, letra ${escala}x', (
        t,
      ) async {
        t.view.physicalSize = Size(largura, 800);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = escala;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

        for (final MapEntry(key: aba, value: nome) in _nomes.entries) {
          await t.pumpWidget(
            MaterialApp(
              theme: AppTema.escuro(),
              home: Scaffold(
                bottomNavigationBar: BarraNavegacao(
                  atual: aba,
                  onTap: (_) {},
                  aoAdicionar: () {},
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          final realce = t.getRect(find.byKey(BarraNavegacao.chaveDoRealce));
          final texto = t.getRect(find.text(nome));
          // Concêntrico: a mesma folga até a cápsula em cima, embaixo e,
          // nas pontas, do lado.
          final capsula = t.getRect(find.byKey(BarraNavegacao.chaveDaCapsula));
          const f = BarraNavegacao.folga;
          expect(realce.top - capsula.top, moreOrLessEquals(f));
          expect(capsula.bottom - realce.bottom, moreOrLessEquals(f));
          if (aba == Aba.inicio) {
            expect(realce.left - capsula.left, moreOrLessEquals(f));
          }
          if (aba == Aba.importancias) {
            expect(capsula.right - realce.right, moreOrLessEquals(f));
          }
          // O "+" é uma peça à parte, sem encostar nas abas.
          final mais = t.getRect(find.byTooltip(rotuloAdicionar));
          expect(mais.left - capsula.right, greaterThanOrEqualTo(6));
          expect(mais.right, lessThanOrEqualTo(largura - 6));
          expect(mais.shortestSide, greaterThanOrEqualTo(48));
          // Nada cortado nem partido.
          expect(
            t.renderObject<RenderParagraph>(find.text(nome)).didExceedMaxLines,
            isFalse,
          );
          // Folga dos lados maior que o quanto a curva do canto avança na
          // altura da base do nome.
          const r = BarraNavegacao.raioDoRealce;
          final baixo = realce.bottom - texto.bottom;
          expect(baixo, greaterThanOrEqualTo(4), reason: nome);
          final curva = baixo >= r ? 0 : r - sqrt(r * r - pow(r - baixo, 2));
          expect(
            texto.left - realce.left,
            greaterThanOrEqualTo(curva + 1),
            reason: '$nome à esquerda',
          );
          expect(
            realce.right - texto.right,
            greaterThanOrEqualTo(curva + 1),
            reason: '$nome à direita',
          );
          // Cada aba continua com alvo de toque suficiente.
          for (final outro in _nomes.values) {
            final alvo = t.getSize(
              find.ancestor(
                of: find.text(outro),
                matching: find.byType(InkWell),
              ),
            );
            expect(alvo.width, greaterThanOrEqualTo(47.9), reason: outro);
            expect(alvo.height, greaterThanOrEqualTo(48), reason: outro);
          }
        }
      });
    }
  }
}
