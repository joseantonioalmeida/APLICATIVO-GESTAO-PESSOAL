// Sessão guardada no aparelho: o login não é pedido a cada abertura, e a
// sessão vencida, recusada ou sem conexão é tratada sem perder o usuário.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:minhavida/app.dart';
import 'package:minhavida/avisos/avisos_aparelho.dart';
import 'package:minhavida/data/armazenamento_sessao.dart';
import 'package:minhavida/data/cliente_api.dart';
import 'package:minhavida/data/repositorio.dart';
import 'package:minhavida/data/repositorio_api.dart';
import 'package:minhavida/data/repositorio_memoria.dart';
import 'package:minhavida/models/modelos.dart';
import 'package:minhavida/screens/auth/login_screen.dart';
import 'package:minhavida/screens/auth/restauracao_screen.dart';
import 'package:minhavida/shell/main_shell.dart';

import 'apoio/app_teste.dart';

const _usuario = {
  'id': 'u1',
  'nome_completo': 'Maria Souza',
  'email': 'maria@exemplo.com',
  'data_nascimento': '1990-05-20',
};

http.Response _json(Object corpo, [int status = 200]) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json'},
);

/// Servidor simulado: guarda as requisições e responde conforme [aoReceber].
class _Servidor {
  _Servidor(this.aoReceber);
  final Future<http.Response> Function(http.Request) aoReceber;
  final recebidas = <http.Request>[];

  MockClient get cliente => MockClient((r) {
    recebidas.add(r);
    return aoReceber(r);
  });
}

RepositorioApi _repo(
  _Servidor servidor, {
  ArmazenamentoSessao? armazenamento,
  String? tokenSalvo,
}) => RepositorioApi(
  cliente: ClienteApi(base: Uri.parse('http://api'), cliente: servidor.cliente),
  armazenamento: armazenamento,
  tokenSalvo: tokenSalvo,
);

/// Deixa a fila de gravação do cofre terminar.
Future<void> _esperarCofre() => Future<void>.delayed(Duration.zero);

void main() {
  setUpAll(iniciarLocale);

  group('RepositorioApi', () {
    test('entrar guarda o token e sair apaga', () async {
      final cofre = ArmazenamentoSessaoMemoria();
      final api = _repo(
        _Servidor((r) async {
          if (r.url.path == '/api/v1/auth/login') {
            return _json({'access_token': 'tok-1', 'token_type': 'bearer'});
          }
          return _json(_usuario);
        }),
        armazenamento: cofre,
      );

      await api.entrar('maria@exemplo.com', 'Senha@123');
      await _esperarCofre();
      expect(await cofre.lerToken(), 'tok-1');

      api.sair();
      await _esperarCofre();
      expect(await cofre.lerToken(), isNull);
      expect(api.usuario, isNull);
    });

    test('login recusado não guarda nada', () async {
      final cofre = ArmazenamentoSessaoMemoria();
      final api = _repo(
        _Servidor(
          (_) async => _json({
            'codigo': 'CREDENCIAIS_INVALIDAS',
            'mensagem': 'E-mail ou senha inválidos.',
          }, 401),
        ),
        armazenamento: cofre,
      );

      await expectLater(
        api.entrar('maria@exemplo.com', 'errada'),
        throwsA(isA<ErroApp>()),
      );
      await _esperarCofre();
      expect(await cofre.lerToken(), isNull);
    });

    test('bloqueio por tentativas (429) chega com a mensagem da API', () async {
      final api = _repo(
        _Servidor(
          (_) async => _json({
            'codigo': 'LOGIN_TENTATIVAS_EXCEDIDAS',
            'mensagem': 'Muitas tentativas de login.',
          }, 429),
        ),
      );

      await expectLater(
        api.entrar('maria@exemplo.com', 'x'),
        throwsA(
          isA<ErroApp>()
              .having((e) => e.status, 'status', 429)
              .having((e) => e.mensagem, 'mensagem', contains('Muitas')),
        ),
      );
    });

    test('restaura a sessão guardada e envia o token', () async {
      final servidor = _Servidor((_) async => _json(_usuario));
      final api = _repo(servidor, tokenSalvo: 'tok-salvo');

      expect(api.aguardandoRestauracao, isTrue);
      expect(await api.restaurarSessao(), ResultadoRestauracao.restaurada);

      expect(servidor.recebidas.single.url.path, '/api/v1/usuarios/me');
      expect(
        servidor.recebidas.single.headers['Authorization'],
        'Bearer tok-salvo',
      );
      expect(api.usuario?.nome, 'Maria Souza');
      expect(api.aguardandoRestauracao, isFalse);
    });

    test('sem token guardado não há o que restaurar', () async {
      final servidor = _Servidor((_) async => _json(_usuario));
      final api = _repo(servidor);

      expect(api.aguardandoRestauracao, isFalse);
      expect(await api.restaurarSessao(), ResultadoRestauracao.semSessao);
      expect(servidor.recebidas, isEmpty);
    });

    test('token recusado (401): volta ao login e apaga o cofre', () async {
      final cofre = ArmazenamentoSessaoMemoria('vencido');
      final api = _repo(
        _Servidor(
          (_) async => _json({
            'codigo': 'NAO_AUTENTICADO',
            'mensagem': 'Autenticação necessária.',
          }, 401),
        ),
        armazenamento: cofre,
        tokenSalvo: 'vencido',
      );

      expect(await api.restaurarSessao(), ResultadoRestauracao.semSessao);
      await _esperarCofre();

      expect(await cofre.lerToken(), isNull);
      expect(api.usuario, isNull);
      expect(api.aguardandoRestauracao, isFalse);
    });

    test('sem conexão: mantém o token para tentar de novo', () async {
      final cofre = ArmazenamentoSessaoMemoria('valido');
      var falhar = true;
      final api = _repo(
        _Servidor((_) async {
          if (falhar) throw http.ClientException('sem rede');
          return _json(_usuario);
        }),
        armazenamento: cofre,
        tokenSalvo: 'valido',
      );

      expect(await api.restaurarSessao(), ResultadoRestauracao.semConexao);
      expect(await cofre.lerToken(), 'valido');
      expect(api.aguardandoRestauracao, isTrue);

      falhar = false;
      expect(await api.restaurarSessao(), ResultadoRestauracao.restaurada);
    });

    test('erro do servidor (503) também mantém a sessão guardada', () async {
      final cofre = ArmazenamentoSessaoMemoria('valido');
      final api = _repo(
        _Servidor((_) async => _json({'codigo': 'SERVICO_INDISPONIVEL'}, 503)),
        armazenamento: cofre,
        tokenSalvo: 'valido',
      );

      expect(await api.restaurarSessao(), ResultadoRestauracao.semConexao);
      expect(await cofre.lerToken(), 'valido');
    });
  });

  group('abertura do aplicativo', () {
    Future<void> abrir(WidgetTester t, Repositorio repo) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MinhaVidaApp(
          repositorio: repo,
          relogio: relogioFixo,
          avisosAparelho: AvisosIndisponiveis(),
        ),
      );
    }

    testWidgets('sessão válida: entra direto, sem pedir login', (t) async {
      final repo = _RepoRestauravel(ResultadoRestauracao.restaurada);
      await abrir(t, repo);
      expect(find.byType(RestauracaoScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      await assentar(t);

      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect(repo.tentativas, 1);
    });

    testWidgets('sessão recusada: mostra o login', (t) async {
      final repo = _RepoRestauravel(ResultadoRestauracao.semSessao);
      await abrir(t, repo);

      await assentar(t);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainShell), findsNothing);
    });

    testWidgets('sem conexão: oferece tentar de novo, sem ir ao login', (
      t,
    ) async {
      final repo = _RepoRestauravel(ResultadoRestauracao.semConexao);
      await abrir(t, repo);
      await assentar(t);

      expect(find.textContaining('Não foi possível conectar'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      repo.proximo = ResultadoRestauracao.restaurada;
      await t.tap(find.text('Tentar novamente'));
      await assentar(t);

      expect(repo.tentativas, 2);
      expect(find.byType(MainShell), findsOneWidget);
    });

    testWidgets('sem conexão: "Entrar com outra conta" descarta a sessão', (
      t,
    ) async {
      final repo = _RepoRestauravel(ResultadoRestauracao.semConexao);
      await abrir(t, repo);
      await assentar(t);

      await t.tap(find.text('Entrar com outra conta'));
      await assentar(t);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(repo.sairChamado, isTrue);
    });

    testWidgets('sem sessão guardada: o login aparece de imediato', (t) async {
      await abrir(t, RepositorioMemoria(relogio: relogioFixo));

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(RestauracaoScreen), findsNothing);
    });
  });

  group('ArmazenamentoSessaoMemoria', () {
    test('guarda, lê e apaga', () async {
      final a = ArmazenamentoSessaoMemoria();
      expect(await a.lerToken(), isNull);
      await a.gravarToken('abc');
      expect(await a.lerToken(), 'abc');
      await a.apagar();
      expect(await a.lerToken(), isNull);
    });
  });
}

/// Repositório de demonstração que finge ter uma sessão guardada.
class _RepoRestauravel extends RepositorioMemoria {
  _RepoRestauravel(this.proximo) : super(relogio: relogioFixo);

  ResultadoRestauracao proximo;
  int tentativas = 0;
  bool sairChamado = false;
  bool _pendente = true;

  @override
  bool get aguardandoRestauracao => _pendente;

  @override
  Future<ResultadoRestauracao> restaurarSessao() async {
    tentativas++;
    final resultado = proximo;
    if (resultado == ResultadoRestauracao.restaurada) {
      await entrar('julio@email.com', 'Senha@123');
      _pendente = false;
    } else if (resultado == ResultadoRestauracao.semSessao) {
      _pendente = false;
    }
    return resultado;
  }

  @override
  void sair() {
    sairChamado = true;
    _pendente = false;
    super.sair();
  }
}
