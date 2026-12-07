import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'atualizacao/atualizacao.dart';
import 'atualizacao/aviso_atualizacao.dart';
import 'avisos/avisos_aparelho.dart';
import 'avisos/coordenador_avisos.dart';
import 'core/theme.dart';
import 'data/preferencia_tema.dart';
import 'data/preferencia_valores.dart';
import 'data/repositorio.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/restauracao_screen.dart';
import 'shell/barra_do_android.dart';
import 'shell/main_shell.dart';
import 'state/app_scope.dart';

/// Raiz do aplicativo Agefin.
class AgefinApp extends StatefulWidget {
  const AgefinApp({
    super.key,
    required this.repositorio,
    this.relogio,
    this.avisosAparelho,
    this.atualizador,
    this.tema,
    this.valores,
  });

  /// Mostrar ou ocultar valores (padrão: mostra, sem guardar).
  final ControleValores? valores;

  /// Escolha de tema (padrão: segue o sistema, sem guardar).
  final ControleTema? tema;

  final Repositorio repositorio;

  /// Atualização do APK (padrão: [criarAtualizadorAparelho]).
  final AtualizadorAparelho? atualizador;

  /// Notificações do aparelho (padrão: [criarAvisosAparelho]).
  final AvisosAparelho? avisosAparelho;

  /// Fonte de data/hora (permite fixar o "agora" em testes).
  final DateTime Function()? relogio;

  @override
  State<AgefinApp> createState() => _AgefinAppState();
}

class _AgefinAppState extends State<AgefinApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _navegacao = Navegacao();
  final _dados = BarramentoDados();
  late final _tema = widget.tema ?? ControleTema();
  late final _valores = widget.valores ?? ControleValores();
  late bool _logado = widget.repositorio.usuario != null;

  /// Há uma sessão guardada no aparelho esperando o servidor confirmá-la.
  late bool _restaurando = !_logado && widget.repositorio.aguardandoRestauracao;
  bool _semConexao = false;
  late final _avisos = CoordenadorAvisos(
    repositorio: widget.repositorio,
    aparelho: widget.avisosAparelho ?? criarAvisosAparelho(),
    relogio: widget.relogio ?? DateTime.now,
  );

  /// Aviso de nova versão: camada própria, acima das telas (não é uma rota,
  /// então login, logout e a restauração da sessão não o fecham).
  late final _atualizacao = ControleAtualizacao(
    repositorio: widget.repositorio,
    aparelho: widget.atualizador ?? criarAtualizadorAparelho(),
  );

  /// Aparelho de avisos preparado (permite entrar com a sessão retomada).
  late final Future<void> _preparado = _avisos.preparar();

  @override
  void initState() {
    super.initState();
    // Token recusado pelo servidor: volta ao login.
    widget.repositorio.aoSessaoExpirada = () {
      if (mounted && _logado) _sair();
    };
    _dados.addListener(_avisos.dadosMudaram);
    _preparado.whenComplete(() {
      if (mounted && _logado) _avisos.entrar();
    });
    if (_restaurando) _restaurar();
    // Aviso de nova versão: uma vez por abertura, logado ou não.
    unawaited(_atualizacao.verificar());
  }

  @override
  void dispose() {
    _dados.removeListener(_avisos.dadosMudaram);
    _avisos.dispose();
    _atualizacao.dispose();
    super.dispose();
  }

  Future<void> _restaurar() async {
    final resultado = await widget.repositorio.restaurarSessao();
    if (!mounted) return;
    switch (resultado) {
      case ResultadoRestauracao.restaurada:
        await _preparado;
        if (!mounted) return;
        _entrar();
        setState(() => _restaurando = false);
      case ResultadoRestauracao.semSessao:
        setState(() => _restaurando = false);
      case ResultadoRestauracao.semConexao:
        setState(() => _semConexao = true);
    }
  }

  void _tentarRestaurarDeNovo() {
    setState(() => _semConexao = false);
    _restaurar();
  }

  void _entrarComOutraConta() {
    widget.repositorio.sair(); // descarta a sessão guardada
    setState(() {
      _restaurando = false;
      _semConexao = false;
    });
  }

  void _entrar() {
    _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    _navegacao.irPara(Aba.inicio);
    setState(() => _logado = true);
    _avisos.entrar();
  }

  void _sair() {
    _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    _dados.mudou();
    setState(() => _logado = false);
    // Avisos agendados são da conta que saiu.
    _avisos.sair();
  }

  static SystemUiOverlayStyle _barrasDoSistema(Brightness tema) {
    final escuro = tema == Brightness.dark;
    return (escuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: escuro
              ? Brightness.light
              : Brightness.dark,
        );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repositorio: widget.repositorio,
      navegacao: _navegacao,
      dados: _dados,
      relogio: widget.relogio ?? DateTime.now,
      avisos: _avisos,
      tema: _tema,
      aoEntrar: _entrar,
      aoSair: _sair,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: _tema,
        builder: (context, modo, _) => MaterialApp(
          title: 'Agefin',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          theme: AppTema.claro(),
          darkTheme: AppTema.escuro(),
          themeMode: modo,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            // Ícones das barras do sistema legíveis no tema em uso.
            value: _barrasDoSistema(Theme.of(context).brightness),
            child: AreaDosBotoesDoAndroid(
              child: EscopoValores(
                controle: _valores,
                child: CamadaAtualizacao(
                  controle: _atualizacao,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          home: _restaurando
              ? RestauracaoScreen(
                  semConexao: _semConexao,
                  aoTentarNovamente: _tentarRestaurarDeNovo,
                  aoEntrarComOutraConta: _entrarComOutraConta,
                )
              : _logado
              ? MainShell(key: ValueKey(widget.repositorio.usuario?.id))
              : const LoginScreen(),
        ),
      ),
    );
  }
}
