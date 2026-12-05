import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../models/modelos.dart';

/// Gráfico de barras agrupadas (receitas x despesas) por dia do mês.
class GraficoMes extends StatelessWidget {
  const GraficoMes({
    super.key,
    required this.resumo,
    required this.selecionado,
    required this.aoSelecionar,
  });
  final ResumoFinanceiro resumo;
  final int selecionado;
  final ValueChanged<int> aoSelecionar;

  static const double _alturaGrafico = 130;
  static const double _margemEsquerda = 56;

  @override
  Widget build(BuildContext context) {
    final escala = MediaQuery.textScalerOf(context);
    final alturaEixo = escala.scale(12) + 10;
    final dia = resumo.dias[(selecionado - 1).clamp(0, resumo.dias.length - 1)];
    return Semantics(
      label: 'Gráfico de receitas e despesas por dia',
      value:
          'Dia ${dia.dia}: receitas ${Fmt.moeda(dia.receitas)}, despesas '
          '${Fmt.moeda(dia.despesas)}',
      // Leitor de tela: deslizar para cima ou para baixo troca o dia.
      increasedValue: 'Próximo dia',
      decreasedValue: 'Dia anterior',
      onIncrease: () {
        if (selecionado < resumo.dias.length) aoSelecionar(selecionado + 1);
      },
      onDecrease: () {
        if (selecionado > 1) aoSelecionar(selecionado - 1);
      },
      child: LayoutBuilder(
        builder: (context, c) {
          final largura = c.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (d) => _selecionar(d.localPosition.dx, largura),
            onHorizontalDragUpdate: (d) =>
                _selecionar(d.localPosition.dx, largura),
            child: SizedBox(
              height: _alturaGrafico + alturaEixo,
              width: largura,
              child: CustomPaint(
                painter: _PintorGrafico(
                  resumo,
                  selecionado,
                  context.cores,
                  DefaultTextStyle.of(context).style,
                  // O eixo cresce com a letra, até onde cabe na margem.
                  escala.clamp(maxScaleFactor: 1.3),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _selecionar(double dx, double largura) {
    final area = largura - _margemEsquerda;
    final n = resumo.dias.length;
    final i = ((dx - _margemEsquerda) / (area / n)).floor();
    if (i >= 0 && i < n) aoSelecionar(i + 1);
  }
}

class _PintorGrafico extends CustomPainter {
  _PintorGrafico(this.r, this.selecionado, this.cores, this.base, this.escala);
  final ResumoFinanceiro r;
  final int selecionado;
  final Paleta cores;
  final TextStyle base;
  final TextScaler escala;

  static String _rotuloEixo(int centavos) {
    if (centavos == 0) return 'R\$ 0';
    final v = centavos / 100;
    if (v >= 1000) {
      final k = v / 1000;
      final n = k.toStringAsFixed(k >= 10 ? 0 : 1).replaceAll('.', ',');
      return 'R\$ $n mil';
    }
    return 'R\$ ${v.toStringAsFixed(0)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const margem = GraficoMes._margemEsquerda;
    const altura = GraficoMes._alturaGrafico;
    final area = size.width - margem;
    final n = r.dias.length;
    final grupo = area / n;

    var maximo = 0;
    for (final d in r.dias) {
      if (d.receitas > maximo) maximo = d.receitas;
      if (d.despesas > maximo) maximo = d.despesas;
    }
    if (maximo == 0) maximo = 100;

    final grade = Paint()
      ..color = cores.linha
      ..strokeWidth = 1;
    final estiloEixo = base.merge(
      Tipo.legenda.copyWith(color: cores.textoSecundario),
    );

    void texto(
      String t,
      Offset o, {
      bool direita = false,
      bool centro = false,
    }) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: estiloEixo),
        textDirection: TextDirection.ltr,
        textScaler: escala,
      )..layout();
      var dx = o.dx;
      if (direita) dx -= tp.width;
      if (centro) dx -= tp.width / 2;
      tp.paint(canvas, Offset(dx, o.dy - tp.height / 2));
    }

    // Linhas de grade e rótulos do eixo Y (0, 50% e 100%).
    for (final f in [0.0, 0.5, 1.0]) {
      final y = altura - altura * f;
      canvas.drawLine(Offset(margem, y), Offset(size.width, y), grade);
      texto(
        _rotuloEixo((maximo * f).round()),
        Offset(margem - 6, y),
        direita: true,
      );
    }

    // Faixa do dia selecionado.
    final sel = (selecionado - 1).clamp(0, n - 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(margem + sel * grupo, 0, grupo, altura),
        const Radius.circular(3),
      ),
      Paint()..color = cores.selecionado,
    );

    final larguraBarra = (grupo * 0.36).clamp(1.5, 8.0);
    final pr = Paint()..color = cores.sucesso;
    final pd = Paint()..color = cores.erro;
    for (var i = 0; i < n; i++) {
      final d = r.dias[i];
      final cx = margem + i * grupo + grupo / 2;
      if (d.receitas > 0) {
        final h = (d.receitas / maximo * altura).clamp(2.0, altura);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - larguraBarra, altura - h, larguraBarra, h),
            const Radius.circular(1.5),
          ),
          pr,
        );
      }
      if (d.despesas > 0) {
        final h = (d.despesas / maximo * altura).clamp(2.0, altura);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx, altura - h, larguraBarra, h),
            const Radius.circular(1.5),
          ),
          pd,
        );
      }
    }

    // Rótulos do eixo X: 1, 5, 10, ... e o último dia.
    for (var d = 1; d <= n; d++) {
      if (d == 1 || d % 5 == 0 || d == n) {
        if (n - d < 3 && d != n) continue; // evita sobreposição com o último
        texto(
          '$d',
          Offset(
            margem + (d - 1) * grupo + grupo / 2,
            altura + escala.scale(12),
          ),
          centro: true,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorGrafico old) =>
      old.r != r ||
      old.selecionado != selecionado ||
      old.cores != cores ||
      old.escala != escala;
}
