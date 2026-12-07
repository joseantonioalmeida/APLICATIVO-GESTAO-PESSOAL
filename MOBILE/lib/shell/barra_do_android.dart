// Área dos botões de navegação do Android (recentes, início, voltar).
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Com navegação por 3 botões, o app termina acima deles: nada é desenhado
/// por baixo, nem telas, nem painéis, nem avisos. Com navegação por gestos a
/// tela continua indo até a borda.
///
/// A diferença vem das áreas de gesto: só a navegação por gestos reserva as
/// laterais da tela (para o "voltar").
class AreaDosBotoesDoAndroid extends StatelessWidget {
  const AreaDosBotoesDoAndroid({super.key, required this.child});
  final Widget child;

  static double faixa(MediaQueryData tela) {
    final botoes =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        tela.systemGestureInsets.left == 0 &&
        tela.systemGestureInsets.right == 0;
    return botoes ? tela.viewPadding.bottom : 0;
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.of(context);
    final altura = faixa(tela);
    // A árvore é a mesma nos dois casos: trocar o tipo de navegação com o app
    // aberto não pode apagar o que o usuário estava fazendo.
    return ColoredBox(
      color: context.cores.fundo,
      child: Padding(
        padding: EdgeInsets.only(bottom: altura),
        child: MediaQuery(
          data: altura == 0
              ? tela
              : tela.copyWith(
                  size: Size(tela.size.width, tela.size.height - altura),
                  padding: tela.padding.copyWith(bottom: 0),
                  viewPadding: tela.viewPadding.copyWith(bottom: 0),
                  // O teclado já cobre os botões: desconta a faixa.
                  viewInsets: tela.viewInsets.copyWith(
                    bottom: math.max(0, tela.viewInsets.bottom - altura),
                  ),
                ),
          child: ClipRect(child: child),
        ),
      ),
    );
  }
}
