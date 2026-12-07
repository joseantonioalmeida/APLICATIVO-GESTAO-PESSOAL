// Vidro líquido: só em barras e menus.
//
// Como no Liquid Glass da Apple: a borda funciona como lente (o fundo dobra),
// há um filete de reflexo e o material ajusta a luminosidade do que está atrás
// para o texto continuar legível. Onde o aparelho não roda o shader, fica o
// vidro fosco simples.
//
// Duas regras: nunca em conteúdo (cartões, listas, formulários, detalhes) e
// nunca vidro sobre vidro. A segunda é garantida aqui: um [Vidro] dentro de
// outro é erro, e quando um menu ou painel abre por cima, os vidros de trás
// ficam sólidos.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// Cor que tinge o vidro. [acao] é só para o botão principal.
enum TomVidro { superficie, fundo, acao }

/// Onde passa o filete de luz.
enum FileteVidro { contorno, topo, base }

/// Receita do vidro líquido: tinta e ajuste de luminosidade do fundo
/// (multiplica e soma).
typedef Receita = ({Color tinta, double multiplica, double soma});

class Vidro extends StatelessWidget {
  const Vidro({
    super.key,
    required this.child,
    this.raio = BorderRadius.zero,
    this.tom = TomVidro.superficie,
    this.filete = FileteVidro.contorno,
    this.flutuante = false,
    this.espesso = false,
    this.surgir = false,
  });
  final Widget child;
  final BorderRadius raio;
  final TomVidro tom;
  final FileteVidro filete;

  /// Solto sobre a tela: ganha uma sombra suave.
  final bool flutuante;

  /// Peça grande (menu, painel): como um vidro mais grosso, desfoca mais e
  /// refrata numa borda mais larga.
  final bool espesso;

  /// Surge ganhando refração junto com a transição da tela (nos avisos), em
  /// vez de esmaecer.
  final bool surgir;

  static ui.FragmentProgram? _programa;

  /// Lê o shader uma vez, ao abrir o app. Sem ele (ou sem suporte no
  /// aparelho) vale o vidro fosco.
  static Future<void> carregar() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _programa = await ui.FragmentProgram.fromAsset(
        'shaders/vidro_liquido.frag',
      );
    } on Object catch (e) {
      debugPrint('Vidro líquido indisponível: $e');
    }
  }

  static bool _escuro(Paleta c) => c.fundo.computeLuminance() < 0.5;

  /// Tinta do vidro fosco: garante a leitura sobre qualquer coisa que passe
  /// por baixo (conferido em test/tema_test.dart). [espesso] é o dos painéis,
  /// que têm texto corrido.
  static Color tinta(Paleta c, TomVidro tom, {bool espesso = false}) {
    if (espesso) return c.superficie.withValues(alpha: 0.90);
    return switch (tom) {
      TomVidro.superficie => c.superficie.withValues(
        alpha: _escuro(c) ? 0.68 : 0.64,
      ),
      TomVidro.fundo => c.fundo.withValues(alpha: 0.74),
      TomVidro.acao => c.acao.withValues(alpha: 0.86),
    };
  }

  /// Vidro líquido: o miolo é bem mais transparente que o fosco, porque antes
  /// o fundo é escurecido (tema escuro) ou clareado (tema claro). A borda
  /// fica limpa; o shader cuida disso.
  static Receita receita(Paleta c, TomVidro tom, {bool espesso = false}) {
    if (tom == TomVidro.acao) {
      return (
        tinta: c.acao.withValues(alpha: 0.78),
        multiplica: 1.0,
        soma: 0.0,
      );
    }
    final base = tom == TomVidro.fundo ? c.fundo : c.superficie;
    if (_escuro(c)) {
      return espesso
          ? (tinta: base.withValues(alpha: 0.52), multiplica: 0.44, soma: 0.03)
          : (tinta: base.withValues(alpha: 0.28), multiplica: 0.52, soma: 0.04);
    }
    return espesso
        ? (tinta: base.withValues(alpha: 0.55), multiplica: 0.30, soma: 0.70)
        : (tinta: base.withValues(alpha: 0.26), multiplica: 0.44, soma: 0.56);
  }

  /// Deixa as cores de trás um pouco mais vivas, como vidro de verdade.
  static const _saturacao = ColorFilter.matrix(<double>[
    1.4, -0.36, -0.04, 0, 0, //
    -0.11, 1.15, -0.04, 0, 0, //
    -0.11, -0.36, 1.47, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  static ui.ImageFilter _desfoque(double sigma) =>
      ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: .mirror);

  @override
  Widget build(BuildContext context) {
    assert(
      context.findAncestorWidgetOfExactType<Vidro>() == null,
      'Vidro sobre vidro: use uma superfície sólida aqui dentro.',
    );
    final c = context.cores;
    final rota = ModalRoute.of(context);
    // Sólido com alto contraste ligado ou com algo aberto por cima.
    // Só quem está coberto: o que está se fechando continua de vidro.
    final solido =
        MediaQuery.highContrastOf(context) ||
        VidrosCobertos.de(context) ||
        (!(ModalRoute.isCurrentOf(context) ?? true) &&
            rota?.animation?.status != AnimationStatus.reverse);
    final programa = _programa;
    final liquido =
        !solido && programa != null && filete == FileteVidro.contorno;

    final cor = tinta(c, tom, espesso: espesso);
    final corpo = Stack(
      fit: StackFit.passthrough,
      children: [
        if (liquido) ...[
          // Dois filtros lado a lado (e não um dentro do outro): o segundo lê
          // a tela inteira, já com o primeiro aplicado.
          Positioned.fill(
            child: BackdropFilter(
              filter: _desfoque(espesso ? 12 : 3),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: _Lente(
              programa: programa,
              receita: receita(c, tom, espesso: espesso),
              raio: raio.topLeft.x,
              faixa: espesso ? 30 : 20,
              forca: espesso ? 34 : 24,
              brilho: _escuro(c) ? 0.55 : 0.85,
              presenca: surgir ? rota?.animation : null,
              densidade: MediaQuery.devicePixelRatioOf(context),
              // A peça se move com a transição da tela: redesenha junto.
              repinta: Listenable.merge([
                rota?.animation,
                rota?.secondaryAnimation,
              ]),
            ),
          ),
        ] else ...[
          Positioned.fill(
            // Sem desfoque quando sólido: não há o que ver, e poupa o
            // aparelho.
            child: BackdropFilter(
              enabled: !solido,
              filter: ui.ImageFilter.compose(
                outer: _saturacao,
                inner: _desfoque(18),
              ),
              child: ColoredBox(
                color: solido ? cor.withValues(alpha: 1) : cor,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _Filete(c, raio, filete)),
            ),
          ),
        ],
        // Com chave: trocar de modo não pode apagar o que está aqui dentro.
        KeyedSubtree(key: const ValueKey('conteudo'), child: child),
      ],
    );
    final recortado = ClipRRect(borderRadius: raio, child: corpo);
    if (!flutuante) return recortado;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: raio,
        boxShadow: [
          const BoxShadow(
            color: Color(0x47000000),
            blurRadius: 28,
            offset: Offset(0, 10),
            blurStyle: BlurStyle.outer,
          ),
          // A luz que atravessa o vidro e sai do lado oposto.
          BoxShadow(
            color: Colors.white.withValues(alpha: _escuro(c) ? 0.07 : 0.45),
            blurRadius: 10,
            offset: const Offset(2, 3),
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: recortado,
    );
  }
}

/// Camada que roda o shader sobre o que já foi desenhado atrás da peça.
class _Lente extends LeafRenderObjectWidget {
  const _Lente({
    required this.programa,
    required this.receita,
    required this.raio,
    required this.faixa,
    required this.forca,
    required this.brilho,
    required this.densidade,
    required this.repinta,
    required this.presenca,
  });
  final Animation<double>? presenca;
  final ui.FragmentProgram programa;
  final Receita receita;
  final double raio, faixa, forca, brilho, densidade;
  final Listenable repinta;

  @override
  _PinturaDaLente createRenderObject(BuildContext context) =>
      _PinturaDaLente(this);

  @override
  void updateRenderObject(BuildContext context, _PinturaDaLente render) =>
      render.peca = this;
}

class _PinturaDaLente extends RenderBox {
  _PinturaDaLente(this._peca) : _shader = _peca.programa.fragmentShader();

  final ui.FragmentShader _shader;
  _Lente _peca;

  set peca(_Lente nova) {
    if (attached) {
      _peca.repinta.removeListener(markNeedsPaint);
      nova.repinta.addListener(markNeedsPaint);
    }
    _peca = nova;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _peca.repinta.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _peca.repinta.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final dpr = _peca.densidade;
    final origem = localToGlobal(Offset.zero) * dpr;
    final fim = localToGlobal(size.bottomRight(Offset.zero)) * dpr;
    final tinta = _peca.receita.tinta;
    // Os índices 0 e 1 (tamanho da tela) são preenchidos pelo motor.
    final valores = [
      origem.dx,
      origem.dy,
      fim.dx - origem.dx,
      fim.dy - origem.dy,
      _peca.raio * dpr,
      _peca.faixa * dpr,
      _peca.forca * dpr,
      tinta.r,
      tinta.g,
      tinta.b,
      tinta.a,
      _peca.receita.multiplica,
      _peca.receita.soma,
      _peca.brilho,
      dpr,
      Curves.easeOut.transform(_peca.presenca?.value ?? 1),
    ];
    for (var i = 0; i < valores.length; i++) {
      _shader.setFloat(i + 2, valores[i]);
    }
    final camada = (layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    camada.filter = ui.ImageFilter.shader(_shader);
    context.pushLayer(camada, (_, _) {}, offset);
    layer = camada;
  }
}

/// Reflexo na borda: claro em cima, discreto embaixo.
class _Filete extends CustomPainter {
  _Filete(this.cores, this.raio, this.onde);
  final Paleta cores;
  final BorderRadius raio;
  final FileteVidro onde;

  @override
  void paint(Canvas canvas, Size size) {
    final escuro = cores.fundo.computeLuminance() < 0.5;
    final traco = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (onde != FileteVidro.contorno) {
      final y = onde == FileteVidro.topo ? 0.5 : size.height - 0.5;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        traco..color = cores.linha,
      );
      return;
    }
    final area = (Offset.zero & size).deflate(0.5);
    traco.shader = ui.Gradient.linear(
      area.topLeft,
      area.bottomRight,
      [
        Colors.white.withValues(alpha: escuro ? 0.30 : 1),
        cores.bordaControle.withValues(alpha: escuro ? 0.25 : 0.20),
        Colors.white.withValues(alpha: escuro ? 0.14 : 0.80),
      ],
      const [0, 0.55, 1],
    );
    canvas.drawRRect(raio.toRRect(area), traco);
  }

  @override
  bool shouldRepaint(covariant _Filete old) =>
      old.cores != cores || old.raio != raio || old.onde != onde;
}

/// Barra do topo sem placa nem linha: o conteúdo passa por baixo e vai se
/// dissolvendo no fundo (o "scroll edge effect" da Apple).
PreferredSizeWidget barraDoTopo(
  BuildContext context, {
  Widget? leading,
  required Widget titulo,
}) {
  final tema = Theme.of(context);
  final fundo = context.cores.fundo;
  final solido = MediaQuery.highContrastOf(context);
  return AppBar(
    automaticallyImplyLeading: false,
    leading: leading,
    title: titulo,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    // Com fundo transparente o Flutter não acerta os ícones sozinho.
    systemOverlayStyle: tema.brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark,
    flexibleSpace: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            fundo,
            fundo.withValues(alpha: solido ? 1 : 0.94),
            fundo.withValues(alpha: solido ? 1 : 0),
          ],
          stops: const [0, 0.72, 1],
        ),
      ),
      child: const SizedBox.expand(),
    ),
  );
}

/// [base] somada ao espaço ocupado pelas barras de vidro, para que o primeiro
/// e o último item não fiquem escondidos embaixo delas.
EdgeInsets comBarras(BuildContext context, EdgeInsets base) {
  final barras = MediaQuery.paddingOf(context);
  return base.copyWith(
    top: base.top + barras.top,
    bottom: base.bottom + barras.bottom,
  );
}

/// "Puxar para atualizar" com o indicador abaixo da barra do topo.
class PuxarParaAtualizar extends StatelessWidget {
  const PuxarParaAtualizar({
    super.key,
    required this.onRefresh,
    required this.child,
  });
  final RefreshCallback onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => RefreshIndicator(
      onRefresh: onRefresh,
      edgeOffset: MediaQuery.paddingOf(context).top,
      child: child,
    ),
  );
}

/// Menu "⋮" em vidro.
class MenuDeOpcoes extends StatelessWidget {
  const MenuDeOpcoes({
    super.key,
    required this.dica,
    required this.opcoes,
    required this.onSelected,
  });
  final String dica;

  /// (valor, texto) de cada opção.
  final List<(String, String)> opcoes;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: dica,
    // Surge inteiro: dentro de um esmaecimento o vidro ficaria preto.
    popUpAnimationStyle: AnimationStyle.noAnimation,
    icon: Icon(Icons.more_vert, color: context.cores.textoSecundario),
    onSelected: onSelected,
    color: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    shadowColor: Colors.transparent,
    elevation: 0,
    menuPadding: EdgeInsets.zero,
    // A borda é a do próprio vidro.
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Raio.bloco),
    ),
    itemBuilder: (_) => [_EntradaDeVidro(opcoes)],
  );
}

/// Todas as opções numa única placa de vidro.
class _EntradaDeVidro extends PopupMenuEntry<String> {
  const _EntradaDeVidro(this.opcoes);
  final List<(String, String)> opcoes;

  @override
  double get height => kMinInteractiveDimension * opcoes.length;

  @override
  bool represents(String? value) => false;

  @override
  State<_EntradaDeVidro> createState() => _EntradaDeVidroState();
}

class _EntradaDeVidroState extends State<_EntradaDeVidro> {
  @override
  Widget build(BuildContext context) => Vidro(
    raio: BorderRadius.circular(Raio.bloco),
    flutuante: true,
    espesso: true,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (valor, texto) in widget.opcoes)
            MergeSemantics(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: () => Navigator.pop(context, valor),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: kMinInteractiveDimension,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Espaco.x16,
                        vertical: Espaco.x12,
                      ),
                      child: Text(texto, style: Tipo.corpo),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Luz que nasce sob o dedo e se espalha pela peça, como o vidro da Apple ao
/// ser tocado.
class BrilhoDoToque extends StatefulWidget {
  const BrilhoDoToque({super.key, required this.child});
  final Widget child;

  @override
  State<BrilhoDoToque> createState() => _BrilhoDoToqueState();
}

class _BrilhoDoToqueState extends State<BrilhoDoToque>
    with SingleTickerProviderStateMixin {
  late final _forca = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    reverseDuration: const Duration(milliseconds: 420),
  );
  Offset _ponto = Offset.zero;

  void _soltar(PointerEvent _) => _forca.reverse();

  @override
  void dispose() {
    _forca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (MediaQuery.disableAnimationsOf(context)) return;
      _ponto = e.localPosition;
      _forca.forward();
    },
    onPointerUp: _soltar,
    onPointerCancel: _soltar,
    child: CustomPaint(
      foregroundPainter: _Luz(_forca, () => _ponto),
      child: widget.child,
    ),
  );
}

class _Luz extends CustomPainter {
  _Luz(this.forca, this.ponto) : super(repaint: forca);
  final Animation<double> forca;
  final Offset Function() ponto;

  @override
  void paint(Canvas canvas, Size size) {
    final f = forca.value;
    if (f == 0) return;
    final raio = 40 + 60 * f;
    canvas.drawCircle(
      ponto(),
      raio,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(ponto(), raio, [
          Colors.white.withValues(alpha: 0.14 * f),
          const Color(0x00FFFFFF),
        ]),
    );
  }

  @override
  bool shouldRepaint(covariant _Luz old) => false;
}

/// Avisa os vidros de baixo que há uma camada por cima que não é uma rota (o
/// aviso de atualização): ficam sólidos.
class VidrosCobertos extends InheritedWidget {
  const VidrosCobertos({
    super.key,
    required this.cobertos,
    required super.child,
  });
  final bool cobertos;

  static bool de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VidrosCobertos>()?.cobertos ??
      false;

  @override
  bool updateShouldNotify(VidrosCobertos old) => cobertos != old.cobertos;
}

/// Escurecimento atrás de painéis e avisos: leve, para o vidro ter o que
/// mostrar.
const veuDoVidro = Color(0x61000000);

/// A placa de vidro de painéis e avisos. Por dentro, as superfícies viram
/// preenchimentos translúcidos: cor sobre o vidro, nunca outro vidro.
class PlacaDeVidro extends StatelessWidget {
  const PlacaDeVidro({super.key, required this.child, this.surgir = false});
  final Widget child;
  final bool surgir;

  static const raio = 34.0;

  @override
  Widget build(BuildContext context) => Vidro(
    raio: BorderRadius.circular(raio),
    flutuante: true,
    espesso: true,
    surgir: surgir,
    child: Builder(
      builder: (context) {
        final tema = Theme.of(context);
        final c = context.cores;
        return Theme(
          data: tema.copyWith(
            extensions: [
              c.copyWith(superficie: c.superficie.withValues(alpha: 0.45)),
            ],
          ),
          child: Material(type: MaterialType.transparency, child: child),
        );
      },
    ),
  );
}

/// Aviso (confirmação) em vidro. Surge encolhendo até o tamanho, sem esmaecer.
Future<R?> mostrarAviso<R>(
  BuildContext context, {
  required WidgetBuilder construir,
}) => showGeneralDialog<R>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: veuDoVidro,
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 260),
  pageBuilder: (ctx, _, _) => SafeArea(child: Builder(builder: construir)),
  transitionBuilder: (_, animacao, _, filho) => ScaleTransition(
    scale: Tween(
      begin: 1.08,
      end: 1.0,
    ).animate(CurvedAnimation(parent: animacao, curve: Curves.easeOutCubic)),
    child: filho,
  ),
);

class AvisoDeVidro extends StatelessWidget {
  const AvisoDeVidro({
    super.key,
    required this.titulo,
    this.conteudo,
    required this.botoes,
  });
  final String titulo;
  final Widget? conteudo;
  final List<Widget> botoes;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).dialogTheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(Espaco.x24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: PlacaDeVidro(
          surgir: true,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Espaco.x24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  namesRoute: true,
                  header: true,
                  child: Text(titulo, style: estilos.titleTextStyle),
                ),
                if (conteudo != null) ...[
                  const SizedBox(height: Espaco.x12),
                  DefaultTextStyle.merge(
                    style: estilos.contentTextStyle,
                    child: conteudo!,
                  ),
                ],
                if (botoes.isNotEmpty) const SizedBox(height: Espaco.x24),
                for (var i = 0; i < botoes.length; i++) ...[
                  if (i > 0) const SizedBox(height: Espaco.x12),
                  botoes[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
