import 'dart:async';

import 'package:flutter/material.dart';

import '../data/repositorio.dart';
import '../widgets/comuns.dart';
import 'atualizacao.dart';

/// Ao abrir o app: consulta a versão publicada e, se houver uma mais nova,
/// oferece baixar e instalar. Qualquer falha na consulta é silenciosa (o app
/// segue funcionando); "Agora não" só volta a avisar na próxima abertura.
Future<void> verificarAtualizacao(
  BuildContext context, {
  required Repositorio repositorio,
  required AtualizadorAparelho aparelho,
}) async {
  final instalada = await aparelho.versaoInstalada();
  if (instalada == null) return;
  VersaoApp? publicada;
  try {
    publicada = await repositorio.versaoMaisRecente();
  } on Object {
    return;
  }
  if (!haAtualizacao(publicada, instalada) || !context.mounted) return;
  final versao = publicada!;
  final aceitou = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Nova versão disponível'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('A versão ${versao.nome} do MinhaVida está disponível.'),
          if (versao.novidades != null) ...[
            const SizedBox(height: 12),
            Text(versao.novidades!),
          ],
          const SizedBox(height: 12),
          const Text(
            'Seus dados ficam guardados no servidor e não serão perdidos.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Agora não'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar'),
        ),
      ],
    ),
  );
  if (aceitou != true || !context.mounted) return;
  await _baixarEInstalar(context, versao, aparelho);
}

Future<void> _baixarEInstalar(
  BuildContext context,
  VersaoApp versao,
  AtualizadorAparelho aparelho,
) async {
  final progresso = ValueNotifier<double?>(null);
  final navegador = Navigator.of(context);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Baixando atualização'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progresso,
            builder: (_, p, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: p),
                const SizedBox(height: 12),
                Text(p == null ? 'Aguarde…' : '${(p * 100).round()}%'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  String caminho;
  try {
    final pasta = await aparelho.pastaDownload();
    caminho = (await baixarApk(
      versao.apkUrl,
      '$pasta/MinhaVida-${versao.codigo}.apk',
      aoProgredir: (p) => progresso.value = p,
    )).path;
  } on Object {
    navegador.pop();
    if (context.mounted) {
      mostrarMensagem(
        context,
        'Não foi possível baixar a atualização. Verifique sua conexão e '
        'tente novamente na próxima abertura do aplicativo.',
      );
    }
    return;
  } finally {
    progresso.dispose();
  }
  navegador.pop();
  // Sem a permissão, o Android abre a configuração; o usuário volta e toca
  // em "Instalar" de novo (o arquivo já baixado é reaproveitado).
  while (context.mounted &&
      await aparelho.instalar(caminho) == ResultadoInstalacao.semPermissao) {
    if (!context.mounted) return;
    final tentar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permita a instalação'),
        content: const Text(
          'Na tela que abriu, ative "Permitir desta fonte" para o MinhaVida '
          'e volte para cá. Depois toque em Instalar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Instalar'),
          ),
        ],
      ),
    );
    if (tentar != true) return;
  }
}
