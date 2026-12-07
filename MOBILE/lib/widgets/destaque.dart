// Elementos de destaque do visual: cartão de saldo com luz, selo de ícone e
// o microfone da assistente.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'blocos.dart';
import '../data/preferencia_valores.dart';

/// Superfície em degradê atravessada por um feixe de luz suave.
///
/// A luz para quando o aparelho pede "reduzir movimento" e quando o cartão
/// não está à vista. Só o fundo é redesenhado a cada quadro.
class CartaoLuz extends StatefulWidget {
  const CartaoLuz({super.key, required this.child});
  final Widget child;

  /// Tempo de uma passagem do feixe.
  static const periodo = Duration(seconds: 7);

  @override
  State<CartaoLuz> createState() => _CartaoLuzState();
}

class _CartaoLuzState extends State<CartaoLuz>
    with SingleTickerProviderStateMixin {
  late final _luz = AnimationController(
    vsync: this,
    duration: CartaoLuz.periodo,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      // Parado, com a luz no meio do cartão.
      _luz
        ..stop()
        ..value = 0.45;
    } else if (!_luz.isAnimating) {
      _luz.repeat();
    }
  }

  @override
  void dispose() {
    _luz.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Raio.destaque),
      side: BorderSide(color: c.destaqueBorda),
    );
    return Material(
      color: c.destaqueBase,
      shape: forma,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _PintorLuz(_luz, c)),
            ),
          ),
          Material(type: MaterialType.transparency, child: widget.child),
        ],
      ),
    );
  }
}

class _PintorLuz extends CustomPainter {
  _PintorLuz(this.luz, this.cores) : super(repaint: luz);
  final Animation<double> luz;
  final Paleta cores;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(
          size.topRight(Offset.zero),
          size.bottomLeft(Offset.zero),
          [cores.destaqueTopo, cores.destaqueBase],
          const [0, 0.8],
        ),
    );
    final t = luz.value;
    final nada = cores.feixe.withValues(alpha: 0);
    // Brilho do canto, que "respira" devagar.
    final folego = 0.5 + 0.5 * math.sin(2 * math.pi * t);
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.9, 0),
          size.width * (0.55 + 0.15 * folego),
          [cores.feixe.withValues(alpha: cores.feixe.a * 0.6), nada],
        ),
    );
    // Feixe inclinado: entra pela esquerda e sai pela direita, sem emenda.
    final centro = size.width * (-0.8 + 2.8 * t);
    final meia = size.width * 0.45;
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(centro - meia, 0),
          Offset(centro + meia, meia * 0.7),
          [nada, cores.feixe, nada],
          const [0, 0.5, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _PintorLuz old) => old.cores != cores;
}

/// Um lado do cartão de saldo: seta, rótulo e valor.
class ColunaSaldo {
  const ColunaSaldo({
    required this.rotulo,
    required this.valor,
    required this.entrada,
    required this.onTap,
    this.detalhe,
  });
  final String rotulo;

  /// Já formatado; o cartão aplica a máscara.
  final String valor;
  final bool entrada;
  final VoidCallback onTap;
  final String? detalhe;
}

/// Saldo em destaque, com o botão de ocultar valores e duas colunas.
class CartaoSaldo extends StatelessWidget {
  const CartaoSaldo({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.negativo,
    required this.colunas,
    this.complemento,
    this.rodape,
    this.onTap,
  });
  final String rotulo;
  final String valor;
  final bool negativo;
  final List<ColunaSaldo> colunas;

  /// Linha abaixo do valor ("Saldo anterior ...").
  final String? complemento;
  final Widget? rodape;

  /// Toque no saldo.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final valores = EscopoValores.of(context);
    final rotuloEstilo = Tipo.secundario.copyWith(fontWeight: FontWeight.w600);
    final grande = MediaQuery.textScalerOf(context).scale(16) > 22;
    final lados = [
      for (var i = 0; i < colunas.length; i++)
        _Lado(coluna: colunas[i], seta: i == colunas.length - 1),
    ];
    return CartaoLuz(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              MergeSemantics(
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Espaco.tela,
                      Espaco.tela,
                      Espaco.tela,
                      Espaco.x12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Padding(
                            // Deixa livre o canto do botão do olho.
                            padding: const EdgeInsets.only(
                              right: alturaAcao + Espaco.x8,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(rotulo, style: rotuloEstilo),
                            ),
                          ),
                        ),
                        const SizedBox(height: Espaco.x4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.dinheiro(valor),
                            style: Tipo.valor.copyWith(
                              color: negativo ? c.erro : c.texto,
                            ),
                          ),
                        ),
                        if (complemento != null)
                          Text(
                            valores.ocultos ? 'Valores ocultos' : complemento!,
                            style: Tipo.secundario,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: Espaco.x16,
                right: Espaco.x16,
                child: IconButton(
                  onPressed: valores.alternar,
                  tooltip: valores.ocultos
                      ? 'Mostrar valores'
                      : 'Ocultar valores',
                  style: IconButton.styleFrom(
                    side: BorderSide(color: c.bordaControle),
                  ),
                  icon: Icon(
                    valores.ocultos
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 22,
                    color: c.texto,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espaco.tela),
            child: Divider(color: c.destaqueBorda),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Espaco.x8,
              vertical: Espaco.x4,
            ),
            child: grande
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: lados,
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < lados.length; i++) ...[
                          if (i > 0)
                            VerticalDivider(
                              width: Espaco.x8,
                              indent: Espaco.x8,
                              endIndent: Espaco.x8,
                              color: c.destaqueBorda,
                            ),
                          Expanded(child: lados[i]),
                        ],
                      ],
                    ),
                  ),
          ),
          ?rodape,
          const SizedBox(height: Espaco.x4),
        ],
      ),
    );
  }
}

class _Lado extends StatelessWidget {
  const _Lado({required this.coluna, required this.seta});
  final ColunaSaldo coluna;

  /// Seta ">" no canto do último lado.
  final bool seta;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final escala = MediaQuery.textScalerOf(context);
    return MergeSemantics(
      child: InkWell(
        onTap: coluna.onTap,
        borderRadius: BorderRadius.circular(Raio.controle),
        child: Padding(
          padding: const EdgeInsets.all(Espaco.x12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      coluna.entrada ? Icons.north_east : Icons.south_east,
                      size: escala.scale(16),
                      color: coluna.entrada ? c.sucesso : c.erro,
                    ),
                  ),
                  const SizedBox(width: Espaco.x4),
                  Flexible(
                    child: Text(
                      coluna.rotulo,
                      style: Tipo.secundario.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Espaco.x4),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.dinheiro(coluna.valor),
                        style: Tipo.corpoForte.copyWith(fontSize: 17),
                      ),
                    ),
                  ),
                  if (seta)
                    const ExcludeSemantics(
                      child: Icon(Icons.chevron_right, size: 20),
                    ),
                ],
              ),
              if (coluna.detalhe != null)
                Text(coluna.detalhe!, style: Tipo.legenda),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ícone dentro de um quadrado arredondado.
class SeloIcone extends StatelessWidget {
  const SeloIcone(this.icone, {super.key, this.cor, this.fundo});

  /// Seta de entrada ou saída das movimentações.
  factory SeloIcone.movimento(BuildContext context, {required bool entrada}) {
    final c = context.cores;
    return SeloIcone(
      entrada ? Icons.north_east : Icons.south_east,
      cor: entrada ? c.sucesso : c.erro,
      fundo: entrada ? c.selecionado : c.neutro,
    );
  }

  final IconData icone;
  final Color? cor;
  final Color? fundo;

  static const lado = 40.0;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(
          color: fundo ?? c.selecionado,
          borderRadius: BorderRadius.circular(Raio.controle),
        ),
        child: Icon(icone, size: 20, color: cor ?? c.acao),
      ),
    );
  }
}

/// Microfone de traço (cápsula, arco e haste), usado em toda a assistente.
class IconeMicrofone extends StatelessWidget {
  const IconeMicrofone({super.key, this.tamanho, this.cor});
  final double? tamanho;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final tema = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(tamanho ?? tema.size ?? 24),
      painter: _PintorMicrofone(cor ?? tema.color ?? context.cores.acao),
    );
  }
}

class _PintorMicrofone extends CustomPainter {
  _PintorMicrofone(this.cor);
  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final traco = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromLTRBR(9, 2, 15, 15, const Radius.circular(3)),
      traco,
    );
    canvas.drawPath(
      Path()
        ..moveTo(19, 10)
        ..lineTo(19, 12)
        ..arcToPoint(const Offset(5, 12), radius: const Radius.circular(7))
        ..lineTo(5, 10),
      traco,
    );
    canvas.drawLine(const Offset(12, 19), const Offset(12, 22), traco);
  }

  @override
  bool shouldRepaint(covariant _PintorMicrofone old) => old.cor != cor;
}

/// Fileira de ações rápidas: círculo com ícone e o nome embaixo. Quando não
/// cabem todas, a fileira rola para o lado.
class AcoesRapidas extends StatelessWidget {
  const AcoesRapidas(this.acoes, {super.key});
  final List<Acao> acoes;

  static const _circulo = 56.0;
  static const _larguraMinima = 65.0;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    // Letra grande alarga cada item (e a fileira passa a rolar).
    final minima =
        MediaQuery.textScalerOf(context).scale(_larguraMinima / 12) * 12;
    return LayoutBuilder(
      builder: (context, limites) {
        final largura = math.max(minima, limites.maxWidth / acoes.length);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in acoes)
                SizedBox(
                  width: largura,
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      // O leitor de tela ouve o nome completo.
                      label: a.texto,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Raio.bloco),
                        onTap: a.onTap,
                        child: Column(
                          children: [
                            Ink(
                              width: _circulo,
                              height: _circulo,
                              decoration: BoxDecoration(
                                color: c.superficie,
                                shape: BoxShape.circle,
                                border: Border.all(color: c.destaqueBorda),
                              ),
                              child: Center(
                                child:
                                    a.desenho ?? Icon(a.icone, color: c.acao),
                              ),
                            ),
                            const SizedBox(height: Espaco.x8),
                            ExcludeSemantics(
                              child: Text(
                                // Uma palavra por linha: "Nova" e o que é.
                                (a.curto ?? a.texto).replaceFirst(' ', '\n'),
                                textAlign: TextAlign.center,
                                style: Tipo.legenda.copyWith(color: c.texto),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
