import 'package:flutter/material.dart';

import '../core/formatadores.dart';
import '../core/theme.dart';
import '../models/modelos.dart';
import 'blocos.dart';

/// Linha de movimentação (receita/despesa) usada na Início e no Financeiro.
class LinhaMovimentacao extends StatelessWidget {
  const LinhaMovimentacao({
    super.key,
    required this.mov,
    required this.onTap,
    this.detalhada = false,
    this.destaque = false,
    this.onMenu,
  });
  final Movimentacao mov;
  final VoidCallback onTap;

  /// Financeiro: "Despesa · Alimentação · 28/09/2025". Início: "28/09/2025 · Despesa".
  final bool detalhada;
  final bool destaque;
  final ValueChanged<String>? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final subtitulo = detalhada
        ? '${mov.tipo.rotulo} · ${mov.categoria} · ${Fmt.data(mov.data)}'
        : '${Fmt.data(mov.data)} · ${mov.tipo.rotulo}';
    final secundario = Tipo.secundario.copyWith(color: c.textoSecundario);
    return LinhaLista(
      titulo: mov.nome,
      destaque: destaque,
      onTap: onTap,
      detalhes: [
        Text(subtitulo, style: secundario),
        if (mov.importanciaId != null)
          Text('Vinculada a uma importância', style: secundario),
      ],
      // O sinal diz se entrou ou saiu; a cor só reforça.
      valor: Text(
        Fmt.moedaComSinal(mov.valor, entrada: mov.receita),
        style: Tipo.corpoForte.copyWith(
          color: mov.receita ? c.sucesso : c.texto,
        ),
      ),
      fim: onMenu == null
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Mais ações de ${mov.nome}',
              icon: Icon(Icons.more_vert, color: c.textoSecundario),
              onSelected: onMenu,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'editar',
                  child: Text('Editar lançamento'),
                ),
                PopupMenuItem(
                  value: 'excluir',
                  child: Text('Excluir lançamento'),
                ),
              ],
            ),
    );
  }
}

/// Círculo para concluir/reabrir uma atividade (alvo de 48).
class ControleConclusao extends StatelessWidget {
  const ControleConclusao({
    super.key,
    required this.concluida,
    required this.onTap,
    this.ocupado = false,
  });
  final bool concluida;
  final VoidCallback onTap;
  final bool ocupado;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final semAnimacao = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      button: true,
      label: concluida ? 'Reabrir atividade' : 'Concluir atividade',
      child: InkResponse(
        onTap: ocupado ? null : onTap,
        radius: alturaAcao / 2,
        child: SizedBox.square(
          dimension: alturaAcao,
          child: Center(
            child: ocupado
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : AnimatedContainer(
                    duration: Duration(milliseconds: semAnimacao ? 0 : 150),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: concluida ? c.acao : Colors.transparent,
                      border: Border.all(
                        color: concluida ? c.acao : c.bordaControle,
                        width: 2,
                      ),
                    ),
                    child: concluida
                        ? Icon(Icons.check, size: 16, color: c.sobreAcao)
                        : null,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Texto "Hoje", "Amanhã", "Em X dias", "Atrasada há X dias".
class PrazoImportancia {
  const PrazoImportancia(this.texto, this.tom);
  final String texto;
  final Tom tom;

  static PrazoImportancia? de(Importancia i, DateTime hoje) {
    if (i.concluida) return null;
    final d = Fmt.diasEntre(hoje, i.data);
    if (d < 0) {
      final n = -d;
      return PrazoImportancia(
        'Atrasada há $n dia${n == 1 ? '' : 's'}',
        Tom.erro,
      );
    }
    if (d == 0) return const PrazoImportancia('Hoje', Tom.atencao);
    if (d == 1) return const PrazoImportancia('Amanhã', Tom.neutro);
    return PrazoImportancia('Em $d dias', Tom.neutro);
  }
}
