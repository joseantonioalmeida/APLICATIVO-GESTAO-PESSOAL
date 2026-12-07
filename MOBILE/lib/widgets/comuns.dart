import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/formatadores.dart';
import '../core/theme.dart';
import '../data/cliente_api.dart' show mensagemSemConexao;
import '../models/modelos.dart';
import '../state/app_scope.dart';
import 'blocos.dart';
import 'vidro.dart';

export 'blocos.dart';
export 'destaque.dart';
export 'vidro.dart';

// ---------------------------------------------------------------------------
// Campos de formulário
// ---------------------------------------------------------------------------

/// Rótulo acima de um campo.
class Rotulo extends StatelessWidget {
  const Rotulo(
    this.texto, {
    super.key,
    this.contador,
    this.obrigatorio = false,
  });
  final String texto;
  final String? contador;
  final bool obrigatorio;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Espaco.x8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              obrigatorio ? '$texto *' : texto,
              style: Tipo.secundario.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (contador != null)
            Text(
              contador!,
              style: Tipo.legenda.copyWith(
                color: context.cores.textoSecundario,
              ),
            ),
        ],
      ),
    );
  }
}

/// Mensagem de erro/ajuda exibida logo abaixo de um campo.
class TextoAjuda extends StatelessWidget {
  const TextoAjuda(this.texto, {super.key, this.erro = false});
  final String texto;
  final bool erro;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Espaco.x4),
      child: Semantics(
        liveRegion: erro,
        child: erro
            ? Situacao(texto, Tom.erro, estilo: Tipo.secundario)
            : Text(
                texto,
                style: Tipo.secundario.copyWith(
                  color: context.cores.textoSecundario,
                ),
              ),
      ),
    );
  }
}

/// Caixa de campo: borda visível, mais forte com foco ou erro. Com [onTap],
/// funciona como botão (toque, Tab e Enter).
class CaixaCampo extends StatefulWidget {
  const CaixaCampo({
    super.key,
    required this.child,
    this.erro = false,
    this.onTap,
    this.altura = 52,
    this.padding = const EdgeInsets.only(left: Espaco.x16),
    this.rotuloAcessivel,
  });
  final Widget child;
  final bool erro;
  final VoidCallback? onTap;
  final double altura;
  final EdgeInsets padding;
  final String? rotuloAcessivel;

  @override
  State<CaixaCampo> createState() => _CaixaCampoState();
}

class _CaixaCampoState extends State<CaixaCampo> {
  bool _foco = false;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final cor = widget.erro ? c.erro : (_foco ? c.acao : c.bordaControle);
    final conteudo = Container(
      constraints: BoxConstraints(minHeight: widget.altura),
      padding: widget.padding,
      alignment: Alignment.centerLeft,
      child: widget.child,
    );
    final caixa = Material(
      color: c.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raio.controle),
        side: BorderSide(color: cor, width: widget.erro || _foco ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.onTap == null
          ? conteudo
          : InkWell(onTap: widget.onTap, child: conteudo),
    );
    final comFoco = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (f) => setState(() => _foco = f),
      child: caixa,
    );
    if (widget.onTap == null) return comFoco;
    return Semantics(
      container: true,
      button: true,
      label: widget.rotuloAcessivel,
      child: comFoco,
    );
  }
}

class CampoTexto extends StatelessWidget {
  const CampoTexto({
    super.key,
    this.rotulo,
    this.dica,
    this.controller,
    this.icone,
    this.sufixo,
    this.obscuro = false,
    this.teclado,
    this.erro,
    this.onChanged,
    this.linhas = 1,
    this.maxCaracteres,
    this.formatadores,
    this.acao,
    this.onSubmitted,
    this.contador,
    this.obrigatorio = false,
    this.focusNode,
    this.autofillHints,
    this.capitalizacao = TextCapitalization.none,
    this.alturaCampo = 52,
    this.ajuda,
  });

  final String? rotulo;
  final String? dica;
  final TextEditingController? controller;
  final IconData? icone;
  final Widget? sufixo;
  final bool obscuro;
  final TextInputType? teclado;
  final String? erro;
  final ValueChanged<String>? onChanged;
  final int linhas;
  final int? maxCaracteres;
  final List<TextInputFormatter>? formatadores;
  final TextInputAction? acao;
  final ValueChanged<String>? onSubmitted;
  final String? contador;
  final bool obrigatorio;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;
  final TextCapitalization capitalizacao;
  final double alturaCampo;

  /// Exemplo ou formato, abaixo do campo (nunca cinza dentro dele).
  final String? ajuda;

  @override
  Widget build(BuildContext context) {
    final multilinha = linhas > 1;
    final c = context.cores;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rotulo != null)
          ExcludeSemantics(
            child: Rotulo(
              rotulo!,
              contador: contador,
              obrigatorio: obrigatorio,
            ),
          ),
        CaixaCampo(
          erro: erro != null,
          altura: alturaCampo,
          child: Row(
            crossAxisAlignment: multilinha
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (icone != null) ...[
                Padding(
                  padding: EdgeInsets.only(top: multilinha ? 12 : 0),
                  child: Icon(icone, size: 20, color: c.textoSecundario),
                ),
                const SizedBox(width: Espaco.x12),
              ],
              Expanded(
                child: Semantics(
                  label: rotulo == null
                      ? null
                      : (obrigatorio ? '$rotulo, obrigatório' : rotulo),
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    obscureText: obscuro,
                    keyboardType: multilinha
                        ? TextInputType.multiline
                        : teclado,
                    textInputAction: acao,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    minLines: linhas,
                    maxLines: multilinha ? linhas + 2 : 1,
                    maxLength: maxCaracteres,
                    inputFormatters: formatadores,
                    autofillHints: autofillHints,
                    textCapitalization: capitalizacao,
                    style: Tipo.corpo.copyWith(color: c.texto),
                    decoration: InputDecoration(
                      hintText: dica,
                      hintMaxLines: 2,
                      border: InputBorder.none,
                      counterText: '',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        vertical: multilinha ? 10 : 14,
                      ),
                    ),
                  ),
                ),
              ),
              sufixo ?? const SizedBox(width: Espaco.x16),
            ],
          ),
        ),
        if (erro != null)
          TextoAjuda(erro!, erro: true)
        else if (ajuda != null)
          TextoAjuda(ajuda!),
      ],
    );
  }
}

class CampoSenha extends StatefulWidget {
  const CampoSenha({
    super.key,
    required this.rotulo,
    required this.controller,
    this.icone,
    this.erro,
    this.onChanged,
    this.acao,
    this.onSubmitted,
    this.ajuda,
  });
  final String? ajuda;
  final String rotulo;
  final TextEditingController controller;
  final IconData? icone;
  final String? erro;
  final ValueChanged<String>? onChanged;
  final TextInputAction? acao;
  final ValueChanged<String>? onSubmitted;

  @override
  State<CampoSenha> createState() => _CampoSenhaState();
}

class _CampoSenhaState extends State<CampoSenha> {
  bool _visivel = false;

  @override
  Widget build(BuildContext context) {
    final campo = CampoTexto(
      rotulo: widget.rotulo,
      controller: widget.controller,
      icone: widget.icone,
      obscuro: !_visivel,
      erro: widget.erro,
      onChanged: widget.onChanged,
      acao: widget.acao,
      onSubmitted: widget.onSubmitted,
      autofillHints: const [AutofillHints.password],
      sufixo: TextButton(
        onPressed: () => setState(() => _visivel = !_visivel),
        child: Text(_visivel ? 'Ocultar' : 'Mostrar'),
      ),
    );
    // A ajuda dá lugar à mensagem de erro, que já diz o que falta.
    if (widget.ajuda == null || widget.erro != null) return campo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [campo, TextoAjuda(widget.ajuda!)],
    );
  }
}

/// Campo de seleção única com lista em folha inferior.
class CampoSelecao<T> extends StatelessWidget {
  const CampoSelecao({
    super.key,
    this.rotulo,
    required this.valor,
    required this.opcoes,
    required this.rotuloDe,
    required this.aoEscolher,
    this.dica = 'Selecione',
    this.erro,
    this.obrigatorio = false,
    this.titulo,
    this.aoLimpar,
  });
  final String? rotulo;
  final T? valor;
  final List<T> opcoes;
  final String Function(T) rotuloDe;
  final ValueChanged<T> aoEscolher;
  final String dica;
  final String? erro;
  final bool obrigatorio;
  final String? titulo;
  final VoidCallback? aoLimpar;

  @override
  Widget build(BuildContext context) {
    final suave = context.cores.textoSecundario;
    final texto = valor == null ? dica : rotuloDe(valor as T);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rotulo != null)
          ExcludeSemantics(child: Rotulo(rotulo!, obrigatorio: obrigatorio)),
        CaixaCampo(
          erro: erro != null,
          rotuloAcessivel: rotulo,
          onTap: () async {
            FocusScope.of(context).unfocus();
            final r = await escolherOpcao<T>(
              context,
              titulo: titulo ?? rotulo ?? dica,
              opcoes: opcoes,
              rotuloDe: rotuloDe,
              atual: valor,
            );
            if (r != null) aoEscolher(r);
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  texto,
                  style: Tipo.corpo.copyWith(
                    color: valor == null ? suave : null,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: Espaco.x16),
                child: Icon(Icons.keyboard_arrow_down, size: 20, color: suave),
              ),
            ],
          ),
        ),
        if (erro != null) TextoAjuda(erro!, erro: true),
      ],
    );
  }
}

/// Folha inferior com opções; devolve a escolhida (ou null ao fechar).
Future<T?> escolherOpcao<T>(
  BuildContext context, {
  required String titulo,
  required List<T> opcoes,
  required String Function(T) rotuloDe,
  T? atual,
}) {
  return abrirFolha<T>(
    context,
    titulo: titulo,
    construir: (ctx) => Column(
      children: [
        for (final o in opcoes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            selected: o == atual,
            title: Text(
              rotuloDe(o),
              style: Tipo.corpo.copyWith(
                fontWeight: o == atual ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            trailing: o == atual ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, o),
          ),
      ],
    ),
  );
}

/// Máscara monetária: o usuário digita só números e o campo mostra
/// "1.621,00" (os dois últimos dígitos são os centavos). Aceita até
/// 15 dígitos (trilhões de reais) sem estourar o limite de inteiros.
class MascaraMoeda extends TextInputFormatter {
  static const maxDigitos = 15;

  static String formatar(String digitos) {
    var d = digitos.replaceFirst(RegExp(r'^0+'), '');
    if (d.isEmpty) return '';
    d = d.padLeft(3, '0');
    final inteiro = d.substring(0, d.length - 2);
    final centavos = d.substring(d.length - 2);
    final b = StringBuffer();
    for (var i = 0; i < inteiro.length; i++) {
      if (i > 0 && (inteiro.length - i) % 3 == 0) b.write('.');
      b.write(inteiro[i]);
    }
    return '$b,$centavos';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    var d = novo.text.replaceAll(RegExp(r'\D'), '');
    if (d.length > maxDigitos) d = d.substring(0, maxDigitos);
    final t = formatar(d);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Máscara DD/MM/AAAA.
class MascaraData extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final d = novo.text.replaceAll(RegExp(r'\D'), '');
    final b = StringBuffer();
    for (var i = 0; i < d.length && i < 8; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(d[i]);
    }
    final t = b.toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Campo de data em DD/MM/AAAA, com digitação ou calendário.
class CampoData extends StatelessWidget {
  const CampoData({
    super.key,
    this.rotulo,
    required this.controller,
    this.erro,
    this.onChanged,
    this.primeira,
    this.ultima,
    this.ajuda = 'Dia, mês e ano.',
    this.obrigatorio = false,
    this.comIcone = true,
    this.somenteLeitura = false,
  });
  final String? rotulo;
  final TextEditingController controller;
  final String? erro;
  final ValueChanged<DateTime?>? onChanged;
  final DateTime? primeira;
  final DateTime? ultima;
  final String? ajuda;
  final bool obrigatorio;
  final bool comIcone;
  final bool somenteLeitura;

  Future<void> _abrir(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final atual = Conv.data(controller.text) ?? DateTime.now();
    final r = await showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: primeira ?? DateTime(2000),
      lastDate: ultima ?? DateTime(2100),
      locale: const Locale('pt', 'BR'),
      helpText: rotulo,
    );
    if (r != null) {
      controller.text = Fmt.data(r);
      onChanged?.call(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CampoTexto(
      rotulo: rotulo,
      ajuda: ajuda,
      controller: controller,
      erro: erro,
      obrigatorio: obrigatorio,
      teclado: TextInputType.number,
      formatadores: [MascaraData()],
      onChanged: (t) => onChanged?.call(Conv.data(t)),
      sufixo: comIcone
          ? IconButton(
              tooltip: 'Escolher no calendário',
              onPressed: () => _abrir(context),
              icon: const Icon(Icons.calendar_today_outlined, size: 20),
            )
          : null,
    );
  }
}

/// Campo de horário (HH:MM) que abre o seletor de hora ao tocar.
class CampoHora extends StatelessWidget {
  const CampoHora({
    super.key,
    this.rotulo,
    required this.valor,
    required this.aoEscolher,
    this.erro,
    this.dica = '--:--',
    this.obrigatorio = false,
    this.aoLimpar,
    this.habilitado = true,
    this.minimoExclusivo,
    this.aoRecusar,
  });
  final String? rotulo;
  final int? valor;
  final ValueChanged<int> aoEscolher;

  /// Desabilitado: tocar chama [aoRecusar] com o motivo.
  final bool habilitado;

  /// Só aceita horários estritamente maiores que este (minutos desde 00:00).
  final int? minimoExclusivo;
  final ValueChanged<String>? aoRecusar;
  final String? erro;
  final String dica;
  final bool obrigatorio;
  final VoidCallback? aoLimpar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rotulo != null)
          ExcludeSemantics(child: Rotulo(rotulo!, obrigatorio: obrigatorio)),
        CaixaCampo(
          erro: erro != null,
          rotuloAcessivel: rotulo,
          onTap: () async {
            FocusScope.of(context).unfocus();
            if (!habilitado) {
              aoRecusar?.call('Informe primeiro o horário inicial');
              return;
            }
            final minimo = minimoExclusivo;
            var inicial = valor ?? (minimo != null ? minimo + 60 : 8 * 60);
            if (inicial > 23 * 60 + 59) inicial = 23 * 60 + 59;
            FocusManager.instance.primaryFocus?.unfocus();
            final r = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: inicial ~/ 60, minute: inicial % 60),
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
                child: child!,
              ),
            );
            if (r == null) return;
            final v = r.hour * 60 + r.minute;
            if (minimo != null && v <= minimo) {
              aoRecusar?.call(
                'O horário final deve ser posterior ao horário inicial (${Fmt.hora(minimo)})',
              );
              return;
            }
            aoEscolher(v);
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  valor == null ? dica : Fmt.hora(valor!),
                  style: Tipo.corpo.copyWith(
                    color: valor == null || !habilitado
                        ? context.cores.textoSecundario
                        : null,
                  ),
                ),
              ),
              if (valor != null && aoLimpar != null)
                IconButton(
                  tooltip: 'Limpar horário',
                  onPressed: aoLimpar,
                  icon: const Icon(Icons.close, size: 20),
                ),
            ],
          ),
        ),
        if (erro != null) TextoAjuda(erro!, erro: true),
      ],
    );
  }
}

/// Campo de valor em reais ("R$ 0,00"), com cor opcional para o valor digitado.
class CampoValor extends StatelessWidget {
  const CampoValor({
    super.key,
    this.rotulo,
    required this.controller,
    this.erro,
    this.onChanged,
    this.destaque = false,
    this.corValor,
    this.obrigatorio = false,
  });
  final String? rotulo;
  final TextEditingController controller;
  final String? erro;
  final ValueChanged<String>? onChanged;
  final bool destaque;
  final Color? corValor;
  final bool obrigatorio;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final estilo = destaque
        ? Tipo.tituloTela.copyWith(color: corValor ?? c.texto)
        : Tipo.corpo.copyWith(color: corValor ?? c.texto);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rotulo != null)
          ExcludeSemantics(child: Rotulo(rotulo!, obrigatorio: obrigatorio)),
        CaixaCampo(
          erro: erro != null,
          altura: destaque ? 62 : 52,
          child: Row(
            children: [
              Text('R\$', style: estilo.copyWith(color: c.textoSecundario)),
              const SizedBox(width: Espaco.x8),
              Expanded(
                child: Semantics(
                  label: '${rotulo ?? 'Valor'} em reais',
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [MascaraMoeda()],
                    style: estilo,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (erro != null) TextoAjuda(erro!, erro: true),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Botões e links
// ---------------------------------------------------------------------------

/// Ação principal da tela (uma por tela). Enquanto trabalha, diz o que faz.
class BotaoPrimario extends StatelessWidget {
  const BotaoPrimario({
    super.key,
    required this.texto,
    required this.onPressed,
    this.carregando = false,
    this.textoCarregando = 'Aguarde…',
    this.icone,
  });
  final String texto;
  final VoidCallback? onPressed;
  final bool carregando;
  final String textoCarregando;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    final rotulo = Text(
      carregando ? textoCarregando : texto,
      textAlign: TextAlign.center,
    );
    final aoTocar = carregando ? null : onPressed;
    // Nó de acessibilidade próprio: sem ele o leitor de tela funde o botão
    // ao conteúdo vizinho e não o anuncia como botão.
    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        child: icone == null
            ? FilledButton(onPressed: aoTocar, child: rotulo)
            : FilledButton.icon(
                onPressed: aoTocar,
                icon: Icon(icone, size: 20),
                label: rotulo,
              ),
      ),
    );
  }
}

/// Ação secundária (contorno).
class BotaoSecundario extends StatelessWidget {
  const BotaoSecundario({
    super.key,
    required this.texto,
    required this.onPressed,
    this.icone,
  });
  final String texto;
  final VoidCallback? onPressed;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    final rotulo = Text(texto, textAlign: TextAlign.center);
    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        child: icone == null
            ? OutlinedButton(onPressed: onPressed, child: rotulo)
            : OutlinedButton.icon(
                onPressed: onPressed,
                icon: Icon(icone, size: 20),
                label: rotulo,
              ),
      ),
    );
  }
}

/// Ação que apaga: separada das demais, com ícone e texto.
class BotaoDestrutivo extends StatelessWidget {
  const BotaoDestrutivo({
    super.key,
    required this.texto,
    required this.onPressed,
    this.icone = Icons.delete_outline,
  });
  final String texto;
  final VoidCallback? onPressed;
  final IconData icone;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: context.cores.erro),
        icon: Icon(icone, size: 20),
        label: Text(texto, textAlign: TextAlign.center),
      ),
    ),
  );
}

/// "Texto comum  Link" centralizado no rodapé das telas de autenticação.
class RodapeLink extends StatelessWidget {
  const RodapeLink({
    super.key,
    required this.texto,
    required this.link,
    required this.onTap,
  });
  final String texto;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          Text(
            '$texto ',
            style: Tipo.secundario.copyWith(
              color: context.cores.textoSecundario,
            ),
          ),
          TextButton(onPressed: onTap, child: Text(link)),
        ],
      ),
    );
  }
}

class BotaoVoltar extends StatelessWidget {
  const BotaoVoltar({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Voltar',
    onPressed: onTap ?? () => Navigator.maybePop(context),
    icon: const Icon(Icons.arrow_back),
  );
}

// ---------------------------------------------------------------------------
// Estados
// ---------------------------------------------------------------------------

class EstadoCarregando extends StatelessWidget {
  const EstadoCarregando({super.key, this.altura = 120});
  final double altura;

  @override
  Widget build(BuildContext context) {
    // Altura zero: carrega em silêncio, sem ocupar espaço.
    if (altura == 0) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: altura),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: Espaco.x8),
            Text(
              'Carregando…',
              style: Tipo.secundario.copyWith(
                color: context.cores.textoSecundario,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Moldura comum dos estados de erro e vazio: ícone discreto, título curto,
/// motivo e a ação possível. Sem bloco em volta.
class _Estado extends StatelessWidget {
  const _Estado({
    required this.icone,
    required this.titulo,
    this.porque,
    this.acao,
    this.onAcao,
    this.tom = Tom.neutro,
  });
  final IconData icone;
  final String titulo;
  final String? porque;
  final String? acao;
  final VoidCallback? onAcao;
  final Tom tom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: Espaco.x24,
        horizontal: Espaco.x12,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            ExcludeSemantics(
              child: Icon(icone, color: corDoTom(context, tom), size: 28),
            ),
            const SizedBox(height: Espaco.x8),
            Text(titulo, textAlign: TextAlign.center, style: Tipo.corpoForte),
            if (porque != null) ...[
              const SizedBox(height: Espaco.x4),
              Text(
                porque!,
                textAlign: TextAlign.center,
                style: Tipo.secundario.copyWith(
                  color: context.cores.textoSecundario,
                ),
              ),
            ],
            if (acao != null) ...[
              const SizedBox(height: Espaco.x8),
              TextButton(onPressed: onAcao, child: Text(acao!)),
            ],
          ],
        ),
      ),
    );
  }
}

class EstadoErro extends StatelessWidget {
  const EstadoErro({
    super.key,
    required this.mensagem,
    required this.onTentar,
    this.semConexao = false,
  });
  final String mensagem;
  final VoidCallback onTentar;
  final bool semConexao;

  @override
  Widget build(BuildContext context) => _Estado(
    icone: semConexao ? Icons.wifi_off : Icons.error_outline,
    tom: Tom.erro,
    titulo: semConexao ? 'Sem conexão' : mensagem,
    porque: semConexao ? 'Verifique sua internet e tente de novo.' : null,
    acao: 'Tentar novamente',
    onAcao: onTentar,
  );
}

class EstadoVazio extends StatelessWidget {
  const EstadoVazio({
    super.key,
    required this.mensagem,
    this.porque,
    this.acao,
    this.onAcao,
    this.icone = Icons.inbox_outlined,
  });
  final String mensagem;
  final String? porque;
  final String? acao;
  final VoidCallback? onAcao;
  final IconData icone;

  @override
  Widget build(BuildContext context) => _Estado(
    icone: icone,
    titulo: mensagem,
    porque: porque,
    acao: acao,
    onAcao: onAcao,
  );
}

/// Carrega dados de forma assíncrona com carregamento, erro e nova tentativa.
/// Recarrega automaticamente quando os dados do aplicativo mudam.
/// Rolagem de uma tela feita de blocos que carregam dados.
///
/// Diferente de um [ListView], monta TODOS os filhos e os mantém: um bloco
/// que sai da área visível não é descartado nem consultado de novo na volta
/// (o que fazia a rolagem travar e pular). Use só para poucos blocos; listas
/// longas continuam com [ListView].
class RolagemDeBlocos extends StatelessWidget {
  const RolagemDeBlocos({
    super.key,
    required this.padding,
    required this.children,
  });
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      // Permite "puxar para atualizar" mesmo com pouco conteúdo.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: comBarras(context, padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class BlocoAsync<T> extends StatefulWidget {
  const BlocoAsync({
    super.key,
    required this.carregar,
    required this.construir,
    this.mensagemErro = 'Não foi possível carregar. Tente novamente',
    this.alturaCarregando = 100,
    this.chave,
    this.limparAoMudarChave = false,
  });
  final Future<T> Function() carregar;
  final Widget Function(BuildContext, T) construir;
  final String mensagemErro;
  final double alturaCarregando;

  /// Mudar este valor força um novo carregamento.
  final Object? chave;

  /// Os dados antigos são de outro período: não mostrá-los enquanto carrega.
  final bool limparAoMudarChave;

  @override
  State<BlocoAsync<T>> createState() => _BlocoAsyncState<T>();
}

class _BlocoAsyncState<T> extends State<BlocoAsync<T>> {
  T? _dados;
  bool _temDados = false;
  Object? _erro;
  int _geracao = 0;
  BarramentoDados? _barramento;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = AppScope.of(context).dados;
    if (_barramento != b) {
      _barramento?.removeListener(_recarregar);
      _barramento = b..addListener(_recarregar);
      _recarregar();
    }
  }

  @override
  void didUpdateWidget(BlocoAsync<T> old) {
    super.didUpdateWidget(old);
    if (old.chave != widget.chave) {
      if (widget.limparAoMudarChave) {
        _temDados = false;
        _dados = null;
      }
      _recarregar();
    }
  }

  @override
  void dispose() {
    _barramento?.removeListener(_recarregar);
    super.dispose();
  }

  Future<void> _recarregar() async {
    final g = ++_geracao;
    if (mounted) {
      setState(() {
        _erro = null;
      });
    }
    try {
      final r = await widget.carregar();
      if (!mounted || g != _geracao) return;
      setState(() {
        _dados = r;
        _temDados = true;
      });
    } catch (e) {
      if (!mounted || g != _geracao) return;
      // Os dados que já estavam na tela continuam, com um aviso.
      setState(() => _erro = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final erro = _erro;
    if (!_temDados) {
      if (erro == null) {
        return EstadoCarregando(altura: widget.alturaCarregando);
      }
      return EstadoErro(
        mensagem: widget.mensagemErro,
        semConexao: _semConexao(erro),
        onTentar: _recarregar,
      );
    }
    final conteudo = widget.construir(context, _dados as T);
    if (erro == null) return conteudo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AvisoDesatualizado(
          semConexao: _semConexao(erro),
          onTentar: _recarregar,
        ),
        // Dentro de uma lista rolável a altura é livre; fora dela, o
        // conteúdo ocupa o que sobrar.
        Flexible(child: conteudo),
      ],
    );
  }

  static bool _semConexao(Object e) =>
      e is ErroApp && e.mensagem == mensagemSemConexao;
}

class AvisoDesatualizado extends StatelessWidget {
  const AvisoDesatualizado({
    super.key,
    required this.semConexao,
    required this.onTentar,
  });
  final bool semConexao;
  final VoidCallback onTentar;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: Espaco.x8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Espaco.x8,
        children: [
          Situacao(
            semConexao
                ? 'Sem conexão. Os dados podem estar desatualizados.'
                : 'Não foi possível atualizar. Os dados podem estar '
                      'desatualizados.',
            Tom.atencao,
            icone: semConexao ? Icons.wifi_off : Icons.error_outline,
          ),
          TextButton(
            onPressed: onTentar,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Diálogos e mensagens
// ---------------------------------------------------------------------------

void mostrarMensagem(BuildContext context, String texto, {bool erro = false}) {
  final m = ScaffoldMessenger.of(context);
  final fundo = Theme.of(context).colorScheme.inverseSurface;
  // Sobre o fundo invertido, os ícones usam as cores do outro tema.
  final outra = fundo.computeLuminance() < 0.5 ? Paleta.escura : Paleta.clara;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(
            erro ? Icons.error_outline : Icons.check_circle_outline,
            color: erro ? outra.erro : outra.sucesso,
            size: 20,
          ),
          const SizedBox(width: Espaco.x8),
          Expanded(child: Text(texto)),
        ],
      ),
      // Erro fica mais tempo e pode ser fechado.
      duration: Duration(seconds: erro ? 6 : 3),
      showCloseIcon: erro,
      persist: false,
    ),
  );
}

/// Botões de um aviso: um embaixo do outro, na largura toda e com folga.
/// O padrão do Flutter os empilha colados quando não cabem lado a lado.
List<Widget> acoesDeAviso(List<Widget> botoes) => [
  Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < botoes.length; i++) ...[
        if (i > 0) const SizedBox(height: Espaco.x12),
        botoes[i],
      ],
    ],
  ),
];

/// Diálogo de confirmação. Devolve true se o usuário confirmou.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  String? mensagem,
  required String confirmarTexto,
  String cancelarTexto = 'Cancelar',
  bool perigo = false,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final r = await mostrarAviso<bool>(
    context,
    construir: (ctx) => AvisoDeVidro(
      titulo: titulo,
      conteudo: mensagem == null ? null : Text(mensagem),
      botoes: [
        OutlinedButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelarTexto, textAlign: TextAlign.center),
        ),
        FilledButton(
          style: perigo
              ? FilledButton.styleFrom(backgroundColor: ctx.cores.erro)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmarTexto, textAlign: TextAlign.center),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// "Deseja sair sem salvar...?" com Continuar preenchendo / Descartar alterações.
Future<bool> confirmarDescarte(BuildContext context, String titulo) {
  return confirmar(
    context,
    titulo: titulo,
    confirmarTexto: 'Descartar alterações',
    cancelarTexto: 'Continuar preenchendo',
    perigo: true,
  );
}

/// Envolve um formulário e pergunta antes de sair quando há alterações.
class ProtecaoSaida extends StatefulWidget {
  const ProtecaoSaida({
    super.key,
    required this.alterado,
    required this.pergunta,
    required this.child,
    this.bloqueado = false,
  });
  final bool Function() alterado;
  final String pergunta;
  final Widget child;
  final bool bloqueado;

  @override
  State<ProtecaoSaida> createState() => ProtecaoSaidaState();

  static ProtecaoSaidaState? de(BuildContext context) =>
      context.findAncestorStateOfType<ProtecaoSaidaState>();
}

class ProtecaoSaidaState extends State<ProtecaoSaida> {
  bool _liberado = false;

  /// Sai da tela depois de salvar, sem perguntar.
  void liberar() => _liberado = true;

  /// Tenta sair (botão Cancelar/voltar): pergunta se houver alterações.
  Future<void> tentarSair() async {
    if (widget.bloqueado) return;
    if (!widget.alterado() || _liberado) {
      Navigator.of(context).pop();
      return;
    }
    final descartar = await confirmarDescarte(context, widget.pergunta);
    if (descartar && mounted) {
      _liberado = true;
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) tentarSair();
      },
      child: widget.child,
    );
  }
}

// ---------------------------------------------------------------------------
// Navegação inferior
// ---------------------------------------------------------------------------

/// Nome do botão "+" e título do painel que ele abre.
const rotuloAdicionar = 'Adicionar';

/// Menu de baixo, como no iOS: uma cápsula de vidro com as abas e, à parte, o
/// botão principal.
class BarraNavegacao extends StatefulWidget {
  const BarraNavegacao({
    super.key,
    required this.atual,
    required this.onTap,
    required this.aoAdicionar,
  });
  final Aba atual;
  final ValueChanged<Aba> onTap;
  final VoidCallback aoAdicionar;

  static const _itens = [
    (Aba.inicio, 'Início', Icons.home_outlined, Icons.home_rounded),
    (
      Aba.atividades,
      'Atividades',
      Icons.format_list_bulleted,
      Icons.format_list_bulleted,
    ),
    (
      Aba.financeiro,
      'Financeiro',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet,
    ),
    (Aba.importancias, 'Importâncias', Icons.event_outlined, Icons.event),
  ];

  /// Cantos concêntricos: o de dentro é o de fora menos a folga. Assim o
  /// realce acompanha a curva da cápsula, sem encostar nela nas pontas.
  static const raioDaCapsula = 26.0;
  static const folga = 6.0;
  static const raioDoRealce = raioDaCapsula - folga;

  static const altura = 64.0;

  static const chaveDoRealce = Key('realce-da-aba');
  static const chaveDaCapsula = Key('capsula-das-abas');

  @override
  State<BarraNavegacao> createState() => _BarraNavegacaoState();
}

class _BarraNavegacaoState extends State<BarraNavegacao>
    with SingleTickerProviderStateMixin {
  late final _passo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );
  late int _de = widget.atual.index;

  /// Menor folga somada ao nome para formar a largura de uma aba.
  static const _folgaMinima = 14.0;

  @override
  void didUpdateWidget(BarraNavegacao old) {
    super.didUpdateWidget(old);
    if (old.atual == widget.atual) return;
    _de = old.atual.index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _passo.value = 1;
    } else {
      _passo.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _passo.dispose();
    super.dispose();
  }

  /// Largura de cada nome em negrito (o mais largo), sem ampliação.
  List<double> _larguras(TextStyle estilo) => [
    for (final (_, nome, _, _) in BarraNavegacao._itens)
      () {
        final medida = TextPainter(
          text: TextSpan(text: nome, style: estilo),
          textDirection: TextDirection.ltr,
        )..layout();
        final largura = medida.width;
        medida.dispose();
        return largura;
      }(),
  ];

  /// Divide [total] entre as abas: cada uma recebe o seu nome mais uma folga
  /// igual, e nenhuma fica menor que o alvo de toque.
  static List<double> _vagas(List<double> nomes, double total) {
    final folga = (total - nomes.fold(0.0, (a, b) => a + b)) / nomes.length;
    final vagas = [for (final n in nomes) n + folga];
    final falta = vagas.fold(
      0.0,
      (soma, v) => soma + math.max(0, kMinInteractiveDimension - v),
    );
    if (falta == 0) return vagas;
    final maiores = vagas.where((v) => v >= kMinInteractiveDimension).length;
    return [
      for (final v in vagas)
        v < kMinInteractiveDimension
            ? kMinInteractiveDimension
            : v - falta / maiores,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    // Em tela estreita o "+" e as margens encolhem para os nomes caberem.
    final estreita = MediaQuery.sizeOf(context).width < 340;
    final margem = estreita ? 6.0 : 8.0;
    final botao = estreita ? 56.0 : BarraNavegacao.altura;
    // Navegação por gestos: a barra sobe acima da alça do sistema.
    final base = math.max(8.0, MediaQuery.paddingOf(context).bottom);
    return Padding(
      padding: EdgeInsets.fromLTRB(margem, 0, margem, base),
      child: Row(
        children: [
          Expanded(
            child: Vidro(
              key: BarraNavegacao.chaveDaCapsula,
              raio: BorderRadius.circular(BarraNavegacao.raioDaCapsula),
              flutuante: true,
              child: BrilhoDoToque(
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.all(BarraNavegacao.folga),
                    child: LayoutBuilder(builder: _abas),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: margem),
          // Peça separada: vidro tingido, só para a ação principal.
          Vidro(
            raio: BorderRadius.circular(botao / 2),
            tom: TomVidro.acao,
            flutuante: true,
            child: BrilhoDoToque(
              child: Material(
                type: MaterialType.transparency,
                child: IconButton(
                  tooltip: rotuloAdicionar,
                  onPressed: widget.aoAdicionar,
                  style: IconButton.styleFrom(
                    fixedSize: Size.square(botao),
                    foregroundColor: c.sobreAcao,
                  ),
                  icon: const Icon(Icons.add, size: 30),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _abas(BuildContext context, BoxConstraints limites) {
    final c = context.cores;
    final tema = Theme.of(context);
    final rotulo = tema.textTheme.bodyMedium!.merge(
      tema.navigationBarTheme.labelTextStyle?.resolve({WidgetState.selected}),
    );
    final nomes = _larguras(rotulo);
    final total = limites.maxWidth;
    // A letra cresce com a do aparelho só até onde todos os nomes ainda cabem
    // inteiros; em tela muito estreita, encolhe um pouco.
    double ocupado(double fator) => nomes.fold(
      0.0,
      (soma, n) =>
          soma + math.max(kMinInteractiveDimension, n * fator + _folgaMinima),
    );
    var maximo = 2.0;
    while (maximo > 0.5 && ocupado(maximo) > total) {
      maximo -= 0.01;
    }
    final escala = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: maximo);
    final vagas = _vagas([for (final n in nomes) escala.scale(n)], total);
    double inicio(int i) => vagas.take(i).fold(0.0, (a, b) => a + b);
    final para = widget.atual.index;
    return Stack(
      children: [
        // Realce da aba atual. A borda da frente chega antes da de trás: ele
        // estica e se recolhe, como uma gota. É só cor, não é outro vidro.
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _passo,
            builder: (context, _) {
              final frente = Curves.easeOutCubic.transform(_passo.value);
              final atras = Curves.easeInOutCubic.transform(_passo.value);
              final direita = para >= _de;
              final esquerdaX = ui.lerpDouble(
                inicio(_de),
                inicio(para),
                direita ? atras : frente,
              )!;
              final direitaX = ui.lerpDouble(
                inicio(_de) + vagas[_de],
                inicio(para) + vagas[para],
                direita ? frente : atras,
              )!;
              return Stack(
                children: [
                  Positioned(
                    left: esquerdaX,
                    width: direitaX - esquerdaX,
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      key: BarraNavegacao.chaveDoRealce,
                      decoration: BoxDecoration(
                        color: c.selecionado.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(
                          BarraNavegacao.raioDoRealce,
                        ),
                        border: Border.all(color: c.destaqueBorda),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < BarraNavegacao._itens.length; i++)
              SizedBox(
                width: vagas[i],
                child: _aba(context, i, escala, rotulo),
              ),
          ],
        ),
      ],
    );
  }

  Widget _aba(BuildContext context, int i, TextScaler escala, TextStyle base) {
    final (aba, nome, icone, iconeSel) = BarraNavegacao._itens[i];
    final estilos = Theme.of(context).navigationBarTheme;
    final marcada = aba == widget.atual;
    final estado = {if (marcada) WidgetState.selected};
    final desenho = estilos.iconTheme?.resolve(estado);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: marcada,
        child: InkWell(
          borderRadius: BorderRadius.circular(BarraNavegacao.raioDoRealce),
          onTap: () => widget.onTap(aba),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: BarraNavegacao.altura - 2 * BarraNavegacao.folga,
            ),
            // Folga embaixo do nome: ali o canto do realce é curvo.
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                // Do tamanho do conteúdo: sem isto a barra toma a tela toda.
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    marcada ? iconeSel : icone,
                    size: desenho?.size,
                    color: desenho?.color,
                  ),
                  const SizedBox(height: Espaco.x2),
                  Text(
                    nome,
                    maxLines: 1,
                    softWrap: false,
                    textScaler: escala,
                    style: base.merge(estilos.labelTextStyle?.resolve(estado)),
                  ),
                  // Para o leitor de tela: "Guia 1 de 4", como num menu padrão.
                  Semantics(
                    label: MaterialLocalizations.of(context).tabLabel(
                      tabIndex: i + 1,
                      tabCount: BarraNavegacao._itens.length,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
