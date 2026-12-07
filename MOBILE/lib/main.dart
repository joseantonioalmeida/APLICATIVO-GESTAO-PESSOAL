import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/armazenamento_sessao.dart';
import 'data/cliente_api.dart';
import 'data/preferencia_tema.dart';
import 'data/preferencia_valores.dart';
import 'data/repositorio.dart';
import 'data/repositorio_api.dart';
import 'data/repositorio_memoria.dart';
import 'widgets/vidro.dart';

/// Modo demonstração, sem servidor (usuário julio@email.com / Senha@123):
/// `flutter run --dart-define=USAR_MEMORIA=true`.
const _usarMemoria = bool.fromEnvironment('USAR_MEMORIA');

/// No modo demonstração, `--dart-define=DADOS_DEMO=false` inicia sem dados.
const _dadosDemo = bool.fromEnvironment('DADOS_DEMO', defaultValue: true);

/// Endereço da API: `flutter run --dart-define=API_URL=http://192.168.0.10:8000`.
/// Sem a variável: emulador Android usa 10.0.2.2; os demais, localhost.
const _apiUrl = String.fromEnvironment('API_URL');

/// Fuso IANA enviado no cadastro (padrão: deduzido do aparelho).
const _fuso = String.fromEnvironment('FUSO_HORARIO');

Future<Repositorio> _criarRepositorio() async {
  if (_usarMemoria) return RepositorioMemoria(demonstracao: _dadosDemo);
  final url = _apiUrl.isNotEmpty
      ? _apiUrl
      : (defaultTargetPlatform == TargetPlatform.android && !kIsWeb
            ? 'http://10.0.2.2:8000'
            : 'http://localhost:8000');
  // A sessão fica no cofre do aparelho: o token é lido antes de abrir o app,
  // e a tela de espera aparece enquanto o servidor o valida.
  final armazenamento = criarArmazenamentoSessao();
  return RepositorioApi(
    cliente: ClienteApi(base: Uri.parse(url)),
    fusoHorario: _fuso.isEmpty ? null : _fuso,
    armazenamento: armazenamento,
    tokenSalvo: await armazenamento.lerToken(),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Vidro.carregar();
  runApp(
    AgefinApp(
      repositorio: await _criarRepositorio(),
      tema: await ControleTema.doAparelho(),
      valores: await ControleValores.doAparelho(),
    ),
  );
}
