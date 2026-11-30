import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/comuns.dart';

/// Enquanto o servidor valida a sessão guardada no aparelho.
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
      backgroundColor: Cores.fundo,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: semConexao ? _semConexao() : _carregando(),
          ),
        ),
      ),
    );
  }

  Widget _carregando() => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircularProgressIndicator(color: Cores.primaria),
      SizedBox(height: 16),
      Text('Entrando…', style: TextStyle(color: Cores.textoSuave)),
    ],
  );

  Widget _semConexao() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.cloud_off, size: 48, color: Cores.textoSuave),
      const SizedBox(height: 16),
      const Text(
        'Não foi possível conectar ao servidor. Verifique sua conexão e '
        'tente novamente',
        textAlign: TextAlign.center,
        style: TextStyle(color: Cores.texto, fontSize: 16),
      ),
      const SizedBox(height: 24),
      BotaoPrimario(texto: 'Tentar novamente', onPressed: aoTentarNovamente),
      const SizedBox(height: 8),
      TextButton(
        onPressed: aoEntrarComOutraConta,
        child: const Text('Entrar com outra conta'),
      ),
    ],
  );
}
