import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Mostrar ou ocultar os valores em reais (botão do olho no saldo).
/// O padrão é mostrar.
class ControleValores extends ValueNotifier<bool> {
  ControleValores({bool ocultos = false, this._guardar}) : super(ocultos);

  static const _chave = 'agefin.ocultar_valores';
  final Future<void> Function(bool)? _guardar;

  bool get ocultos => value;

  /// Lê a escolha guardada no aparelho. Falha de leitura ou de gravação
  /// nunca impede de usar o app.
  static Future<ControleValores> doAparelho([
    FlutterSecureStorage cofre = const FlutterSecureStorage(),
  ]) async {
    var ocultos = false;
    try {
      ocultos = await cofre.read(key: _chave) == 'sim';
    } on Object {
      // Sem leitura: mostra os valores.
    }
    return ControleValores(
      ocultos: ocultos,
      guardar: (v) async {
        try {
          v
              ? await cofre.write(key: _chave, value: 'sim')
              : await cofre.delete(key: _chave);
        } on Object {
          // Sem gravação: a escolha vale até fechar o app.
        }
      },
    );
  }

  void alternar() {
    value = !value;
    _guardar?.call(value);
  }
}

/// Entrega o controle às telas; quem lê é redesenhado quando muda.
class EscopoValores extends InheritedNotifier<ControleValores> {
  const EscopoValores({
    super.key,
    required ControleValores controle,
    required super.child,
  }) : super(notifier: controle);

  static ControleValores of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EscopoValores>()!.notifier!;
}

extension ValoresOcultaveis on BuildContext {
  /// [texto] ou a máscara, conforme a escolha do usuário.
  String dinheiro(String texto) =>
      EscopoValores.of(this).ocultos ? 'R\$ ••••••' : texto;
}
