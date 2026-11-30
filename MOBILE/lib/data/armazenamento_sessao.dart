import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Onde o token de acesso fica guardado entre as aberturas do aplicativo.
///
/// Nenhuma operação lança: se o aparelho não conseguir ler ou gravar, o
/// aplicativo simplesmente pede o login (a falha em guardar nunca impede de
/// usar o app).
abstract class ArmazenamentoSessao {
  Future<String?> lerToken();
  Future<void> gravarToken(String token);
  Future<void> apagar();
}

/// Cofre do aparelho: Keystore no Android (RSA + AES-GCM) e Keychain no iOS.
class ArmazenamentoSessaoSeguro implements ArmazenamentoSessao {
  ArmazenamentoSessaoSeguro({FlutterSecureStorage? cofre})
    : _cofre = cofre ?? const FlutterSecureStorage();

  static const _chave = 'minhavida.token_acesso';
  final FlutterSecureStorage _cofre;

  @override
  Future<String?> lerToken() async {
    try {
      final token = await _cofre.read(key: _chave);
      return (token == null || token.isEmpty) ? null : token;
    } on Object {
      // Cofre ilegível (por exemplo, chave perdida depois de uma
      // restauração do aparelho): descarta o que não dá para decifrar.
      await apagar();
      return null;
    }
  }

  @override
  Future<void> gravarToken(String token) async {
    try {
      await _cofre.write(key: _chave, value: token);
    } on Object {
      // Sem cofre, a sessão vale só até fechar o app.
    }
  }

  @override
  Future<void> apagar() async {
    try {
      await _cofre.delete(key: _chave);
    } on Object {
      // Nada a fazer: na próxima leitura, a API recusa o token vencido.
    }
  }
}

/// Em memória: navegador (não guardamos o token em localStorage) e testes.
class ArmazenamentoSessaoMemoria implements ArmazenamentoSessao {
  ArmazenamentoSessaoMemoria([this._token]);

  String? _token;

  @override
  Future<String?> lerToken() async => _token;

  @override
  Future<void> gravarToken(String token) async => _token = token;

  @override
  Future<void> apagar() async => _token = null;
}

ArmazenamentoSessao criarArmazenamentoSessao() =>
    kIsWeb ? ArmazenamentoSessaoMemoria() : ArmazenamentoSessaoSeguro();
