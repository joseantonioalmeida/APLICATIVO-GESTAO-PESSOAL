// Componentes padrão das telas (docs/DESIGN.md, seção 5).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme.dart';
import 'vidro.dart';

/// Estado mostrado ao usuário: sempre com palavra e ícone, nunca só cor.
enum Tom { neutro, sucesso, atencao, erro, informacao }

Color corDoTom(BuildContext context, Tom tom) => switch (tom) {
  Tom.neutro => context.cores.textoSecundario,
  Tom.sucesso => context.cores.sucesso,
  Tom.atencao => context.cores.atencao,
  Tom.erro => context.cores.erro,
  Tom.informacao => context.cores.informacao,
};

IconData iconeDoTom(Tom tom) => switch (tom) {
  Tom.neutro => Icons.circle_outlined,
  Tom.sucesso => Icons.check_circle_outline,
  Tom.atencao => Icons.schedule,
  Tom.erro => Icons.error_outline,
  Tom.informacao => Icons.info_outline,
};

/// "Pendente", "Concluída", "Atrasada há 2 dias"...
class Situacao extends StatelessWidget {
  const Situacao(this.texto, this.tom, {super.key, this.icone, this.estilo});
  final String texto;
  final Tom tom;
  final IconData? icone;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) {
    final cor = corDoTom(context, tom);
    final base = (estilo ?? Tipo.secundario).copyWith(
      color: cor,
      fontWeight: FontWeight.w600,
    );
    final escala = MediaQuery.textScalerOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Espaco.x2, right: Espaco.x4),
          child: ExcludeSemantics(
            child: Icon(
              icone ?? iconeDoTom(tom),
              size: escala.scale(16),
              color: cor,
            ),
          ),
        ),
        Flexible(child: Text(texto, style: base)),
      ],
    );
  }
}

/// Título fora, conteúdo num bloco único. Nunca coloque bloco dentro de bloco.
class Secao extends StatelessWidget {
  const Secao({
    super.key,
    this.titulo,
    this.acao,
    this.onAcao,
    required this.children,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Espaco.x16,
      vertical: Espaco.x4,
    ),
    this.divisores = true,
  });
  final String? titulo;

  /// Link ao lado do título ("Ver todas").
  final String? acao;
  final VoidCallback? onAcao;
  final List<Widget> children;
  final EdgeInsets padding;

  /// Linha fina entre os itens.
  final bool divisores;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titulo != null) TituloSecao(titulo!, acao: acao, onAcao: onAcao),
        Bloco(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (divisores && i > 0) const Divider(),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class TituloSecao extends StatelessWidget {
  const TituloSecao(
    this.titulo, {
    super.key,
    this.acao,
    this.onAcao,
    this.dica,
    this.complemento,
  });
  final String titulo;

  /// Link com ">" ao lado do título.
  final String? acao;
  final VoidCallback? onAcao;

  /// Como o leitor de tela diz o link, quando "Ver todas" não basta.
  final String? dica;

  /// Informação ao lado do título, no lugar do link (o mês, por exemplo).
  final Widget? complemento;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: acao == null ? 32 : alturaAcao),
      child: Padding(
        padding: const EdgeInsets.only(left: Espaco.x4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Espaco.x8,
          children: [
            Semantics(header: true, child: Text(titulo, style: Tipo.secao)),
            ?complemento,
            if (acao != null)
              TextButton(
                onPressed: onAcao,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(left: Espaco.x12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text(acao!, semanticsLabel: dica)),
                    const SizedBox(width: Espaco.x2),
                    const ExcludeSemantics(
                      child: Icon(Icons.chevron_right, size: 20),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Superfície plana com linha fina, sem sombra.
class Bloco extends StatelessWidget {
  const Bloco({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Espaco.x16),
    this.onTap,
    this.cor,
    this.borda,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? cor;
  final Color? borda;

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Raio.bloco),
      side: BorderSide(color: borda ?? context.cores.linha),
    );
    final conteudo = Padding(padding: padding, child: child);
    return Material(
      color: cor ?? context.cores.superficie,
      shape: forma,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? conteudo : InkWell(onTap: onTap, child: conteudo),
    );
  }
}

/// Item de lista: título primeiro, detalhes abaixo. Com letra grande, o
/// valor à direita desce para a linha de baixo em vez de ser cortado.
class LinhaLista extends StatelessWidget {
  const LinhaLista({
    super.key,
    required this.titulo,
    this.detalhes = const [],
    this.inicio,
    this.marca,
    this.valor,
    this.fim,
    this.onTap,
    this.destaque = false,
    this.seta = false,
  });
  final String titulo;
  final List<Widget> detalhes;

  /// Controle à esquerda (marcar conclusão).
  final Widget? inicio;

  /// Selo decorativo à esquerda, que também abre o item.
  final Widget? marca;

  /// Texto à direita (valor em reais).
  final Widget? valor;

  /// Controle à direita (menu).
  final Widget? fim;
  final VoidCallback? onTap;
  final bool destaque;
  final bool seta;

  @override
  Widget build(BuildContext context) {
    final grande = MediaQuery.textScalerOf(context).scale(16) > 22;
    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(titulo, style: Tipo.corpoForte),
        for (final d in detalhes) ...[const SizedBox(height: Espaco.x2), d],
        if (grande && valor != null) ...[
          const SizedBox(height: Espaco.x2),
          valor!,
        ],
      ],
    );
    return Material(
      color: destaque ? context.cores.selecionado : Colors.transparent,
      child: Row(
        children: [
          ?inicio,
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: alturaAcao),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Espaco.x12),
                  child: Row(
                    children: [
                      if (marca != null) ...[
                        marca!,
                        const SizedBox(width: Espaco.x12),
                      ],
                      Expanded(child: textos),
                      if (!grande && valor != null) ...[
                        const SizedBox(width: Espaco.x8),
                        valor!,
                      ],
                      if (seta) ...[
                        const SizedBox(width: Espaco.x4),
                        ExcludeSemantics(
                          child: Icon(
                            Icons.chevron_right,
                            color: context.cores.textoSecundario,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          ?fim,
        ],
      ),
    );
  }
}

/// "Rótulo: valor" que quebra linha em vez de espremer a coluna.
class LinhaDado extends StatelessWidget {
  const LinhaDado(this.rotulo, this.valor, {super.key, this.tom, this.forte});
  final String rotulo;
  final String valor;
  final Tom? tom;
  final TextStyle? forte;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Espaco.x12),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Espaco.x12,
            runSpacing: Espaco.x2,
            children: [
              Text(
                rotulo,
                style: Tipo.secundario.copyWith(
                  color: context.cores.textoSecundario,
                ),
              ),
              Text(
                valor,
                style: (forte ?? Tipo.corpoForte).copyWith(
                  color: tom == null ? null : corDoTom(context, tom!),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Escolha única entre poucas opções. A marcada leva fundo de ação e ✓.
/// Com letra grande ou muitas opções, as opções empilham.
class Segmentado<T> extends StatelessWidget {
  const Segmentado({
    super.key,
    required this.opcoes,
    required this.valor,
    required this.rotuloDe,
    required this.aoMudar,
    this.habilitado = true,
  });
  final bool habilitado;
  final List<T> opcoes;
  final T? valor;
  final String Function(T) rotuloDe;
  final ValueChanged<T> aoMudar;

  Widget _opcao(BuildContext context, T o) {
    final c = context.cores;
    final marcada = o == valor;
    final cor = marcada ? c.sobreAcao : c.texto;
    return Semantics(
      container: true,
      button: true,
      selected: marcada,
      enabled: habilitado,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: marcada ? c.acao : c.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Raio.controle),
          side: BorderSide(color: marcada ? c.acao : c.bordaControle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: habilitado ? () => aoMudar(o) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: alturaAcao),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Espaco.x8,
                vertical: Espaco.x8,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (marcada) ...[
                    ExcludeSemantics(
                      child: Icon(Icons.check, size: 16, color: cor),
                    ),
                    const SizedBox(width: Espaco.x4),
                  ],
                  Flexible(
                    child: Text(
                      rotuloDe(o),
                      textAlign: TextAlign.center,
                      style: Tipo.secundario.copyWith(
                        color: cor,
                        fontWeight: FontWeight.w600,
                      ),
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

  @override
  Widget build(BuildContext context) {
    final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, limite) {
        final porOpcao = limite.maxWidth / opcoes.length;
        if (porOpcao < 92 * escala) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Espaco.x8,
            children: [for (final o in opcoes) _opcao(context, o)],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Espaco.x8,
            children: [
              for (final o in opcoes) Expanded(child: _opcao(context, o)),
            ],
          ),
        );
      },
    );
  }
}

/// Painel que sobe de baixo, numa placa de vidro solta das bordas.
Future<R?> abrirPainel<R>(
  BuildContext context, {
  required WidgetBuilder construir,
}) {
  // Sem isto, ao fechar o painel o foco volta ao campo e o teclado reabre.
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    showDragHandle: false,
    barrierColor: veuDoVidro,
    builder: construir,
  );
}

/// A placa de um painel, com a alça de arrastar. Fica acima do teclado.
class CorpoDoPainel extends StatelessWidget {
  const CorpoDoPainel({super.key, required this.child, this.topo});
  final Widget child;

  /// No lugar da alça simples.
  final Widget? topo;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding:
          const EdgeInsets.all(Espaco.x8) +
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: PlacaDeVidro(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            topo ?? const _Alca(),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}

/// Folha inferior padrão: título, conteúdo rolável.
Future<R?> abrirFolha<R>(
  BuildContext context, {
  String? titulo,
  required WidgetBuilder construir,
}) {
  return abrirPainel<R>(
    context,
    construir: (ctx) => CorpoDoPainel(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Espaco.tela,
          0,
          Espaco.tela,
          Espaco.x16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (titulo != null) ...[
              Semantics(header: true, child: Text(titulo, style: Tipo.titulo)),
              const SizedBox(height: Espaco.x12),
            ],
            construir(ctx),
          ],
        ),
      ),
    ),
  );
}

class _Alca extends StatelessWidget {
  const _Alca();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 4,
    margin: const EdgeInsets.symmetric(vertical: Espaco.x12),
    decoration: BoxDecoration(
      color: context.cores.bordaControle,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// Opção de um painel de ações (verbo + objeto). Indisponível mostra o motivo.
class Acao {
  const Acao(
    this.texto,
    this.icone,
    this.onTap, {
    this.indisponivel,
    this.curto,
    this.desenho,
  });
  final String texto;
  final IconData icone;

  /// Nome nas ações rápidas, quando [texto] é longo demais.
  final String? curto;

  /// Ícone próprio, no lugar de [icone].
  final Widget? desenho;
  final VoidCallback onTap;
  final String? indisponivel;
}

/// Painel de ações. A ação escolhida roda depois que o painel fecha.
Future<void> painelAcoes(
  BuildContext context, {
  required String titulo,
  required List<Acao> acoes,
}) async {
  final escolhida = await abrirFolha<Acao>(
    context,
    titulo: titulo,
    construir: (ctx) => Column(
      children: [
        for (final a in acoes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: a.indisponivel == null,
            leading: a.desenho ?? Icon(a.icone),
            title: Text(a.texto, style: Tipo.corpo),
            subtitle: a.indisponivel == null ? null : Text(a.indisponivel!),
            onTap: () => Navigator.pop(ctx, a),
          ),
      ],
    ),
  );
  escolhida?.onTap();
}

/// Botão "Filtros" com a quantidade de filtros ativos.
class BotaoFiltros extends StatelessWidget {
  const BotaoFiltros({super.key, required this.ativos, required this.onTap});
  final int ativos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.tune, size: 20),
    label: Text(ativos == 0 ? 'Filtros' : 'Filtros ($ativos)'),
  );
}

/// Filtro ativo, que pode ser retirado.
class FiltroAtivo {
  const FiltroAtivo(this.texto, this.remover);
  final String texto;
  final VoidCallback remover;
}

class ResumoFiltros extends StatelessWidget {
  const ResumoFiltros({super.key, required this.filtros});
  final List<FiltroAtivo> filtros;

  @override
  Widget build(BuildContext context) {
    if (filtros.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Espaco.x4),
      child: Wrap(
        spacing: Espaco.x8,
        children: [
          for (final f in filtros)
            InputChip(
              label: Text(f.texto),
              onDeleted: f.remover,
              deleteButtonTooltipMessage: 'Retirar filtro ${f.texto}',
              backgroundColor: context.cores.superficie,
              side: BorderSide(color: context.cores.bordaControle),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
        ],
      ),
    );
  }
}

/// Barra de data ou mês: anterior, escolher, próximo.
class BarraPeriodo extends StatelessWidget {
  const BarraPeriodo({
    super.key,
    required this.texto,
    required this.anterior,
    required this.proximo,
    required this.dicaAnterior,
    required this.dicaProximo,
    this.escolher,
    this.dicaEscolher,
  });
  final String texto;
  final VoidCallback? anterior;
  final VoidCallback? proximo;
  final String dicaAnterior;
  final String dicaProximo;
  final VoidCallback? escolher;
  final String? dicaEscolher;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: dicaAnterior,
          onPressed: anterior,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton(
            onPressed: escolher,
            style: TextButton.styleFrom(
              foregroundColor: context.cores.texto,
              disabledForegroundColor: context.cores.texto,
            ),
            child: Semantics(
              hint: dicaEscolher,
              child: Text(texto, textAlign: TextAlign.center),
            ),
          ),
        ),
        IconButton(
          tooltip: dicaProximo,
          onPressed: proximo,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// Tela de uma aba: título centralizado numa barra que só muda de fundo
/// quando o conteúdo passa por baixo.
class TelaAba extends StatelessWidget {
  const TelaAba({super.key, required this.titulo, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: barraDoTopo(
      context,
      titulo: Semantics(header: true, child: Text(titulo)),
    ),
    body: child,
  );
}

/// Valor em destaque: encolhe em vez de quebrar o número no meio.
class ValorDestaque extends StatelessWidget {
  const ValorDestaque(this.texto, {super.key, this.negativo = false});
  final String texto;
  final bool negativo;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      texto,
      style: Tipo.valor.copyWith(
        color: negativo ? context.cores.erro : context.cores.texto,
      ),
    ),
  );
}

/// Folha de filtros: o usuário ajusta e confirma. Devolve null se fechar.
Future<F?> abrirFiltros<F>(
  BuildContext context, {
  required F inicial,
  required F limpo,
  required String textoAplicar,
  required List<Widget> Function(BuildContext, F, ValueChanged<F>) construir,
}) {
  final atual = ValueNotifier<F>(inicial);
  return abrirFolhaExpansivel<F>(
    context,
    titulo: 'Filtros',
    construir: (ctx) => ValueListenableBuilder<F>(
      valueListenable: atual,
      builder: (ctx, valor, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: construir(ctx, valor, (f) => atual.value = f),
      ),
    ),
    rodape: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx, atual.value),
          child: Text(textoAplicar),
        ),
        const SizedBox(height: Espaco.x8),
        TextButton(
          onPressed: () => atual.value = limpo,
          child: const Text('Limpar filtros'),
        ),
      ],
    ),
  );
}

/// Painel longo que abre baixo, no tamanho do "Detalhes do saldo", e cresce
/// até mostrar tudo quando é puxado para cima (pela alça, pelo título ou
/// rolando o conteúdo). [rodape] fica sempre à vista.
Future<R?> abrirFolhaExpansivel<R>(
  BuildContext context, {
  required String titulo,
  required WidgetBuilder construir,
  WidgetBuilder? rodape,
}) => abrirPainel<R>(
  context,
  construir: (_) =>
      _FolhaExpansivel(titulo: titulo, construir: construir, rodape: rodape),
);

/// Altura da placa ao abrir: a do painel "Detalhes do saldo".
const alturaDoPainelBaixo = 384.0;

class _FolhaExpansivel extends StatefulWidget {
  const _FolhaExpansivel({
    required this.titulo,
    required this.construir,
    this.rodape,
  });
  final String titulo;
  final WidgetBuilder construir;
  final WidgetBuilder? rodape;

  @override
  State<_FolhaExpansivel> createState() => _FolhaExpansivelState();
}

class _FolhaExpansivelState extends State<_FolhaExpansivel> {
  final _controle = DraggableScrollableController();

  /// Alturas medidas das três partes; sem todas, vale o tamanho baixo.
  double? _topo, _conteudo, _pe;

  @override
  void dispose() {
    _controle.dispose();
    super.dispose();
  }

  void _medir(void Function() guardar) {
    if (mounted) setState(guardar);
  }

  /// Puxar pela alça ou pelo título.
  void _arrastar(DragUpdateDetails d, double disponivel, double menor) {
    final novo = _controle.size - d.primaryDelta! / disponivel;
    // Um fio acima do mínimo: fechar é decidido só ao soltar.
    _controle.jumpTo(novo.clamp(menor + 0.001, 1.0));
  }

  void _soltar(DragEndDetails d, double baixo, double alto) {
    final impulso = d.primaryVelocity ?? 0;
    final tamanho = _controle.size;
    if (tamanho < baixo * 0.8 || (impulso > 700 && tamanho <= baixo + 0.02)) {
      Navigator.of(context).pop();
      return;
    }
    final alvo = impulso < -700
        ? alto
        : impulso > 700
        ? baixo
        : (tamanho - baixo).abs() < (alto - tamanho).abs()
        ? baixo
        : alto;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controle.jumpTo(alvo);
    } else {
      _controle.animateTo(
        alvo,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final disponivel = limites.maxHeight;
      // Folga em volta da placa e a alça do sistema (navegação por gestos).
      final fora = 2 * Espaco.x8 + MediaQuery.paddingOf(context).bottom;
      // Com letra grande o rodapé fixo tomaria o painel baixo: rola junto.
      final fixo = MediaQuery.textScalerOf(context).scale(16) <= 20;
      final rodape = widget.rodape == null
          ? null
          : _Mede(
              aoMedir: (h) => _medir(() => _pe = h),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Espaco.tela,
                  Espaco.x12,
                  Espaco.tela,
                  Espaco.x16,
                ),
                child: Builder(builder: widget.rodape!),
              ),
            );
      final medido =
          _topo != null && _conteudo != null && (rodape == null || _pe != null);
      final natural = medido
          ? (_topo! + _conteudo! + (rodape == null ? 0 : _pe!) + fora)
          : alturaDoPainelBaixo + fora;
      final alto = (natural / disponivel).clamp(0.1, 1.0);
      final baixo = math.min(alto, (alturaDoPainelBaixo + fora) / disponivel);
      final menor = baixo * 0.6;
      return DraggableScrollableSheet(
        controller: _controle,
        expand: false,
        initialChildSize: baixo,
        minChildSize: menor,
        maxChildSize: alto,
        snap: true,
        snapSizes: [baixo],
        builder: (context, rolagem) => CorpoDoPainel(
          topo: _Mede(
            aoMedir: (h) => _medir(() => _topo = h),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onVerticalDragUpdate: (d) => _arrastar(d, disponivel, menor),
              onVerticalDragEnd: (d) => _soltar(d, baixo, alto),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _Alca()),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Espaco.tela,
                      0,
                      Espaco.tela,
                      Espaco.x12,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(widget.titulo, style: Tipo.titulo),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: rolagem,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Mede(
                        aoMedir: (h) => _medir(() => _conteudo = h),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            Espaco.tela,
                            0,
                            Espaco.tela,
                            rodape == null ? Espaco.x16 : Espaco.x12,
                          ),
                          child: Builder(builder: widget.construir),
                        ),
                      ),
                      if (!fixo) ?rodape,
                    ],
                  ),
                ),
              ),
              if (fixo) ?rodape,
            ],
          ),
        ),
      );
    },
  );
}

/// Avisa a altura do que está dentro, depois de desenhado.
class _Mede extends SingleChildRenderObjectWidget {
  const _Mede({required this.aoMedir, required super.child});
  final ValueChanged<double> aoMedir;

  @override
  _MedeAltura createRenderObject(BuildContext context) => _MedeAltura(aoMedir);

  @override
  void updateRenderObject(BuildContext context, _MedeAltura render) =>
      render.aoMedir = aoMedir;
}

class _MedeAltura extends RenderProxyBox {
  _MedeAltura(this.aoMedir);
  ValueChanged<double> aoMedir;
  double? _anterior;

  @override
  void performLayout() {
    super.performLayout();
    final altura = size.height;
    if (altura == _anterior) return;
    _anterior = altura;
    WidgetsBinding.instance.addPostFrameCallback((_) => aoMedir(altura));
  }
}

/// Grupo dentro da folha de filtros.
class GrupoFiltro extends StatelessWidget {
  const GrupoFiltro(this.titulo, {super.key, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Espaco.x12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            titulo,
            style: Tipo.secundario.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: Espaco.x8),
        child,
      ],
    ),
  );
}

/// Busca com o botão "Filtros" ao lado (embaixo, quando a letra é grande).
class BuscaComFiltros extends StatelessWidget {
  const BuscaComFiltros({super.key, required this.busca, required this.botao});
  final Widget busca;
  final Widget botao;

  @override
  Widget build(BuildContext context) {
    final grande = MediaQuery.textScalerOf(context).scale(16) > 20;
    if (grande) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Espaco.x8,
        children: [busca, botao],
      );
    }
    return Row(
      spacing: Espaco.x8,
      children: [
        Expanded(child: busca),
        botao,
      ],
    );
  }
}
