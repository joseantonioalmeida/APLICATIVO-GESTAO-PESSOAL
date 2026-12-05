import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Fala e escuta da assistente.
///
/// A transcrição usa o reconhecimento de voz do próprio aparelho (no
/// navegador, o do Chrome); o áudio não é enviado à API da Agefin,
/// só o texto reconhecido. A fala usa a síntese de voz do aparelho.
abstract class Voz {
  /// Prepara fala e escuta. Devolve se o microfone pode ser usado
  /// (falso quando a permissão é negada ou não há reconhecimento).
  Future<bool> preparar();

  /// Lê [texto] em voz alta e só termina quando a fala acaba.
  Future<void> falar(String texto);

  /// Ouve uma resposta e devolve o texto final, ou null se nada foi
  /// entendido. O fim é detectado por alguns segundos de silêncio.
  Future<String?> ouvir({void Function(String parcial)? aoOuvir});

  /// Interrompe fala e escuta.
  Future<void> parar();
}

/// Fábrica usada pelo botão da assistente (substituída nos testes).
Voz Function() criarVoz = VozDispositivo.new;

/// Grafia que a síntese de voz recebe: o nome é dito "a-je-fin".
String textoParaVoz(String texto) => texto.replaceAll('Agefin', 'a-je-fin');

/// [Voz] com `speech_to_text` (escuta) e `flutter_tts` (fala).
class VozDispositivo implements Voz {
  static const _idioma = 'pt-BR';
  static const _silencio = Duration(seconds: 3);
  static const _limiteEscuta = Duration(seconds: 30);

  final SpeechToText _escuta = SpeechToText();
  final FlutterTts _fala = FlutterTts();

  bool _microfone = false;
  bool _comVoz = false;
  String? _local;
  Completer<String?>? _pendente;
  String _ouvido = '';

  @override
  Future<bool> preparar() async {
    try {
      await _fala.setLanguage(_idioma);
      await _fala.awaitSpeakCompletion(true);
      _comVoz = true;
    } on Object {
      _comVoz = false; // sem síntese: a conversa segue pelo texto na tela
    }
    try {
      _microfone = await _escuta.initialize(
        onStatus: _aoMudarStatus,
        onError: _aoErrar,
      );
      if (_microfone) _local = await _localPortugues();
    } on Object {
      _microfone = false;
    }
    return _microfone;
  }

  Future<String?> _localPortugues() async {
    final locais = await _escuta.locales();
    for (final l in locais) {
      final id = l.localeId.replaceAll('-', '_').toLowerCase();
      if (id == 'pt_br') return l.localeId;
    }
    return null; // usa o idioma padrão do aparelho
  }

  @override
  Future<void> falar(String texto) async {
    if (!_comVoz || texto.isEmpty) return;
    try {
      // Limite generoso: um motor de voz travado não prende a conversa.
      final limite = Duration(seconds: 5 + texto.length ~/ 10);
      await _fala
          .speak(textoParaVoz(texto))
          .timeout(limite, onTimeout: () => null);
    } on Object {
      // Falha na síntese não impede a conversa (o texto está na tela).
    }
  }

  @override
  Future<String?> ouvir({void Function(String parcial)? aoOuvir}) async {
    if (!_microfone) return null;
    _concluir(null);
    final pendente = _pendente = Completer<String?>();
    _ouvido = '';
    try {
      await _escuta.listen(
        onResult: (SpeechRecognitionResult r) {
          _ouvido = r.recognizedWords;
          aoOuvir?.call(_ouvido);
          if (r.finalResult) _concluir(_ouvido);
        },
        listenOptions: SpeechListenOptions(
          localeId: _local,
          listenFor: _limiteEscuta,
          pauseFor: _silencio,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } on Object {
      _concluir(null);
    }
    return pendente.future;
  }

  void _aoMudarStatus(String status) {
    // "done" chega depois do resultado final (ou sem nenhum resultado).
    if (status == SpeechToText.doneStatus) _concluir(_ouvido);
  }

  void _aoErrar(SpeechRecognitionError erro) => _concluir(_ouvido);

  void _concluir(String? texto) {
    final pendente = _pendente;
    if (pendente == null || pendente.isCompleted) return;
    final limpo = texto?.trim() ?? '';
    pendente.complete(limpo.isEmpty ? null : limpo);
  }

  @override
  Future<void> parar() async {
    _concluir(null);
    try {
      await _escuta.cancel();
      await _fala.stop();
    } on Object {
      // Nada a interromper.
    }
  }
}
