import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/comuns.dart';

/// Estrutura comum das telas de autenticação: conteúdo rolável + rodapé fixo.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.children,
    required this.rodape,
    this.voltar = false,
    this.passo,
    this.topo = 0,
  });
  final List<Widget> children;
  final Widget rodape;
  final bool voltar;
  final int? passo;
  final double topo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  Espaco.tela,
                  Espaco.x16,
                  Espaco.tela,
                  Espaco.x16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (voltar) const BotaoVoltar() else SizedBox(height: topo),
                    if (passo != null) ...[
                      const SizedBox(height: 14),
                      IndicadorPassos(passo: passo!),
                      const SizedBox(height: 28),
                    ],
                    ...children,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Espaco.x12),
              child: rodape,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Passo 1 de 3" com três barras de progresso.
class IndicadorPassos extends StatelessWidget {
  const IndicadorPassos({super.key, required this.passo, this.total = 3});
  final int passo;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Row(
            spacing: Espaco.x4,
            children: [
              for (var i = 1; i <= total; i++)
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= passo ? c.acao : c.bordaControle,
                      borderRadius: BorderRadius.circular(Raio.selo),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Espaco.x8),
        Text(
          'Passo $passo de $total',
          style: Tipo.secundario.copyWith(color: c.textoSecundario),
        ),
      ],
    );
  }
}

/// Símbolo e nome da Agefin. As cores do símbolo são as da marca e não
/// mudam com o tema.
class Logotipo extends StatelessWidget {
  const Logotipo({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Agefin',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(size: const Size.square(72), painter: _SimboloPainter()),
          const SizedBox(height: Espaco.x12),
          Text('Agefin', style: Tipo.tituloTela.copyWith(fontSize: 28)),
        ],
      ),
    );
  }
}

/// "A" com check, nas medidas da logo (grade de 355).
class _SimboloPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 355);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 355, 355, const Radius.circular(86)),
      Paint()..color = const Color(0xFF013212),
    );
    final letra = Path()
      ..addPolygon(const [
        Offset(148, 49),
        Offset(208, 49),
        Offset(313, 301),
        Offset(247, 301),
        Offset(177, 109),
        Offset(107, 301),
        Offset(41, 301),
      ], true);
    canvas.drawPath(letra, Paint()..color = const Color(0xFFFCFCFC));
    final check = Path()
      ..moveTo(112, 205)
      ..lineTo(141, 233)
      ..lineTo(274, 163);
    canvas.drawPath(
      check,
      Paint()
        ..color = const Color(0xFF6EEE95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 37
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
