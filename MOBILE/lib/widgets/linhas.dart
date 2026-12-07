import 'package:flutter/material.dart';

import '../core/formatadores.dart';
import '../core/theme.dart';
import '../data/preferencia_valores.dart';
import '../models/modelos.dart';
import 'blocos.dart';
import 'destaque.dart';
import 'vidro.dart';

/// Linha de movimentação (receita/despesa) usada na Início e no Financeiro.
class LinhaMovimentacao extends StatelessWidget {
  const LinhaMovimentacao({
    super.key,
    required this.mov,
    required this.onTap,
    this.detalhada = false,
    this.destaque = false,
    this.ocultavel = false,
    this.onMenu,
  });
  final Movimentacao mov;
  final VoidCallback onTap;

  /// Início: "28/09/2025 · Despesa". Financeiro: categoria e data (o tipo já
  /// está na seta, no sinal e na descrição para o leitor de tela).
  final bool detalhada;
  final bool destaque;

  /// No Início o valor obedece ao botão do olho.
  final bool ocultavel;
  final ValueChanged<String>? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final secundario = Tipo.secundario.copyWith(color: c.textoSecundario);
    final valor = Fmt.moedaComSinal(mov.valor, entrada: mov.receita);
    return LinhaLista(
      titulo: mov.nome,
      marca: detalhada
          ? Semantics(
              label: mov.tipo.rotulo,
              child: SeloIcone.movimento(context, entrada: mov.receita),
            )
          : SeloIcone.movimento(context, entrada: mov.receita),
      destaque: destaque,
      onTap: onTap,
      detalhes: [
        if (detalhada) Text(mov.categoria, style: secundario),
        Text(
          detalhada
              ? Fmt.data(mov.data)
              : '${Fmt.data(mov.data)} · ${mov.tipo.rotulo}',
          style: secundario,
        ),
        if (mov.importanciaId != null)
          const Situacao(
            'Vinculada a uma importância',
            Tom.neutro,
            icone: Icons.repeat,
          ),
      ],
      // O sinal diz se entrou ou saiu; a cor só reforça.
      valor: Text(
        ocultavel ? context.dinheiro(valor) : valor,
        style: Tipo.corpoForte.copyWith(
          color: mov.receita ? c.sucesso : c.texto,
        ),
      ),
      fim: onMenu == null
          ? null
          : MenuDeOpcoes(
              dica: 'Mais ações de ${mov.nome}',
              onSelected: onMenu!,
              opcoes: const [
                ('editar', 'Editar lançamento'),
                ('excluir', 'Excluir lançamento'),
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

  /// Prazo futuro mostra um calendário; hoje e atraso usam o ícone do tom.
  IconData? get icone =>
      tom == Tom.neutro ? Icons.calendar_today_outlined : null;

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
