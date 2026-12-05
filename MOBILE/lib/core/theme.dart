import 'package:flutter/material.dart';

/// Cores do aplicativo (docs/DESIGN.md, seção 4). Uma só cor de ação; as
/// demais são neutras ou de estado. Estado nunca depende só da cor.
class Paleta extends ThemeExtension<Paleta> {
  const Paleta({
    required this.fundo,
    required this.superficie,
    required this.selecionado,
    required this.texto,
    required this.textoSecundario,
    required this.acao,
    required this.sobreAcao,
    required this.sucesso,
    required this.erro,
    required this.atencao,
    required this.informacao,
    required this.bordaControle,
    required this.linha,
  });

  final Color fundo;
  final Color superficie;
  final Color selecionado;
  final Color texto;
  final Color textoSecundario;
  final Color acao;
  final Color sobreAcao;
  final Color sucesso;
  final Color erro;
  final Color atencao;
  final Color informacao;

  /// Borda de campos e controles (contraste mínimo de 3:1).
  final Color bordaControle;

  /// Separador decorativo.
  final Color linha;

  static const clara = Paleta(
    fundo: Color(0xFFF2F3F5),
    superficie: Color(0xFFFFFFFF),
    selecionado: Color(0xFFE3EEE6),
    texto: Color(0xFF16181C),
    textoSecundario: Color(0xFF555B66),
    acao: Color(0xFF0F4D25),
    sobreAcao: Color(0xFFFFFFFF),
    sucesso: Color(0xFF1B6E3A),
    erro: Color(0xFFB3261E),
    atencao: Color(0xFF8A5300),
    informacao: Color(0xFF1D5C99),
    bordaControle: Color(0xFF868C96),
    linha: Color(0xFFD9DCE1),
  );

  static const escura = Paleta(
    fundo: Color(0xFF101214),
    superficie: Color(0xFF1A1D21),
    selecionado: Color(0xFF203328),
    texto: Color(0xFFECEEF1),
    textoSecundario: Color(0xFFA8AEB8),
    acao: Color(0xFF86D3A0),
    sobreAcao: Color(0xFF06210F),
    sucesso: Color(0xFF7FCF98),
    erro: Color(0xFFFF9C92),
    atencao: Color(0xFFE8B563),
    informacao: Color(0xFF8FC1F2),
    bordaControle: Color(0xFF737B87),
    linha: Color(0xFF2C3137),
  );

  @override
  Paleta copyWith() => this;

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
  static const valor = TextStyle(
    fontSize: 32,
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
  static const bloco = 14.0;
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
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.superficie,
        foregroundColor: c.acao,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: CircleBorder(side: BorderSide(color: c.bordaControle)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        hintStyle: fonte(Tipo.corpo.copyWith(color: c.textoSecundario)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.acao,
        selectionColor: c.acao.withValues(alpha: 0.3),
        selectionHandleColor: c.acao,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.superficie,
        elevation: 0,
        height: 68,
        indicatorColor: c.selecionado,
        labelPadding: const EdgeInsets.only(top: Espaco.x4),
        iconTheme: WidgetStateProperty.resolveWith(
          (e) => IconThemeData(
            size: 24,
            color: e.contains(WidgetState.selected)
                ? c.acao
                : c.textoSecundario,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (e) => fonte(
            Tipo.legenda.copyWith(
              fontSize: 11,
              fontWeight: e.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: e.contains(WidgetState.selected)
                  ? c.acao
                  : c.textoSecundario,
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
