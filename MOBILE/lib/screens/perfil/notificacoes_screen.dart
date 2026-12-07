import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../models/modelos.dart';
import '../detalhes.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';

/// Notificações do sino: início de atividades e lembretes de importâncias
/// (4.1.9). Abrir marca como lida, mas não conclui nem paga nada.
class NotificacoesScreen extends StatelessWidget {
  const NotificacoesScreen({super.key});

  Future<void> _abrir(BuildContext context, Notificacao n) async {
    final escopo = AppScope.of(context);
    try {
      await escopo.repositorio.marcarNotificacaoLida(n.id);
      escopo.dados.mudou();
    } on ErroApp catch (e) {
      if (context.mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
    if (!context.mounted) return;
    await abrirAviso(
      context,
      tipo: n.tipo,
      referenciaId: n.referenciaId,
      data: n.data,
      disponivel: n.disponivel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: barraDoTopo(
        context,
        leading: const BotaoVoltar(),
        titulo: Semantics(header: true, child: const Text('Notificações')),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: BlocoAsync<List<Notificacao>>(
          alturaCarregando: 300,
          mensagemErro: 'Não foi possível carregar suas notificações.',
          carregar: escopo.repositorio.listarNotificacoes,
          construir: (ctx, lista) {
            if (lista.isEmpty) {
              return const Center(
                child: EstadoVazio(
                  mensagem: 'Nenhuma notificação',
                  porque:
                      'Os avisos de atividades e importâncias aparecem aqui.',
                  icone: Icons.notifications_none,
                ),
              );
            }
            final secundario = Tipo.secundario.copyWith(
              color: ctx.cores.textoSecundario,
            );
            return Material(
              color: ctx.cores.superficie,
              child: ListView.separated(
                padding: comBarras(
                  ctx,
                  const EdgeInsets.only(bottom: Espaco.x24),
                ),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (ctx, i) {
                  final n = lista[i];
                  final hora = Fmt.hora(
                    n.geradaEm.hour * 60 + n.geradaEm.minute,
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Espaco.tela,
                    ),
                    child: LinhaLista(
                      titulo: n.titulo,
                      detalhes: [
                        Text(n.mensagem, style: secundario),
                        Text(
                          '${Fmt.data(n.geradaEm)} às $hora',
                          style: secundario,
                        ),
                        if (!n.lida)
                          const Situacao(
                            'Não lida',
                            Tom.informacao,
                            icone: Icons.circle,
                          ),
                      ],
                      seta: true,
                      onTap: () => _abrir(ctx, n),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
