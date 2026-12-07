// Etapa 2 da assistente de voz: botão no Início, painel e ciclo de voz.
// Voz e respostas da API são falsas: nada de microfone, alto-falante ou rede.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:agefin/app.dart';
import 'package:agefin/avisos/avisos_aparelho.dart';
import 'package:agefin/data/cliente_api.dart';
import 'package:agefin/data/repositorio_api.dart';
import 'package:agefin/data/repositorio_memoria.dart';
import 'package:agefin/models/modelos.dart';
import 'package:agefin/screens/assistente/painel_assistente.dart';
import 'package:agefin/state/app_scope.dart';
import 'package:agefin/widgets/comuns.dart';
import 'package:agefin/voz/voz.dart';

import 'apoio/app_teste.dart';

const _saudacao = 'Seja bem-vindo à Agefin, o que você deseja?';
const _resumo =
    'Estudar matemática amanhã, das 19h às 20h, categoria Estudo, '
    'prioridade alta. Posso salvar?';

SessaoAssistente _sessao(
  int versao,
  String mensagem, {
  EtapaAssistente etapa = EtapaAssistente.coletando,
  DateTime? data,
  TipoCadastroVoz? tipo,
}) => SessaoAssistente(
  id: 's1',
  etapa: etapa,
  versao: versao,
  mensagem: mensagem,
  tipo: tipo,
  registroId: etapa == EtapaAssistente.concluida ? 'r1' : null,
  atividadeId: tipo == TipoCadastroVoz.atividade ? 'r1' : null,
  data: data,
);

/// Repositório de demonstração com a assistente roteirizada.
class _RepoAssistente extends RepositorioMemoria {
  _RepoAssistente()
    : super(relogio: relogioFixo, demonstracao: true, aleatorio: Random(7));

  /// Próximas respostas da API: [SessaoAssistente] ou [ErroApp].
  final roteiro = <Object>[];
  final respostas = <(String, int)>[];
  final cancelados = <String>[];

  @override
  Future<SessaoAssistente> iniciarAssistente() async => _sessao(1, _saudacao);

  @override
  Future<SessaoAssistente> responderAssistente(
    SessaoAssistente sessao,
    String texto,
  ) async {
    respostas.add((texto, sessao.versao));
    final proxima = roteiro.removeAt(0);
    if (proxima is ErroApp) throw proxima;
    return proxima as SessaoAssistente;
  }

  @override
  Future<void> cancelarAssistente(String id) async => cancelados.add(id);
}

class _VozFalsa implements Voz {
  _VozFalsa({this.microfone = true, List<String>? falas}) : falas = falas ?? [];

  final bool microfone;

  /// O que a pessoa "diz" a cada vez que o microfone abre.
  final List<String> falas;
  final faladas = <String>[];
  var paradas = 0;

  @override
  Future<bool> preparar() async => microfone;

  @override
  Future<void> falar(String texto) async => faladas.add(texto);

  @override
  Future<String?> ouvir({void Function(String parcial)? aoOuvir}) async {
    if (falas.isEmpty) return null; // silêncio
    final fala = falas.removeAt(0);
    aoOuvir?.call(fala);
    return fala;
  }

  @override
  Future<void> parar() async => paradas++;
}

Future<void> _abrir(WidgetTester t, RepositorioMemoria repo, Voz voz) async {
  t.view.physicalSize = const Size(390, 844) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  criarVoz = () => voz;
  addTearDown(() => criarVoz = VozDispositivo.new);
  await repo.entrar('julio@email.com', 'Senha@123');
  await t.pumpWidget(
    AgefinApp(
      repositorio: repo,
      relogio: relogioFixo,
      avisosAparelho: AvisosIndisponiveis(),
    ),
  );
  await assentar(t);
}

Future<void> _tocarMicrofone(WidgetTester t) async {
  await t.tap(find.byTooltip(rotuloAdicionar));
  await assentar(t);
  await t.tap(find.text(rotuloAssistente).last);
  await assentar(t);
}

void main() {
  setUpAll(iniciarLocale);

  testWidgets('o "+" de todas as abas oferece a assistente', (t) async {
    await _abrir(t, _RepoAssistente(), _VozFalsa());
    for (final aba in Aba.values) {
      escopo(t).navegacao.irPara(aba);
      await assentar(t);
      await t.tap(find.byTooltip(rotuloAdicionar));
      await assentar(t);
      expect(find.text(rotuloAssistente), findsOneWidget, reason: aba.name);
      await t.tapAt(const Offset(10, 10));
      await assentar(t);
    }
    await encerrar(t);
  });

  for (final (tipo, aba) in [
    (TipoCadastroVoz.importancia, Aba.importancias),
    (TipoCadastroVoz.receita, Aba.financeiro),
    (TipoCadastroVoz.despesa, Aba.financeiro),
  ]) {
    testWidgets('${tipo.name} cadastrada abre ${aba.name}', (t) async {
      final repo = _RepoAssistente()
        ..roteiro.add(
          _sessao(
            2,
            'Cadastrado.',
            etapa: EtapaAssistente.concluida,
            tipo: tipo,
            data: DateTime(2025, 8, 15),
          ),
        );
      await _abrir(t, repo, _VozFalsa(falas: ['Sim']));
      await _tocarMicrofone(t);
      expect(find.text(tipo.mensagemSucesso), findsOneWidget);
      expect(escopo(t).navegacao.aba, aba);
      await encerrar(t);
    });
  }

  testWidgets('conversa por voz até cadastrar e abre a agenda no dia', (
    t,
  ) async {
    final repo = _RepoAssistente()
      ..roteiro.addAll([
        _sessao(2, 'Posso colocar na categoria Estudo?'),
        _sessao(3, _resumo, etapa: EtapaAssistente.revisao),
        _sessao(
          4,
          'Atividade cadastrada.',
          etapa: EtapaAssistente.concluida,
          tipo: TipoCadastroVoz.atividade,
          data: DateTime(2025, 9, 30),
        ),
      ]);
    final voz = _VozFalsa(
      falas: [
        'Quero estudar matemática amanhã, com prioridade alta',
        'Pode. Vai ser das sete às oito da noite',
        'Sim',
      ],
    );
    await _abrir(t, repo, voz);
    await _tocarMicrofone(t);

    // Cada resposta vai para o turno que foi lido.
    expect(repo.respostas, [
      ('Quero estudar matemática amanhã, com prioridade alta', 1),
      ('Pode. Vai ser das sete às oito da noite', 2),
      ('Sim', 3),
    ]);
    // A pergunta é falada antes de o microfone abrir, inclusive a saudação.
    expect(voz.faladas, [
      _saudacao,
      'Posso colocar na categoria Estudo?',
      _resumo,
      'Atividade cadastrada.',
    ]);
    expect(find.text('Assistente de voz'), findsNothing);
    expect(find.text('Atividade cadastrada com sucesso'), findsOneWidget);
    expect(escopo(t).navegacao.aba, Aba.atividades);
    expect(repo.cancelados, isEmpty);
    await encerrar(t);
  });

  testWidgets('sem microfone, a resposta digitada continua a conversa', (
    t,
  ) async {
    final repo = _RepoAssistente()
      ..roteiro.add(_sessao(2, 'Posso colocar na categoria Estudo?'));
    await _abrir(t, repo, _VozFalsa(microfone: false));
    await _tocarMicrofone(t);

    expect(find.text(_saudacao), findsOneWidget);
    expect(
      find.text('Microfone indisponível. Digite sua resposta.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Falar resposta'), findsNothing);
    await t.enterText(find.byType(TextField).last, 'Estudar matemática');
    await t.tap(find.byTooltip('Enviar resposta'));
    await assentar(t);

    expect(repo.respostas, [('Estudar matemática', 1)]);
    expect(find.text('Posso colocar na categoria Estudo?'), findsOneWidget);
    await encerrar(t);
  });

  testWidgets('silêncio deixa o microfone para um novo toque', (t) async {
    final repo = _RepoAssistente()
      ..roteiro.add(_sessao(2, 'Qual é o nome da atividade?'));
    final voz = _VozFalsa();
    await _abrir(t, repo, voz);
    await _tocarMicrofone(t);

    expect(
      find.text('Toque no microfone para responder ou digite abaixo.'),
      findsOneWidget,
    );
    expect(repo.respostas, isEmpty);
    voz.falas.add('Quero cadastrar uma atividade');
    await t.tap(find.byTooltip('Falar resposta'));
    await assentar(t);
    expect(repo.respostas, [('Quero cadastrar uma atividade', 1)]);
    expect(find.text('Qual é o nome da atividade?'), findsOneWidget);
    await encerrar(t);
  });

  testWidgets('falha de rede reenvia a mesma resposta no mesmo turno', (
    t,
  ) async {
    final repo = _RepoAssistente()
      ..roteiro.addAll([
        const ErroApp(mensagemSemConexao),
        _sessao(
          2,
          'Atividade cadastrada.',
          etapa: EtapaAssistente.concluida,
          data: DateTime(2025, 9, 30),
        ),
      ]);
    await _abrir(t, repo, _VozFalsa(falas: ['Sim']));
    await _tocarMicrofone(t);

    expect(find.text(mensagemSemConexao), findsOneWidget);
    await t.tap(find.text('Tentar novamente'));
    await assentar(t);

    expect(repo.respostas, [('Sim', 1), ('Sim', 1)]);
    expect(find.text('Atividade cadastrada com sucesso'), findsOneWidget);
    await encerrar(t);
  });

  testWidgets('encerrar descarta o rascunho sem gravar', (t) async {
    final repo = _RepoAssistente();
    final voz = _VozFalsa();
    await _abrir(t, repo, voz);
    await _tocarMicrofone(t);

    await t.tap(find.text('Encerrar'));
    await assentar(t);
    expect(find.text('Assistente de voz'), findsNothing);
    expect(repo.cancelados, ['s1']);
    expect(voz.paradas, greaterThan(0));
    expect(escopo(t).navegacao.aba, Aba.inicio);
    await encerrar(t);
  });

  testWidgets('cancelar por voz fecha sem abrir a agenda', (t) async {
    final repo = _RepoAssistente()
      ..roteiro.add(
        _sessao(
          2,
          'Tudo bem, cancelei o cadastro.',
          etapa: EtapaAssistente.cancelada,
        ),
      );
    await _abrir(t, repo, _VozFalsa(falas: ['Cancela']));
    await _tocarMicrofone(t);
    expect(find.text('Assistente de voz'), findsNothing);
    expect(escopo(t).navegacao.aba, Aba.inicio);
    expect(repo.cancelados, isEmpty); // a API já encerrou a conversa
    await encerrar(t);
  });

  testWidgets('modo demonstração avisa que a assistente não funciona nele', (
    t,
  ) async {
    await _abrir(
      t,
      RepositorioMemoria(relogio: relogioFixo, demonstracao: true),
      _VozFalsa(),
    );
    await _tocarMicrofone(t);
    expect(
      find.textContaining('não funciona no modo demonstração'),
      findsOneWidget,
    );
    await encerrar(t);
  });

  group('RepositorioApi', () {
    Map<String, dynamic> corpoSessao(int versao, String etapa) => {
      'id': 's1',
      'etapa': etapa,
      'versao': versao,
      'mensagem': 'Posso salvar?',
      'rascunho': {'data': '2025-09-30', 'tipo': 'DESPESA'},
      'registro_id': null,
      'atividade_id': null,
      'expira_em': '2025-09-29T13:30:00Z',
    };

    RepositorioApi repo(MockClient http) => RepositorioApi(
      cliente: ClienteApi(base: Uri.parse('http://api'), cliente: http),
    );

    test('envia texto e versão e lê a data do rascunho', () async {
      late http.Request enviada;
      final api = repo(
        MockClient((r) async {
          enviada = r;
          return http.Response(
            jsonEncode(corpoSessao(3, 'REVISAO')),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final s = await api.responderAssistente(_sessao(2, 'x'), 'Sim');
      expect(enviada.url.path, '/api/v1/assistente/sessoes/s1/respostas');
      expect(jsonDecode(enviada.body), {'texto': 'Sim', 'versao': 2});
      expect(s.etapa, EtapaAssistente.revisao);
      expect(s.versao, 3);
      expect(s.data, DateTime(2025, 9, 30));
      expect(s.tipo, TipoCadastroVoz.despesa);
    });

    test('conversa desatualizada continua da pergunta atual', () async {
      final api = repo(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'codigo': 'SESSAO_ASSISTENTE_DESATUALIZADA',
              'mensagem': 'A conversa mudou.',
              'campos': <Object>[],
              'detalhes': {'sessao': corpoSessao(5, 'COLETANDO')},
            }),
            409,
          ),
        ),
      );
      final s = await api.responderAssistente(_sessao(4, 'x'), 'Sim');
      expect(s.versao, 5);
      expect(s.etapa, EtapaAssistente.coletando);
    });
  });
}
