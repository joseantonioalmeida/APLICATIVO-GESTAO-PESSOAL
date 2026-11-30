import 'package:flutter/foundation.dart';

import '../../data/repositorio.dart';
import '../../models/modelos.dart';
import '../../voz/voz.dart';

/// O que a assistente está fazendo agora (exibido no painel).
enum EstadoAssistente {
  iniciando,
  falando,
  ouvindo,
  pensando,

  /// Esperando a pessoa tocar no microfone ou digitar.
  aguardando,
  erro,
  encerrado,
}

/// Conduz a conversa: falar → ouvir → enviar → falar…
///
/// A API decide as perguntas e a gravação; aqui só se faz o transporte
/// entre a voz do aparelho e a sessão. O microfone fica desligado
/// enquanto a assistente fala, e volta a ouvir sozinho depois.
class ControladorAssistente extends ChangeNotifier {
  ControladorAssistente({
    required this.repositorio,
    required this.voz,
    this.aoTerminar,
  });

  final Repositorio repositorio;
  final Voz voz;

  /// Chamado depois que a mensagem final foi falada.
  final void Function(SessaoAssistente sessao)? aoTerminar;

  EstadoAssistente estado = EstadoAssistente.iniciando;
  SessaoAssistente? sessao;
  String mensagem = '';
  String transcricao = '';
  bool microfone = false;
  String? erro;

  /// Resposta cujo envio falhou; "Tentar novamente" a reenvia no mesmo
  /// turno (a API não grava duas vezes).
  String? _pendente;
  bool _descartado = false;

  bool get podeTentarNovamente => estado == EstadoAssistente.erro;

  bool get podeResponder =>
      estado == EstadoAssistente.aguardando ||
      estado == EstadoAssistente.ouvindo ||
      estado == EstadoAssistente.falando;

  void _mudar(EstadoAssistente novo) {
    if (_descartado) return;
    estado = novo;
    notifyListeners();
  }

  Future<void> iniciar() async {
    erro = null;
    _mudar(EstadoAssistente.iniciando);
    microfone = await voz.preparar();
    if (_descartado) return;
    try {
      final nova = await repositorio.iniciarAssistente();
      sessao = nova;
      mensagem = nova.mensagem;
    } on ErroApp catch (e) {
      _falhar(e);
      return;
    }
    await _falarEOuvir();
  }

  Future<void> _falarEOuvir() async {
    if (_descartado) return;
    transcricao = '';
    _mudar(EstadoAssistente.falando);
    await voz.falar(mensagem);
    final atual = sessao;
    if (_descartado || atual == null) return;
    if (atual.etapa.encerrada) {
      _mudar(EstadoAssistente.encerrado);
      aoTerminar?.call(atual);
      return;
    }
    await ouvir();
  }

  /// Abre o microfone (automático após cada pergunta ou por toque).
  Future<void> ouvir() async {
    if (_descartado || !microfone) {
      _mudar(EstadoAssistente.aguardando);
      return;
    }
    transcricao = '';
    _mudar(EstadoAssistente.ouvindo);
    final texto = await voz.ouvir(
      aoOuvir: (parcial) {
        if (_descartado) return;
        transcricao = parcial;
        notifyListeners();
      },
    );
    if (_descartado || estado != EstadoAssistente.ouvindo) return;
    if (texto == null) {
      _mudar(EstadoAssistente.aguardando); // silêncio ou não entendido
      return;
    }
    await enviar(texto);
  }

  /// Envia a resposta (falada ou digitada) do turno atual.
  Future<void> enviar(String texto) async {
    final limpo = texto.trim();
    final atual = sessao;
    if (_descartado || limpo.isEmpty || atual == null) return;
    if (estado == EstadoAssistente.pensando) return;
    if (estado == EstadoAssistente.ouvindo ||
        estado == EstadoAssistente.falando) {
      _mudar(EstadoAssistente.pensando);
      await voz.parar();
    }
    erro = null;
    transcricao = limpo;
    _pendente = limpo;
    _mudar(EstadoAssistente.pensando);
    try {
      final nova = await repositorio.responderAssistente(atual, limpo);
      _pendente = null;
      sessao = nova;
      mensagem = nova.mensagem;
    } on ErroApp catch (e) {
      _falhar(e);
      return;
    }
    await _falarEOuvir();
  }

  void _falhar(ErroApp e) {
    erro = switch (e.codigo) {
      'SESSAO_ASSISTENTE_ENCERRADA' => 'Esta conversa expirou. Comece de novo.',
      _ => e.mensagem,
    };
    if (e.codigo == 'SESSAO_ASSISTENTE_ENCERRADA') {
      sessao = null;
      _pendente = null;
    }
    _mudar(EstadoAssistente.erro);
  }

  /// Reenvia a resposta que falhou ou, sem conversa, começa outra.
  Future<void> tentarNovamente() async {
    final pendente = _pendente;
    if (sessao == null) return iniciar();
    if (pendente != null) {
      _mudar(EstadoAssistente.aguardando);
      return enviar(pendente);
    }
    await _falarEOuvir();
  }

  /// Encerra o painel: para a voz e descarta o rascunho não gravado.
  Future<void> encerrar() async {
    if (_descartado) return;
    _descartado = true;
    await voz.parar();
    final atual = sessao;
    if (atual != null && !atual.etapa.encerrada) {
      try {
        await repositorio.cancelarAssistente(atual.id);
      } on ErroApp {
        // A conversa expira sozinha no servidor.
      }
    }
  }
}
