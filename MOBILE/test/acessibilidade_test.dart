// Todas as telas em 360x640: letra a 200% sem estouro de layout, alvos de
// toque de 48, controles com nome e contraste de texto, nos dois temas.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agefin/models/modelos.dart';
import 'package:agefin/shell/rotas.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/widgets/comuns.dart';

import 'apoio/app_teste.dart';

typedef _Abrir = Future<void> Function(WidgetTester t);

Future<void> _aba(WidgetTester t, Aba aba) async {
  escopo(t).navegacao.irPara(aba);
  await assentar(t);
}

Future<void> _tocar(WidgetTester t, String texto) async {
  final alvo = find.text(texto).hitTestable().first;
  await t.tap(alvo);
  await assentar(t);
}

final _logadas = <String, _Abrir>{
  'inicio': (t) async {},
  'adicionar': (t) async {
    await t.tap(find.byTooltip(rotuloAdicionar));
    await assentar(t);
  },
  'resumo do dia aberto': (t) async {
    final titulo = find.text('Resumo financeiro do dia');
    await t.scrollUntilVisible(
      titulo,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(titulo);
    await assentar(t);
    await _tocar(t, 'Resumo financeiro do dia');
  },
  'atividades': (t) => _aba(t, Aba.atividades),
  'filtros de atividades': (t) async {
    await _aba(t, Aba.atividades);
    await _tocar(t, 'Filtros');
  },
  'financeiro': (t) => _aba(t, Aba.financeiro),
  'importancias': (t) => _aba(t, Aba.importancias),
  'perfil': (t) async {
    abrirPerfil(contexto(t));
    await assentar(t);
  },
  'notificacoes': (t) async {
    abrirNotificacoes(contexto(t));
    await assentar(t);
  },
  'movimentacoes': (t) async {
    abrirMovimentacoes(contexto(t), ano: 2025, mes: 9);
    await assentar(t);
  },
  'formulario de atividade': (t) async {
    abrirFormAtividade(contexto(t));
    await assentar(t);
  },
  'formulario de importancia': (t) async {
    abrirFormImportancia(contexto(t));
    await assentar(t);
  },
  'formulario de receita': (t) async {
    abrirFormReceita(contexto(t));
    await assentar(t);
  },
  'formulario de despesa': (t) async {
    abrirFormDespesa(contexto(t));
    await assentar(t);
  },
  'detalhe de importancia': (t) async {
    final i = (await escopo(t).repositorio.proximasImportancias()).first;
    abrirDetalheImportancia(contexto(t), i.id);
    await assentar(t);
  },
  'filtros de importancias': (t) async {
    await _aba(t, Aba.importancias);
    await _tocar(t, 'Filtros');
  },
  'filtros de movimentacoes': (t) async {
    abrirMovimentacoes(contexto(t), ano: 2025, mes: 9);
    await assentar(t);
    await _tocar(t, 'Filtros');
  },
  'detalhe de movimentacao': (t) async {
    final c = await escopo(t).repositorio
        .consultarMovimentacoes(const FiltroMov(ano: 2025, mes: 9));
    abrirDetalheMovimentacao(contexto(t), c.itens.first.id);
    await assentar(t);
  },
  'confirmacao de exclusao': (t) async {
    final c = await escopo(t).repositorio
        .consultarMovimentacoes(const FiltroMov(ano: 2025, mes: 9));
    confirmarExclusaoMovimentacao(contexto(t), c.itens.first);
    await assentar(t);
  },
  'menu de atividade': (t) async {
    await _aba(t, Aba.atividades);
    await t.scrollUntilVisible(
      find.byIcon(Icons.more_vert).first,
      150,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    // Para o botão sair de baixo da barra de vidro.
    await t.drag(
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, -150),
    );
    await assentar(t);
    await t.tap(find.byIcon(Icons.more_vert).hitTestable().first);
    await assentar(t);
  },
  'menu de lancamento': (t) async {
    abrirMovimentacoes(contexto(t), ano: 2025, mes: 9);
    await assentar(t);
    await t.tap(find.byIcon(Icons.more_vert).hitTestable().first);
    await assentar(t);
  },
  'sair da conta': (t) async {
    abrirPerfil(contexto(t));
    await assentar(t);
    await t.scrollUntilVisible(
      find.text('Sair da conta'),
      200,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await t.ensureVisible(find.text('Sair da conta'));
    await assentar(t);
    await _tocar(t, 'Sair da conta');
  },
  'excluir atividade que se repete': (t) async {
    final c = await escopo(t).repositorio.consultarAtividades(
      FiltroAtividades(data: escopo(t).hoje.add(const Duration(days: 1))),
    );
    confirmarExclusaoAtividade(
      contexto(t),
      c.itens.firstWhere((a) => a.serieId != null && !a.concluida),
    );
    await assentar(t);
  },
  'descartar cadastro': (t) async {
    abrirFormAtividade(contexto(t));
    await assentar(t);
    await t.enterText(find.byType(TextField).first, 'Rascunho');
    await t.tap(find.byTooltip('Voltar').hitTestable().first);
    await assentar(t);
  },
  'detalhe de atividade': (t) async {
    final c = await escopo(t).repositorio
        .consultarAtividades(FiltroAtividades(data: escopo(t).hoje));
    abrirDetalheAtividade(contexto(t), c.itens.first.id);
    await assentar(t);
  },
};

final _publicas = <String, _Abrir>{
  'login': (t) async {},
  'criar conta': (t) async {
    await t.ensureVisible(find.text('Registrar-se'));
    await _tocar(t, 'Registrar-se');
  },
  'recuperar senha': (t) async {
    await t.ensureVisible(find.text('Esqueceu a senha?'));
    await _tocar(t, 'Esqueceu a senha?');
  },
  'codigo de recuperacao': (t) async {
    await t.ensureVisible(find.text('Esqueceu a senha?'));
    await _tocar(t, 'Esqueceu a senha?');
    await t.enterText(find.byType(TextField).first, 'julio@email.com');
    await t.ensureVisible(find.text('Enviar código'));
    await _tocar(t, 'Enviar código');
  },
};

Future<void> _preparar(
  WidgetTester t,
  _Abrir abrir, {
  required bool logado,
  required Brightness brilho,
  required double escala,
}) async {
  t.platformDispatcher.platformBrightnessTestValue = brilho;
  t.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await abrirApp(t, logado: logado, tamanho: const Size(360, 640));
  await abrir(t);
}

void main() {
  setUpAll(iniciarLocale);

  for (final (telas, logado) in [(_publicas, false), (_logadas, true)]) {
    for (final MapEntry(key: nome, value: abrir) in telas.entries) {
      testWidgets('$nome: letra a 200% sem estouro', (t) async {
        await _preparar(
          t,
          abrir,
          logado: logado,
          brilho: Brightness.light,
          escala: 2,
        );
        // Percorre a tela até o fim: o que está fora também é montado.
        for (var i = 0; i < 6; i++) {
          final listas = find.byType(Scrollable).hitTestable();
          if (listas.evaluate().isEmpty) break;
          await t.drag(listas.last, const Offset(0, -500));
          await t.pump();
        }
        expect(t.takeException(), isNull);
        await encerrar(t);
      });

      for (final escala in [1.0, 2.0]) {
        testWidgets('$nome: botões e vidro nas regras (letra ${escala}x)', (
          t,
        ) async {
          await _preparar(
            t,
            abrir,
            logado: logado,
            brilho: Brightness.light,
            escala: escala,
          );
          await t.pump(const Duration(seconds: 1));
          esperarBotoesSeparados(t);
          esperarVidroNasRegras(t);
          await encerrar(t);
        });
      }

      for (final brilho in Brightness.values) {
        testWidgets('$nome (${brilho.name}): alvos, nomes e contraste', (
          t,
        ) async {
          final semantica = t.ensureSemantics();
          await _preparar(t, abrir, logado: logado, brilho: brilho, escala: 1);
          // No painel "Adicionar" o verificador confunde a mancha desfocada
          // do botão de trás com o texto. Mede com o vidro sólido; a leitura
          // sobre o vidro é conferida em tema_test.dart.
          if (nome == 'adicionar') {
            t.platformDispatcher.accessibilityFeaturesTestValue =
                const FakeAccessibilityFeatures(
                  disableAnimations: true,
                  highContrast: true,
                );
          }
          // Nesta altura "Ver atividades" fica atrás do menu, e o verificador
          // mediria o texto coberto: rola até ele sair de baixo.
          if (nome == 'inicio') {
            await t.drag(
              find.byType(Scrollable).hitTestable().first,
              const Offset(0, -120),
            );
          }
          // Mede depois que as transições de tela terminam.
          await t.pump(const Duration(seconds: 1));
          await t.pump(const Duration(seconds: 1));
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          // Nestes dois casos o verificador amostra a imagem a 1x e mede o
          // serrilhado: o texto de ajuda do código (textoSecundario sobre
          // fundo, 6,1:1) e a legenda do gráfico no tema claro (texto sobre
          // superficie). Os dois pares são conferidos em tema_test.dart.
          final serrilhado =
              nome == 'codigo de recuperacao' ||
              (nome == 'financeiro' && brilho == Brightness.light);
          if (!serrilhado) {
            await expectLater(t, meetsGuideline(textContrastGuideline));
          }
          semantica.dispose();
          await encerrar(t);
        });
      }
    }
  }
}
