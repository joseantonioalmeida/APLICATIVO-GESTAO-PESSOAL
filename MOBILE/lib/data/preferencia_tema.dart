import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tema escolhido no Perfil. O padrão é seguir o tema do sistema.
class ControleTema extends ValueNotifier<ThemeMode> {
  ControleTema({ThemeMode inicial = ThemeMode.system, this._guardar})
    : super(inicial);

  static const _chave = 'agefin.tema';
  final Future<void> Function(ThemeMode)? _guardar;

  /// Lê a escolha guardada no aparelho. Falha de leitura ou de gravação
  /// nunca impede de usar o app: vale o tema do sistema.
  static Future<ControleTema> doAparelho([
    FlutterSecureStorage cofre = const FlutterSecureStorage(),
  ]) async {
    var inicial = ThemeMode.system;
    try {
      inicial = _ler(await cofre.read(key: _chave));
    } on Object {
      // Sem leitura: segue o sistema.
    }
    return ControleTema(
      inicial: inicial,
      guardar: (modo) async {
        try {
          if (modo == ThemeMode.system) {
            await cofre.delete(key: _chave);
          } else {
            await cofre.write(key: _chave, value: modo.name);
          }
        } on Object {
          // Sem gravação: a escolha vale até fechar o app.
        }
      },
    );
  }

  static ThemeMode _ler(String? nome) => switch (nome) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void escolher(ThemeMode modo) {
    value = modo;
    _guardar?.call(modo);
  }
}
