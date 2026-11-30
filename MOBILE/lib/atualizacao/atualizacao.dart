import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Versão mais recente publicada (`GET /api/v1/app/versao`).
class VersaoApp {
  const VersaoApp({
    required this.codigo,
    required this.nome,
    required this.apkUrl,
    this.novidades,
  });

  /// versionCode do Android: inteiro que cresce a cada APK publicado.
  final int codigo;
  final String nome;
  final String apkUrl;
  final String? novidades;
}

/// Resultado de pedir a instalação ao Android.
enum ResultadoInstalacao {
  /// O instalador do Android abriu; falta o usuário tocar em "Instalar".
  iniciada,

  /// Falta permitir "instalar apps desconhecidos" para o MinhaVida; a tela
  /// dessa configuração foi aberta.
  semPermissao,
}

/// Recursos do aparelho para atualizar o app (implementação no Android em
/// MainActivity.kt; nas demais plataformas e nos testes não há atualização).
abstract class AtualizadorAparelho {
  /// versionCode instalado; `null` quando a plataforma não se atualiza.
  Future<int?> versaoInstalada();

  /// Pasta privada do app onde o APK é baixado.
  Future<String> pastaDownload();

  Future<ResultadoInstalacao> instalar(String caminhoApk);
}

AtualizadorAparelho criarAtualizadorAparelho() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? _AtualizadorAndroid()
    : AtualizadorDesligado();

/// Sem atualização (web, iOS, testes).
class AtualizadorDesligado implements AtualizadorAparelho {
  @override
  Future<int?> versaoInstalada() async => null;

  @override
  Future<String> pastaDownload() async => Directory.systemTemp.path;

  @override
  Future<ResultadoInstalacao> instalar(String caminhoApk) async =>
      ResultadoInstalacao.semPermissao;
}

class _AtualizadorAndroid implements AtualizadorAparelho {
  static const _canal = MethodChannel('br.com.minhavida/atualizacao');

  @override
  Future<int?> versaoInstalada() async {
    try {
      return await _canal.invokeMethod<int>('versaoInstalada');
    } on Object {
      // Canal ausente (testes, build antigo): sem atualização.
      return null;
    }
  }

  @override
  Future<String> pastaDownload() async =>
      (await _canal.invokeMethod<String>('pastaDownload'))!;

  @override
  Future<ResultadoInstalacao> instalar(String caminhoApk) async {
    final r = await _canal.invokeMethod<String>('instalar', {
      'caminho': caminhoApk,
    });
    return r == 'iniciada'
        ? ResultadoInstalacao.iniciada
        : ResultadoInstalacao.semPermissao;
  }
}

/// Há atualização quando o publicado é maior que o instalado.
bool haAtualizacao(VersaoApp? publicada, int? instalada) =>
    publicada != null && instalada != null && publicada.codigo > instalada;

/// Baixa o APK para [destino], informando o progresso (0 a 1; `null` quando
/// o servidor não informa o tamanho). Segue redirecionamentos (GitHub).
/// Grava num arquivo temporário e só renomeia no fim: um download
/// interrompido nunca é instalado.
Future<File> baixarApk(
  String url,
  String destino, {
  void Function(double? progresso)? aoProgredir,
  http.Client? cliente,
}) async {
  final c = cliente ?? http.Client();
  final parcial = File('$destino.parcial');
  try {
    final resposta = await c
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(const Duration(seconds: 30));
    if (resposta.statusCode != 200) {
      throw HttpException('download falhou (${resposta.statusCode})');
    }
    final total = resposta.contentLength;
    var recebidos = 0;
    final saida = parcial.openWrite();
    try {
      await for (final bloco in resposta.stream.timeout(
        const Duration(seconds: 30),
      )) {
        saida.add(bloco);
        recebidos += bloco.length;
        aoProgredir?.call(
          total != null && total > 0 ? recebidos / total : null,
        );
      }
    } finally {
      await saida.close();
    }
    if (total != null && recebidos != total) {
      throw const HttpException('download incompleto');
    }
    return await parcial.rename(destino);
  } catch (_) {
    if (await parcial.exists()) await parcial.delete();
    rethrow;
  } finally {
    if (cliente == null) c.close();
  }
}
