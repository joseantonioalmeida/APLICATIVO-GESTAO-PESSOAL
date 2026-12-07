import 'package:flutter/material.dart';

/// Cores do aplicativo (docs/DESIGN.md, seção 4). Verde-menta como cor de
/// ação; coral para saída e erro; âmbar para pendência. Estado nunca depende
/// só da cor.
class Paleta extends ThemeExtension<Paleta> {
  const Paleta({
    required this.fundo,
    required this.superficie,
    required this.selecionado,
    required this.neutro,
    required this.texto,
    required this.textoSecundario,
    required this.acao,
    required this.sobreAcao,
    required this.sucesso,
    required this.erro,
    required this.atencao,
    required this.atencaoFundo,
    required this.informacao,
    required this.bordaControle,
    required this.linha,
    required this.trilho,
    required this.destaqueTopo,
    required this.destaqueBase,
    required this.destaqueBorda,
    required this.feixe,
  });

  final Color fundo;
  final Color superficie;

  /// Fundo de item marcado, avatar e ícone de entrada.
  final Color selecionado;

  /// Fundo do ícone de saída.
  final Color neutro;
  final Color texto;
  final Color textoSecundario;
  final Color acao;
  final Color sobreAcao;
  final Color sucesso;
  final Color erro;
  final Color atencao;
  final Color atencaoFundo;
  final Color informacao;

  /// Borda de campos e controles (contraste mínimo de 3:1).
  final Color bordaControle;

  /// Separador decorativo e borda dos blocos.
  final Color linha;

  /// Fundo das barras de progresso.
  final Color trilho;

  /// Degradê do cartão de saldo: canto claro e base.
  final Color destaqueTopo;
  final Color destaqueBase;
  final Color destaqueBorda;

  /// Luz que atravessa o cartão de saldo (já com transparência).
  final Color feixe;

  static const clara = Paleta(
    fundo: Color(0xFFF3F7F5),
    superficie: Color(0xFFFFFFFF),
    selecionado: Color(0xFFDCF1E5),
    neutro: Color(0xFFECF1EE),
    texto: Color(0xFF101513),
    textoSecundario: Color(0xFF47574F),
    acao: Color(0xFF155C39),
    sobreAcao: Color(0xFFFFFFFF),
    sucesso: Color(0xFF155C39),
    erro: Color(0xFFA5392C),
    atencao: Color(0xFF7A5200),
    atencaoFundo: Color(0xFFF8ECD2),
    informacao: Color(0xFF0F5F5A),
    bordaControle: Color(0xFF74877D),
    linha: Color(0xFFDAE5DF),
    trilho: Color(0xFFD3E2DA),
    destaqueTopo: Color(0xFFCDEEDB),
    destaqueBase: Color(0xFFEFF9F3),
    destaqueBorda: Color(0xFFB4DBC4),
    feixe: Color(0xE6FFFFFF),
  );

  static const escura = Paleta(
    fundo: Color(0xFF101513),
    superficie: Color(0xFF18201D),
    selecionado: Color(0xFF243C30),
    neutro: Color(0xFF26332D),
    texto: Color(0xFFF3F8F5),
    textoSecundario: Color(0xFFB3C2BA),
    acao: Color(0xFFA5ECBE),
    sobreAcao: Color(0xFF0B2416),
    sucesso: Color(0xFFA5ECBE),
    erro: Color(0xFFFAC1B4),
    atencao: Color(0xFFEBC98E),
    atencaoFundo: Color(0xFF3C3121),
    informacao: Color(0xFFA9DCD6),
    bordaControle: Color(0xFF6D8379),
    linha: Color(0xFF2C3B34),
    trilho: Color(0xFF33443B),
    destaqueTopo: Color(0xFF2D4838),
    destaqueBase: Color(0xFF1A2C23),
    destaqueBorda: Color(0xFF3C5A48),
    feixe: Color(0x21A5ECBE),
  );

  @override
  Paleta copyWith({Color? superficie}) => superficie == null
      ? this
      : Paleta(
          superficie: superficie,
          fundo: fundo,
          selecionado: selecionado,
          neutro: neutro,
          texto: texto,
          textoSecundario: textoSecundario,
          acao: acao,
          sobreAcao: sobreAcao,
          sucesso: sucesso,
          erro: erro,
          atencao: atencao,
          atencaoFundo: atencaoFundo,
          informacao: informacao,
          bordaControle: bordaControle,
          linha: linha,
          trilho: trilho,
          destaqueTopo: destaqueTopo,
          destaqueBase: destaqueBase,
          destaqueBorda: destaqueBorda,
          feixe: feixe,
        );

  @override
  Paleta lerp(Paleta? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

extension CoresDoTema on BuildContext {
  Paleta get cores => Theme.of(this).extension<Paleta>()!;
}

/// Escala de texto. Sem cor: o texto herda a do tema (claro ou escuro).
/// Pesos usados: 400, 600 e 700.
class Tipo {
  /// "Olá, José!" no Início.
  static const saudacao = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.15,
  );

  /// Título de cada seção ("Hoje", "Próximas importâncias").
  static const secao = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    height: 1.25,
  );
  static const valor = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.15,
  );
  static const tituloTela = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.2,
  );
  static const titulo = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.3,
  );
  static const corpo = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.35,
  );
  static const corpoForte = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.35,
  );
  static const secundario = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.35,
  );
  static const legenda = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.3,
  );
}

/// Espaçamentos (2, 4, 8, 12, 16, 24, 32) e margem lateral das telas.
class Espaco {
  static const x2 = 2.0;
  static const x4 = 4.0;
  static const x8 = 8.0;
  static const x12 = 12.0;
  static const x16 = 16.0;
  static const x24 = 24.0;
  static const x32 = 32.0;
  static const tela = 20.0;

  /// Folga no fim das listas para o botão do microfone não cobrir conteúdo.
  static const sobBotaoFlutuante = 96.0;
}

class Raio {
  static const selo = 8.0;
  static const controle = 12.0;
  static const bloco = 18.0;

  /// Cartão de saldo com degradê.
  static const destaque = 22.0;
}

/// Altura das ações e menor alvo de toque.
const alturaAcao = 48.0;

class AppTema {
  static ThemeData claro() => _montar(Paleta.clara, Brightness.light);
  static ThemeData escuro() => _montar(Paleta.escura, Brightness.dark);

  static ThemeData _montar(Paleta c, Brightness brilho) {
    final esquema = ColorScheme(
      brightness: brilho,
      primary: c.acao,
      onPrimary: c.sobreAcao,
      primaryContainer: c.selecionado,
      onPrimaryContainer: c.texto,
      secondary: c.acao,
      onSecondary: c.sobreAcao,
      secondaryContainer: c.selecionado,
      onSecondaryContainer: c.texto,
      error: c.erro,
      onError: c.sobreAcao,
      surface: c.superficie,
      onSurface: c.texto,
      onSurfaceVariant: c.textoSecundario,
      surfaceContainerLowest: c.superficie,
      surfaceContainerLow: c.superficie,
      surfaceContainer: c.superficie,
      surfaceContainerHigh: c.superficie,
      surfaceContainerHighest: c.fundo,
      outline: c.bordaControle,
      outlineVariant: c.linha,
      inverseSurface: c.texto,
      onInverseSurface: c.superficie,
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      scaffoldBackgroundColor: c.fundo,
      canvasColor: c.fundo,
      // Realce discreto no toque, no lugar da ondulação.
      splashFactory: NoSplash.splashFactory,
      highlightColor: c.texto.withValues(alpha: 0.08),
    );

    // Todo texto do tema parte da fonte do sistema.
    TextStyle fonte(TextStyle estilo) =>
        base.textTheme.bodyMedium!.merge(estilo);

    // Foco de teclado visível em todos os botões.
    WidgetStateProperty<BorderSide?> borda(BorderSide? normal) =>
        WidgetStateProperty.resolveWith(
          (e) => e.contains(WidgetState.focused)
              ? BorderSide(color: c.texto, width: 2)
              : normal,
        );
    const pilula = WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder());
    const alvo = WidgetStatePropertyAll(Size(alturaAcao, alturaAcao));
    const folga = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: Espaco.tela, vertical: Espaco.x12),
    );
    final textoBotao = WidgetStatePropertyAll(fonte(Tipo.corpoForte));

    return base.copyWith(
      extensions: [c],
      dividerColor: c.linha,
      dividerTheme: DividerThemeData(color: c.linha, space: 1, thickness: 1),
      appBarTheme: AppBarTheme(
        // O fundo só muda quando o conteúdo passa por baixo.
        backgroundColor: WidgetStateColor.resolveWith(
          (e) => e.contains(WidgetState.scrolledUnder) ? c.superficie : c.fundo,
        ),
        foregroundColor: c.texto,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: fonte(Tipo.titulo.copyWith(color: c.texto)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: pilula,
          minimumSize: alvo,
          padding: folga,
          textStyle: textoBotao,
          side: borda(null),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: pilula,
          minimumSize: alvo,
          padding: folga,
          textStyle: textoBotao,
          foregroundColor: WidgetStatePropertyAll(c.acao),
          side: borda(BorderSide(color: c.bordaControle)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: pilula,
          minimumSize: alvo,
          textStyle: textoBotao,
          side: borda(null),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(minimumSize: alvo, side: borda(null)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        hintStyle: fonte(Tipo.corpo.copyWith(color: c.textoSecundario)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.acao,
        selectionColor: c.acao.withValues(alpha: 0.3),
        selectionHandleColor: c.acao,
      ),
      // Só os estilos de ícone e nome: o menu é desenhado pelo app.
      navigationBarTheme: NavigationBarThemeData(
        iconTheme: WidgetStateProperty.resolveWith(
          (e) => IconThemeData(
            size: 24,
            color: e.contains(WidgetState.selected) ? c.acao : c.texto,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (e) => fonte(
            Tipo.legenda.copyWith(
              fontSize: 11,
              fontWeight: e.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: e.contains(WidgetState.selected) ? c.acao : c.texto,
            ),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: c.texto,
        contentTextStyle: fonte(Tipo.secundario.copyWith(color: c.superficie)),
        closeIconColor: c.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Raio.controle),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.superficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Raio.bloco),
        ),
        titleTextStyle: fonte(Tipo.titulo.copyWith(color: c.texto)),
        contentTextStyle: fonte(
          Tipo.secundario.copyWith(color: c.textoSecundario),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.superficie,
        modalBackgroundColor: c.superficie,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: c.bordaControle,
        modalBarrierColor: const Color(0x61000000),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Raio.bloco)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.superficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Raio.controle),
          side: BorderSide(color: c.linha),
        ),
        textStyle: fonte(Tipo.corpo.copyWith(color: c.texto)),
      ),
    );
  }
}
