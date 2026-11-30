// Regressão: "Registrar pagamento" fechava o painel e o fluxo parava em
// silêncio (o contexto do painel já não existia). Cobre os dois caminhos.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minhavida/models/modelos.dart';
import 'package:minhavida/screens/financeiro/movimentacao_form_screen.dart';
import 'package:minhavida/widgets/comuns.dart';
import 'package:minhavida/shell/rotas.dart';

import 'apoio/app_teste.dart';

Future<Importancia> _abrirPendente(WidgetTester t) async {
  final repo = await abrirApp(t);
  final imp = (await repo.proximasImportancias()).firstWhere(
    (i) => i.temDespesa && !i.paga,
  );
  abrirDetalheImportancia(contexto(t), imp.id);
  await assentar(t);
  await t.tap(find.text('Registrar pagamento'));
  await assentar(t);
  // Folha de escolha aberta depois do painel de detalhes fechar.
  expect(find.text('Registrar nova despesa'), findsOneWidget);
  expect(find.text('Vincular despesa existente'), findsOneWidget);
  return imp;
}

void main() {
  setUpAll(iniciarLocale);

  testWidgets('registrar nova despesa abre o formulário preenchido', (t) async {
    final imp = await _abrirPendente(t);
    await t.tap(find.text('Registrar nova despesa'));
    await assentar(t);
    expect(find.byType(MovimentacaoFormScreen), findsOneWidget);
    expect(find.text('Salvar despesa e registrar pagamento'), findsOneWidget);
    expect(find.text(imp.nome), findsWidgets);

    await t.tap(find.text('Salvar despesa e registrar pagamento'));
    await assentar(t);
    expect(find.byType(MovimentacaoFormScreen), findsNothing);
    expect(find.text('Pagamento registrado com sucesso'), findsOneWidget);
    // Volta aos detalhes da importância, agora paga (11.4.5).
    expect(find.text('Ver despesa'), findsOneWidget);
  });

  testWidgets('vincular despesa existente conclui a importância', (t) async {
    final imp = await _abrirPendente(t);
    await t.tap(find.text('Vincular despesa existente'));
    await assentar(t);
    expect(find.text('Escolha a despesa'), findsOneWidget);
    final opcao = find.descendant(
      of: find.byType(BottomSheet).last,
      matching: find.textContaining('R\$'),
    );
    await t.tap(opcao.first);
    await assentar(t);
    await t.tap(find.text('Vincular'));
    await assentar(t);
    expect(find.text('Pagamento registrado com sucesso'), findsOneWidget);
    expect(find.text('Ver despesa'), findsOneWidget);
    expect(find.text(imp.nome), findsWidgets);
  });

  // BUG-03: o botão principal precisa ser um botão para o leitor de tela,
  // separado do bloco de informações.
  testWidgets('Registrar pagamento é anunciado como botão', (t) async {
    final semantica = t.ensureSemantics();
    final repo = await abrirApp(t);
    final imp = (await repo.proximasImportancias()).firstWhere(
      (i) => i.temDespesa && !i.paga,
    );
    abrirDetalheImportancia(contexto(t), imp.id);
    await assentar(t);
    expect(
      t.getSemantics(find.widgetWithText(BotaoPrimario, 'Registrar pagamento')),
      isSemantics(
        label: 'Registrar pagamento',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    semantica.dispose();
  });

  // BUG-02: escolher uma opção numa lista não pode reabrir o teclado.
  testWidgets('teclado não reabre depois de escolher a categoria', (t) async {
    await abrirApp(t);
    abrirFormImportancia(contexto(t));
    await assentar(t);
    await t.enterText(find.byType(TextField).first, 'Conta de luz');
    await assentar(t);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.text('Selecione uma categoria'));
    await assentar(t);
    await t.tap(find.text('Contas').last);
    await assentar(t);
    expect(find.text('Contas'), findsOneWidget);
    expect(t.testTextInput.isVisible, isFalse);
  });

  // Mesmo defeito do BUG-03 nos botões "Nova …" do cabeçalho das listas.
  testWidgets('botões Nova atividade e Nova importância são botões', (t) async {
    final semantica = t.ensureSemantics();
    await abrirApp(t);
    for (final (aba, rotulo) in [
      ('Atividades', 'Nova atividade'),
      ('Importâncias', 'Nova importância'),
    ]) {
      await t.tap(find.text(aba).last);
      await assentar(t);
      expect(find.bySemanticsLabel(rotulo), findsOneWidget, reason: rotulo);
      expect(
        t.getSemantics(find.bySemanticsLabel(rotulo)),
        isSemantics(label: rotulo, isButton: true, hasTapAction: true),
      );
    }
    semantica.dispose();
  });
}
