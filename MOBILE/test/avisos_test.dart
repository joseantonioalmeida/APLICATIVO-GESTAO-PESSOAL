// Notificações: sino que se atualiza sozinho, agenda do aparelho e toque.
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minhavida/app.dart';
import 'package:minhavida/avisos/avisos_aparelho.dart';
import 'package:minhavida/data/repositorio_memoria.dart';
import 'package:minhavida/models/modelos.dart';
import 'package:minhavida/state/app_scope.dart';

import 'apoio/app_teste.dart';

/// Aparelho falso: registra o que o aplicativo pediu.
class _AparelhoFalso implements AvisosAparelho {
  _AparelhoFalso({this.permite = true, this.abertura});

  final bool permite;
  final ToqueAviso? abertura;
  final sincronizacoes = <List<AvisoAgendado>>[];
  var limpezas = 0;
  var pedidosPermissao = 0;
  void Function(ToqueAviso)? _aoTocar;

  void tocar(ToqueAviso t) => _aoTocar!(t);

  @override
  bool get suportado => true;

  @override
  Future<void> iniciar(void Function(ToqueAviso) aoTocar) async =>
      _aoTocar = aoTocar;

  @override
  Future<ToqueAviso?> toqueDeAbertura() async => abertura;

  @override
  Future<bool> pedirPermissao() async {
    pedidosPermissao++;
    return permite;
  }

  @override
  Future<void> sincronizar(List<AvisoAgendado> avisos) async =>
      sincronizacoes.add(avisos);

  @override
  Future<void> limpar() async => limpezas++;
}

/// Agora móvel: permite que o tempo passe nos testes do sino.
DateTime _agora = agoraFixo;
DateTime _relogio() => _agora;

Future<RepositorioMemoria> _abrir(
  WidgetTester t,
  _AparelhoFalso aparelho, {
  bool logado = true,
}) async {
  t.view.physicalSize = const Size(390, 844) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  _agora = agoraFixo;
  final repo = RepositorioMemoria(relogio: _relogio);
  if (logado) await repo.entrar('julio@email.com', 'Senha@123');
  await t.pumpWidget(
    MinhaVidaApp(
      repositorio: repo,
      relogio: _relogio,
      avisosAparelho: aparelho,
    ),
  );
  await assentar(t);
  return repo;
}

Finder _sino(int naoLidas) => find.bySemanticsLabel(
  naoLidas > 0 ? 'Notificações, $naoLidas não lidas' : 'Notificações',
);

void main() {
  setUpAll(iniciarLocale);

  group('Identificação dos avisos', () {
    test('id numérico estável, positivo e distinto por chave', () {
      final a = idDoAviso('importancia:abc:1');
      expect(a, idDoAviso('importancia:abc:1'));
      expect(a, isNot(idDoAviso('importancia:abc:2')));
      expect(a, inInclusiveRange(0, 0x7fffffff));
    });

    test('notificação expandida mantém a mensagem', () {
      final aviso = AvisoAgendado(
        chave: 'importancia:y:1',
        tipo: TipoAviso.importancia,
        referenciaId: 'y',
        data: DateTime(2025, 10, 3),
        titulo: 'Lembrete: Conta de luz',
        mensagem:
            'Conta de luz — hoje (03/10/2025). Valor previsto: R\$ 50,00.',
        quando: DateTime.utc(2025, 10, 3, 12),
      );
      final android = AvisosAndroid.detalhes(aviso).android!;
      final estilo = android.styleInformation! as BigTextStyleInformation;
      expect(estilo.bigText, aviso.mensagem);
      expect(android.channelId, 'lembretes');
      expect(android.icon, 'ic_notificacao');
    });

    test('conteúdo do toque vai e volta', () {
      final t = ToqueAviso.deJson(
        conteudoDoAviso(
          AvisoAgendado(
            chave: 'atividade:x:1',
            tipo: TipoAviso.atividade,
            referenciaId: 'x',
            data: DateTime(2025, 10, 3),
            titulo: 'Hora da atividade: Estudar',
            mensagem: 'Estudar — hoje, das 08:00 às 09:00.',
            quando: DateTime.utc(2025, 10, 3, 11),
          ),
        ),
      )!;
      expect(
        (t.tipo, t.referenciaId, t.data),
        (TipoAviso.atividade, 'x', DateTime(2025, 10, 3)),
      );
      expect(ToqueAviso.deJson('lixo'), isNull);
      expect(ToqueAviso.deJson(null), isNull);
    });
  });

  group('Agenda (repositório em memória)', () {
    test('importâncias no dia e atividades no início, só futuras', () async {
      final repo = RepositorioMemoria(relogio: relogioFixo);
      await repo.entrar('julio@email.com', 'Senha@123');
      final imp = await repo.criarImportancia(
        ImportanciaForm(
          nome: 'Conta de luz',
          categoria: 'Contas',
          data: DateTime(2025, 10, 1),
        ),
      );
      final avisos = await repo.agendaAvisos();
      final luz = avisos.singleWhere((a) => a.referenciaId == imp.id);
      expect(luz.quando, DateTime(2025, 10, 1, 9).toUtc());
      expect(luz.titulo, 'Lembrete: Conta de luz');
      expect(avisos.every((a) => a.quando.isAfter(agoraFixo.toUtc())), isTrue);
      final ordenados = [...avisos]
        ..sort((a, b) => a.quando.compareTo(b.quando));
      expect(avisos.map((a) => a.chave), ordenados.map((a) => a.chave));
    });
  });

  group('Coordenador', () {
    testWidgets('entrar agenda os avisos; sair limpa', (t) async {
      final aparelho = _AparelhoFalso();
      final repo = await _abrir(t, aparelho);
      expect(aparelho.sincronizacoes, isNotEmpty);
      expect(
        aparelho.sincronizacoes.last.map((a) => a.chave),
        (await repo.agendaAvisos()).map((a) => a.chave),
      );
      expect(aparelho.pedidosPermissao, 1);

      // Cadastro: a agenda é refeita logo depois.
      final antes = aparelho.sincronizacoes.length;
      await repo.criarImportancia(
        ImportanciaForm(
          nome: 'Nova conta',
          categoria: 'Contas',
          data: DateTime(2025, 10, 2),
        ),
      );
      _escopo(t).dados.mudou(); // o que as telas fazem após salvar
      await t.pump(const Duration(seconds: 1));
      expect(aparelho.sincronizacoes.length, greaterThan(antes));
      expect(
        aparelho.sincronizacoes.last.map((a) => a.titulo),
        contains('Lembrete: Nova conta'),
      );

      _escopo(t).aoSair();
      await assentar(t);
      expect(aparelho.limpezas, 1);
      expect(find.text('Bem-vindo de volta'), findsOneWidget);
    });

    testWidgets('sino acende no horário do aviso, sem esperar o minuto', (
      t,
    ) async {
      final aparelho = _AparelhoFalso();
      final repo = await _abrir(t, aparelho);
      final inicial = await repo.totalNaoLidas();

      // Importância para hoje às 10:01; faltando 1 s para o horário.
      await repo.criarImportancia(
        ImportanciaForm(
          nome: 'Internet',
          categoria: 'Contas',
          data: DateTime(2025, 9, 29),
          horario: 10 * 60 + 1,
        ),
      );
      _agora = DateTime(2025, 9, 29, 10, 0, 59);
      _escopo(t).dados.mudou();
      await t.pump(const Duration(seconds: 1));
      expect(_sino(inicial), findsOneWidget);

      // Chega o horário: poucos segundos bastam, muito antes dos 60 s do
      // ciclo periódico.
      _agora = DateTime(2025, 9, 29, 10, 1, 0, 100);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(_sino(inicial + 1), findsOneWidget);
      await encerrar(t);
    });

    testWidgets('servidor atrasado: o sino tenta de novo em segundos', (
      t,
    ) async {
      final aparelho = _AparelhoFalso();
      final repo = await _abrir(t, aparelho);
      final inicial = await repo.totalNaoLidas();
      await repo.criarImportancia(
        ImportanciaForm(
          nome: 'Internet',
          categoria: 'Contas',
          data: DateTime(2025, 9, 29),
          horario: 10 * 60 + 1,
        ),
      );
      _agora = DateTime(2025, 9, 29, 10, 0, 59);
      _escopo(t).dados.mudou();
      await t.pump(const Duration(seconds: 1));

      // O relógio do "servidor" ainda não chegou ao horário nas primeiras
      // consultas (aviso ainda não gravado).
      await t.pump(const Duration(seconds: 3));
      expect(_sino(inicial), findsOneWidget);
      _agora = DateTime(2025, 9, 29, 10, 1, 2);
      await t.pump(const Duration(seconds: 8));
      await t.pump();
      expect(_sino(inicial + 1), findsOneWidget);
      await encerrar(t);
    });

    testWidgets('sino se atualiza sozinho a cada minuto', (t) async {
      final aparelho = _AparelhoFalso();
      final repo = await _abrir(t, aparelho);
      final inicial = await repo.totalNaoLidas();
      expect(_sino(inicial), findsOneWidget);

      // Às 11:00 vence a importância criada para hoje às 11:00.
      await repo.criarImportancia(
        ImportanciaForm(
          nome: 'Reunião do condomínio',
          categoria: 'Pessoal',
          data: DateTime(2025, 9, 29),
          horario: 11 * 60,
        ),
      );
      _agora = DateTime(2025, 9, 29, 11, 0, 30);
      await t.pump(const Duration(minutes: 1));
      await t.pump();
      expect(_sino(inicial + 1), findsOneWidget);
    });

    testWidgets('recusar a permissão avisa que fica só no sino', (t) async {
      await _abrir(t, _AparelhoFalso(permite: false));
      expect(
        find.textContaining('Os lembretes continuarão disponíveis no sino'),
        findsOneWidget,
      );
    });

    testWidgets('tocar no aviso de importância abre a importância', (t) async {
      final aparelho = _AparelhoFalso();
      final repo = await _abrir(t, aparelho);
      final imp = (await repo.proximasImportancias()).first;
      aparelho.tocar(
        ToqueAviso(
          tipo: TipoAviso.importancia,
          referenciaId: imp.id,
          data: imp.data,
        ),
      );
      await assentar(t);
      expect(find.text(imp.nome), findsWidgets);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('toque que abriu o app é tratado depois do login', (t) async {
      final repo = RepositorioMemoria(relogio: relogioFixo);
      await repo.entrar('julio@email.com', 'Senha@123');
      final atividade = (await repo.consultarAtividades(
        FiltroAtividades(data: DateTime(2025, 9, 29)),
      )).itens.first;
      repo.sair();
      final aparelho = _AparelhoFalso(
        abertura: ToqueAviso(
          tipo: TipoAviso.atividade,
          referenciaId: atividade.id,
          data: atividade.data,
        ),
      );
      await _abrir(t, aparelho, logado: false);
      expect(find.text('Bem-vindo de volta'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);

      await t.enterText(find.byType(TextField).at(0), 'julio@email.com');
      await t.enterText(find.byType(TextField).at(1), 'Senha@123');
      await t.tap(find.text('Entrar'));
      await assentar(t);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text(atividade.nome), findsWidgets);
    });
  });
}

AppScope _escopo(WidgetTester t) =>
    AppScope.of(t.element(find.byType(Scaffold).first));
