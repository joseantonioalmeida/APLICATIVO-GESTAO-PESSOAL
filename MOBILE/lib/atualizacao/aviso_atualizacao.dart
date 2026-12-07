import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../data/repositorio.dart';
import 'atualizacao.dart';
import '../widgets/comuns.dart';

/// Em que ponto está o aviso de nova versão.
enum FaseAtualizacao { nenhuma, oferta, baixando, permissao, falha }

/// Baixa o APK (injetável nos testes).
typedef BaixarApk = Future<File> Function(
  String url,
  String destino, {
  void Function(double? progresso)? aoProgredir,
});

Future<File> _baixarPadrao(
  String url,
  String destino, {
  void Function(double? progresso)? aoProgredir,
}) => baixarApk(url, destino, aoProgredir: aoProgredir);

/// Estado do aviso de atualização.
///
/// O aviso NÃO é uma rota do navegador: é uma camada desenhada por
/// [CamadaAtualizacao] acima de todas as telas. Assim, login, logout ou a
/// restauração da sessão (que fazem `popUntil`) não o fecham sozinhos; ele só
/// some quando a pessoa escolhe "Agora não", cancela ou conclui.
class ControleAtualizacao extends ChangeNotifier {
  ControleAtualizacao({
    required this.repositorio,
    required this.aparelho,
    BaixarApk? baixar,
  }) : _baixar = baixar ?? _baixarPadrao;

  final Repositorio repositorio;
  final AtualizadorAparelho aparelho;
  final BaixarApk _baixar;

  FaseAtualizacao _fase = FaseAtualizacao.nenhuma;
  VersaoApp? _versao;
  double? _progresso;
  String? _caminho;
  bool _descartado = false;
  bool _consultou = false;

  FaseAtualizacao get fase => _fase;
  VersaoApp? get versao => _versao;

  /// 0 a 1; `null` quando o servidor não informa o tamanho.
  double? get progresso => _progresso;

  void _mudar(FaseAtualizacao fase) {
    if (_descartado) return;
    _fase = fase;
    notifyListeners();
  }

  /// Consulta a versão publicada, uma vez por abertura. Qualquer falha na
  /// consulta é silenciosa: o app segue funcionando.
  Future<void> verificar() async {
    if (_consultou) return;
    _consultou = true;
    final instalada = await aparelho.versaoInstalada();
    if (instalada == null) return;
    VersaoApp? publicada;
    try {
      publicada = await repositorio.versaoMaisRecente();
    } on Object {
      return;
    }
    if (_descartado || !haAtualizacao(publicada, instalada)) return;
    _versao = publicada;
    _mudar(FaseAtualizacao.oferta);
  }

  /// "Agora não" / "Cancelar" / "Fechar": só volta a avisar na próxima abertura.
  void dispensar() {
    if (_fase == FaseAtualizacao.baixando) return;
    _mudar(FaseAtualizacao.nenhuma);
  }

  /// "Atualizar": baixa e instala.
  Future<void> aceitar() async {
    final versao = _versao;
    if (versao == null || _fase != FaseAtualizacao.oferta) return;
    _progresso = null;
    _mudar(FaseAtualizacao.baixando);
    try {
      final pasta = await aparelho.pastaDownload();
      _caminho = (await _baixar(
        versao.apkUrl,
        '$pasta/Agefin-${versao.codigo}.apk',
        aoProgredir: (p) {
          _progresso = p;
          if (!_descartado) notifyListeners();
        },
      )).path;
    } on Object {
      _mudar(FaseAtualizacao.falha);
      return;
    }
    await instalar();
  }

  /// Abre o instalador. Sem a permissão, o Android abre a configuração e a
  /// pessoa volta e toca em "Instalar" de novo (o arquivo baixado é reaproveitado).
  Future<void> instalar() async {
    final caminho = _caminho;
    if (caminho == null) return;
    final resultado = await aparelho.instalar(caminho);
    _mudar(
      resultado == ResultadoInstalacao.semPermissao
          ? FaseAtualizacao.permissao
          : FaseAtualizacao.nenhuma,
    );
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}

/// Desenha o aviso por cima de [child] (o navegador do app).
class CamadaAtualizacao extends StatelessWidget {
  const CamadaAtualizacao({
    super.key,
    required this.controle,
    required this.child,
  });

  final ControleAtualizacao controle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Com o aviso aberto, o vidro do app fica sólido: nada de vidro
        // sobre vidro.
        ListenableBuilder(
          listenable: controle,
          child: child,
          builder: (context, app) => VidrosCobertos(
            cobertos: controle.fase != FaseAtualizacao.nenhuma,
            child: app!,
          ),
        ),
        ListenableBuilder(
          listenable: controle,
          builder: (context, _) {
            if (controle.fase == FaseAtualizacao.nenhuma) {
              return const SizedBox.shrink();
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                const ModalBarrier(color: veuDoVidro, dismissible: false),
                Center(child: _Cartao(controle: controle)),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.controle});
  final ControleAtualizacao controle;

  @override
  Widget build(BuildContext context) {
    final versao = controle.versao;
    switch (controle.fase) {
      case FaseAtualizacao.nenhuma:
        return const SizedBox.shrink();
      case FaseAtualizacao.oferta:
        return AvisoDeVidro(
          titulo: 'Nova versão disponível',
          conteudo: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('A versão ${versao?.nome} da Agefin está disponível.'),
              if (versao?.novidades != null) ...[
                const SizedBox(height: 12),
                Text(versao!.novidades!),
              ],
              const SizedBox(height: 12),
              const Text(
                'Seus dados continuam salvos na sua conta e não serão '
                'perdidos.',
              ),
            ],
          ),
          botoes: [
            OutlinedButton(
              onPressed: controle.dispensar,
              child: const Text('Agora não'),
            ),
            FilledButton(
              onPressed: controle.aceitar,
              child: const Text('Atualizar'),
            ),
          ],
        );
      case FaseAtualizacao.baixando:
        final p = controle.progresso;
        return AvisoDeVidro(
          titulo: 'Baixando atualização',
          conteudo: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: p),
              const SizedBox(height: 12),
              Text(p == null ? 'Aguarde…' : '${(p * 100).round()}%'),
            ],
          ),
          botoes: const [],
        );
      case FaseAtualizacao.permissao:
        return AvisoDeVidro(
          titulo: 'Permita a instalação',
          conteudo: const Text(
            'Na tela que abriu, ative "Permitir desta fonte" para o '
            'Agefin e volte para cá. Depois toque em Instalar.',
          ),
          botoes: [
            OutlinedButton(
              onPressed: controle.dispensar,
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: controle.instalar,
              child: const Text('Instalar'),
            ),
          ],
        );
      case FaseAtualizacao.falha:
        return AvisoDeVidro(
          titulo: 'Não foi possível atualizar',
          conteudo: const Text(
            'Não foi possível baixar a atualização. Verifique sua conexão e '
            'tente novamente na próxima abertura do aplicativo.',
          ),
          botoes: [
            FilledButton(
              onPressed: controle.dispensar,
              child: const Text('Fechar'),
            ),
          ],
        );
    }
  }
}
