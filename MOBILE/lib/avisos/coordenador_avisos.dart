import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/repositorio.dart';
import 'avisos_aparelho.dart';

/// Mantém o sino e as notificações do aparelho em dia enquanto há sessão.
///
/// - Sino: acende no horário de cada aviso da agenda (o mesmo da notificação
///   do aparelho); além disso, recarrega a contagem de não lidas a cada
///   [intervalo], ao voltar para o aplicativo e depois de alterações.
/// - Aparelho: reagenda os avisos dos próximos dias ao entrar, ao voltar
///   para o aplicativo, depois de alterações e a cada [intervaloAgenda].
///
/// Falhas de rede ou do aparelho nunca interrompem o uso do aplicativo: o
/// próximo ciclo tenta de novo.
class CoordenadorAvisos extends ChangeNotifier with WidgetsBindingObserver {
  CoordenadorAvisos({
    required this.repositorio,
    required this.aparelho,
    this.intervalo = const Duration(minutes: 1),
    this.intervaloAgenda = const Duration(minutes: 15),
    this.relogio = DateTime.now,
  });

  final Repositorio repositorio;
  final AvisosAparelho aparelho;
  final Duration intervalo;
  final Duration intervaloAgenda;

  /// Fonte de data/hora (a mesma do aplicativo; fixa nos testes).
  final DateTime Function() relogio;

  /// Esperas entre as consultas ao sino depois que o horário de um aviso
  /// chega, até o servidor tê-lo gravado (cerca de um minuto no total).
  static const _insistencias = [1, 2, 4, 8, 15, 30];

  /// Margem em torno de um horário "tocando agora".
  static const _margem = Duration(seconds: 5);

  Timer? _timer;
  Timer? _espera;

  /// Próximo horário de aviso e as novas tentativas depois dele.
  Timer? _alarme;
  Timer? _insistencia;
  final _horarios = <DateTime>{};
  bool _ativo = false;
  bool _iniciado = false;
  bool _descartado = false;
  DateTime? _ultimaAgenda;
  ToqueAviso? _toquePendente;
  void Function(ToqueAviso)? _aoTocar;

  int _naoLidas = 0;

  /// Notificações do sino ainda não lidas.
  int get naoLidas => _naoLidas;

  /// `null` enquanto não se sabe; falso se o usuário recusou a permissão.
  bool? permissaoAparelho;

  /// Prepara o aparelho e guarda o toque que abriu o aplicativo, se houver.
  Future<void> preparar() async {
    if (_iniciado) return;
    _iniciado = true;
    await _seguro(() async {
      await aparelho.iniciar(_tocou);
      _toquePendente ??= await aparelho.toqueDeAbertura();
    });
  }

  /// Quem trata os toques (a estrutura principal, com sessão aberta).
  /// Um toque recebido antes disso é entregue assim que houver tratador.
  set aoTocar(void Function(ToqueAviso)? tratador) {
    _aoTocar = tratador;
    final pendente = _toquePendente;
    if (tratador != null && pendente != null) {
      _toquePendente = null;
      tratador(pendente);
    }
  }

  void _tocou(ToqueAviso toque) {
    final tratador = _aoTocar;
    if (tratador == null) {
      _toquePendente = toque; // ainda no login: trata depois de entrar
    } else {
      tratador(toque);
    }
  }

  /// Sessão aberta: começa a acompanhar e agenda os avisos.
  void entrar() {
    if (_ativo || _descartado) return;
    _ativo = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(intervalo, (_) => atualizar());
    unawaited(atualizar(agenda: true));
  }

  /// Sessão encerrada: para de acompanhar e remove os avisos agendados.
  Future<void> sair() async {
    if (!_ativo) return;
    _ativo = false;
    _pararTimers();
    WidgetsBinding.instance.removeObserver(this);
    _horarios.clear();
    _ultimaAgenda = null;
    _definirNaoLidas(0);
    await _seguro(aparelho.limpar);
  }

  /// Pede a permissão de notificações do aparelho; devolve se foi negada
  /// agora (para avisar que os lembretes ficam só no sino).
  Future<bool> pedirPermissao() async {
    if (!aparelho.suportado || permissaoAparelho != null) return false;
    final permitido = await _seguroValor(aparelho.pedirPermissao) ?? false;
    permissaoAparelho = permitido;
    if (permitido) unawaited(atualizar(agenda: true));
    return !permitido;
  }

  /// Dados alterados (cadastro, edição, conclusão…): atualiza logo depois.
  void dadosMudaram() {
    if (!_ativo) return;
    _espera?.cancel();
    _espera = Timer(
      const Duration(milliseconds: 800),
      () => atualizar(agenda: true),
    );
  }

  /// Recarrega o sino e, se [agenda] ou se já passou [intervaloAgenda],
  /// relê a agenda: ela marca quando o sino deve acender e o que o aparelho
  /// deve notificar.
  Future<void> atualizar({bool agenda = false}) async {
    if (!_ativo) return;
    await _contar();
    final ultima = _ultimaAgenda;
    final vencida =
        ultima == null || relogio().difference(ultima) >= intervaloAgenda;
    if (!(agenda || vencida)) return;
    final avisos = await _seguroValor(repositorio.agendaAvisos);
    if (avisos == null || !_ativo) return;
    _ultimaAgenda = relogio();
    _programar(avisos.map((a) => a.quando));
    if (aparelho.suportado) {
      await _seguro(() => aparelho.sincronizar(avisos));
    }
  }

  Future<void> _contar() async {
    final n = await _seguroValor(repositorio.totalNaoLidas);
    if (n != null && _ativo) _definirNaoLidas(n);
  }

  void _programar(Iterable<DateTime> quando) {
    final agora = relogio().toUtc();
    // A agenda nova só traz horários futuros: um que está tocando agora não
    // pode ser esquecido só porque ela foi relida nesse instante.
    _horarios
      ..retainWhere((h) => h.difference(agora).abs() <= _margem)
      ..addAll(quando.map((q) => q.toUtc()).where((q) => q.isAfter(agora)));
    _armarAlarme();
  }

  void _armarAlarme() {
    _alarme?.cancel();
    _alarme = null;
    if (_horarios.isEmpty) return;
    final proximo = _horarios.reduce((a, b) => a.isBefore(b) ? a : b);
    final falta = proximo.difference(relogio().toUtc());
    _alarme = Timer(falta.isNegative ? Duration.zero : falta, _chegouAHora);
  }

  void _chegouAHora() {
    if (!_ativo) return;
    final limite = relogio().toUtc().add(const Duration(seconds: 1));
    _horarios.removeWhere((h) => !h.isAfter(limite));
    _armarAlarme();
    _insistir(0, _naoLidas);
  }

  /// Consulta o sino até a contagem passar de [antes] (o aviso apareceu).
  void _insistir(int tentativa, int antes) {
    _insistencia?.cancel();
    if (tentativa >= _insistencias.length) return;
    _insistencia = Timer(Duration(seconds: _insistencias[tentativa]), () async {
      await _contar();
      if (_ativo && _naoLidas <= antes) _insistir(tentativa + 1, antes);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(atualizar(agenda: true));
    }
  }

  void _definirNaoLidas(int n) {
    if (n == _naoLidas || _descartado) return;
    _naoLidas = n;
    notifyListeners();
  }

  void _pararTimers() {
    _timer?.cancel();
    _espera?.cancel();
    _alarme?.cancel();
    _insistencia?.cancel();
    _timer = _espera = _alarme = _insistencia = null;
  }

  Future<void> _seguro(Future<void> Function() acao) async {
    try {
      await acao();
    } on Object catch (e) {
      debugPrint('Avisos: $e');
    }
  }

  Future<T?> _seguroValor<T>(Future<T> Function() acao) async {
    try {
      return await acao();
    } on Object catch (e) {
      debugPrint('Avisos: $e');
      return null;
    }
  }

  @override
  void dispose() {
    _descartado = true;
    if (_ativo) WidgetsBinding.instance.removeObserver(this);
    _ativo = false;
    _pararTimers();
    super.dispose();
  }
}
