import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/repositorio.dart';
import 'avisos_aparelho.dart';

/// Mantém o sino e as notificações do aparelho em dia enquanto há sessão.
///
/// - Sino: recarrega a contagem de não lidas a cada [intervalo], ao voltar
///   para o aplicativo e depois de qualquer alteração de dados.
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
  });

  final Repositorio repositorio;
  final AvisosAparelho aparelho;
  final Duration intervalo;
  final Duration intervaloAgenda;

  Timer? _timer;
  Timer? _espera;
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
  /// reagenda os avisos do aparelho.
  Future<void> atualizar({bool agenda = false}) async {
    if (!_ativo) return;
    final n = await _seguroValor(repositorio.totalNaoLidas);
    if (n != null && _ativo) _definirNaoLidas(n);
    final ultima = _ultimaAgenda;
    final vencida =
        ultima == null || DateTime.now().difference(ultima) >= intervaloAgenda;
    if (!aparelho.suportado || !(agenda || vencida)) return;
    final avisos = await _seguroValor(repositorio.agendaAvisos);
    if (avisos == null || !_ativo) return;
    _ultimaAgenda = DateTime.now();
    await _seguro(() => aparelho.sincronizar(avisos));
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
    _timer = _espera = null;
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
