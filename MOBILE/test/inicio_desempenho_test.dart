// Regressão do "travamento" ao rolar o Início: a lista descartava os blocos
// que saíam da tela e, na volta, eles consultavam o servidor de novo, com
// indicadores de carregamento de outra altura (o conteúdo pulava).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:minhavida/app.dart';
import 'package:minhavida/avisos/avisos_aparelho.dart';
import 'package:minhavida/data/cliente_api.dart';
import 'package:minhavida/data/repositorio_memoria.dart';
import 'package:minhavida/models/modelos.dart';

import 'apoio/app_teste.dart';

class _RepoContador extends RepositorioMemoria {
  _RepoContador() : super(relogio: relogioFixo, demonstracao: true);
  int resumos = 0;
  int importancias = 0;

  @override
  Future<ResumoFinanceiro> resumoMes(int ano, int mes) {
    resumos++;
    return super.resumoMes(ano, mes);
  }

  @override
  Future<List<Importancia>> consultarImportancias(
    FiltroImportancia filtro, {
    required int ano,
    required int mes,
    String busca = '',
  }) {
    importancias++;
    return super.consultarImportancias(
      filtro,
      ano: ano,
      mes: mes,
      busca: busca,
    );
  }
}

Future<_RepoContador> _abrir(WidgetTester t) async {
  // Tela baixa: a maior parte do Início fica fora da área visível.
  t.view.physicalSize = const Size(780, 1200);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final repo = _RepoContador();
  await repo.entrar('julio@email.com', 'Senha@123');
  await t.pumpWidget(
    MinhaVidaApp(
      repositorio: repo,
      relogio: relogioFixo,
      avisosAparelho: AvisosIndisponiveis(),
    ),
  );
  await assentar(t);
  return repo;
}

void main() {
  setUpAll(iniciarLocale);

  testWidgets('rolar o Início até o fim e voltar não recarrega', (t) async {
    final repo = await _abrir(t);
    final lista = find.byType(Scrollable).first;
    final antes = repo.resumos;
    final posicao = t.state<ScrollableState>(lista).position;

    for (var i = 0; i < 3; i++) {
      await t.drag(lista, const Offset(0, -3000));
      await assentar(t);
      await t.drag(lista, const Offset(0, 3000));
      await assentar(t);
    }

    expect(repo.resumos, antes, reason: 'blocos não podem ser refeitos');
    expect(posicao.pixels, 0, reason: 'a rolagem volta ao topo sem pular');
  });

  testWidgets('abas não visitadas não consultam nada na abertura', (t) async {
    final repo = await _abrir(t);
    expect(repo.importancias, 0);
    await t.tap(find.text('Importâncias').last);
    await assentar(t);
    expect(repo.importancias, greaterThan(0));
  });

  group('leituras simultâneas', () {
    late List<String> pedidos;
    late ClienteApi api;
    setUp(() {
      pedidos = [];
      api = ClienteApi(
        base: Uri.parse('https://exemplo.test'),
        cliente: MockClient((r) async {
          pedidos.add('${r.method} ${r.url.path}');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return http.Response('{"n": ${pedidos.length}}', 200);
        }),
      );
    });

    test('pedidos iguais ao mesmo tempo viram uma chamada só', () async {
      final r = await Future.wait([api.get('/a'), api.get('/a')]);
      expect(pedidos, ['GET /a']);
      expect(r[0], r[1]);
      // Depois da resposta nada fica guardado: nova leitura, nova chamada.
      await api.get('/a');
      expect(pedidos, ['GET /a', 'GET /a']);
    });

    test('leitura após uma gravação não reaproveita a anterior', () async {
      final antiga = api.get('/a');
      final gravacao = api.post('/b', {});
      final nova = api.get('/a');
      await Future.wait([antiga, gravacao, nova]);
      expect(pedidos.where((p) => p == 'GET /a').length, 2);
    });

    test('falha não fica presa para a próxima tentativa', () async {
      var vezes = 0;
      final instavel = ClienteApi(
        base: Uri.parse('https://exemplo.test'),
        cliente: MockClient((_) async {
          vezes++;
          if (vezes == 1) throw http.ClientException('sem rede');
          return http.Response('{}', 200);
        }),
      );
      await expectLater(instavel.get('/a'), throwsA(isA<ErroApp>()));
      await instavel.get('/a');
      expect(vezes, 2);
    });
  });
}
