import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/comuns.dart';

/// Enquanto a sessão guardada no aparelho é conferida.
///
/// Com [semConexao], oferece tentar de novo ou entrar com outra conta: a
/// sessão guardada não é descartada só porque a internet falhou.
class RestauracaoScreen extends StatelessWidget {
  const RestauracaoScreen({
    super.key,
    required this.semConexao,
    required this.aoTentarNovamente,
    required this.aoEntrarComOutraConta,
  });

  final bool semConexao;
  final VoidCallback aoTentarNovamente;
  final VoidCallback aoEntrarComOutraConta;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Espaco.x24),
            child: semConexao ? _semConexao(context) : _carregando(),
          ),
        ),
      ),
    );
  }

  Widget _carregando() => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircularProgressIndicator(),
      SizedBox(height: Espaco.x16),
      Text('Entrando…', style: Tipo.corpo),
    ],
  );

  Widget _semConexao(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: Icon(
          Icons.wifi_off,
          size: 32,
          color: context.cores.textoSecundario,
        ),
      ),
      const SizedBox(height: Espaco.x16),
      const Text(
        'Não foi possível conectar',
        textAlign: TextAlign.center,
        style: Tipo.titulo,
      ),
      const SizedBox(height: Espaco.x8),
      Text(
        'Verifique sua internet e tente de novo. Sua conta continua '
        'conectada neste aparelho.',
        textAlign: TextAlign.center,
        style: Tipo.corpo.copyWith(color: context.cores.textoSecundario),
      ),
      const SizedBox(height: Espaco.x24),
      BotaoPrimario(texto: 'Tentar novamente', onPressed: aoTentarNovamente),
      const SizedBox(height: Espaco.x8),
      TextButton(
        onPressed: aoEntrarComOutraConta,
        child: const Text('Entrar com outra conta'),
      ),
    ],
  );
}
