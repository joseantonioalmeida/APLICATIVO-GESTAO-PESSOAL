// Confirmações pelo teclado (web e teclado físico): Tab, Enter e Esc.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

void main() {
  setUpAll(iniciarLocale);

  Future<Future<bool>> abrir(WidgetTester t) async {
    await abrirApp(t);
    final resposta = confirmar(
      contexto(t),
      titulo: 'Excluir a despesa "Mercado"?',
      confirmarTexto: 'Excluir despesa',
      cancelarTexto: 'Manter despesa',
      perigo: true,
    );
    await t.pumpAndSettle();
    return resposta;
  }

  Future<void> tecla(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyEvent(k);
    await t.pumpAndSettle();
  }

  testWidgets('Esc fecha sem confirmar', (t) async {
    final resposta = await abrir(t);
    await tecla(t, LogicalKeyboardKey.escape);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await resposta, isFalse);
    await encerrar(t);
  });

  for (final (toques, esperado) in [(1, false), (2, true)]) {
    testWidgets('$toques Tab e Enter responde $esperado', (t) async {
      final resposta = await abrir(t);
      for (var i = 0; i < toques; i++) {
        await tecla(t, LogicalKeyboardKey.tab);
      }
      await tecla(t, LogicalKeyboardKey.enter);
      expect(find.byType(AlertDialog), findsNothing);
      expect(await resposta, esperado);
      await encerrar(t);
    });
  }
}
