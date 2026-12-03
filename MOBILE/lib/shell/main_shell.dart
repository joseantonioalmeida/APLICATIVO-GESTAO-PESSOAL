import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../avisos/avisos_aparelho.dart';
import '../avisos/coordenador_avisos.dart';

import '../screens/assistente/painel_assistente.dart';
import '../screens/atividades/atividades_screen.dart';
import '../screens/detalhes.dart';
import '../screens/financeiro/financeiro_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/importancias/importancias_screen.dart';
import '../screens/perfil/perfil_screen.dart';
import '../state/app_scope.dart';
import '../widgets/comuns.dart';

/// Estrutura principal: cinco abas com navegação inferior fixa
/// (Início, Atividades, Financeiro, Importâncias e Perfil).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  Navegacao? _nav;
  CoordenadorAvisos? _avisos;

  /// Abas já abertas: cada uma só é montada (e consulta o servidor) na
  /// primeira visita, e depois fica guardada.
  final _visitadas = <Aba>{};

  static const _telas = <Aba, Widget>{
    Aba.inicio: HomeScreen(),
    Aba.atividades: AtividadesScreen(),
    Aba.financeiro: FinanceiroScreen(),
    Aba.importancias: ImportanciasScreen(),
    Aba.perfil: PerfilScreen(),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final escopo = AppScope.of(context);
    final n = escopo.navegacao;
    if (_nav != n) {
      _nav?.removeListener(_aoMudar);
      _nav = n..addListener(_aoMudar);
    }
    if (_avisos != escopo.avisos) {
      _avisos?.aoTocar = null;
      _avisos = escopo.avisos;
      // Depois do primeiro quadro: a navegação já existe para o toque.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _avisos?.aoTocar = _abrirToque;
        _pedirPermissao();
      });
    }
  }

  @override
  void dispose() {
    _nav?.removeListener(_aoMudar);
    _avisos?.aoTocar = null;
    super.dispose();
  }

  /// Notificação do aparelho tocada: abre a atividade ou a importância.
  void _abrirToque(ToqueAviso toque) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    abrirAviso(
      context,
      tipo: toque.tipo,
      referenciaId: toque.referenciaId,
      data: toque.data,
    );
  }

  /// 8.5.6: a recusa não impede nada; os lembretes ficam no sino.
  Future<void> _pedirPermissao() async {
    final negou = await _avisos?.pedirPermissao() ?? false;
    if (negou && mounted) {
      mostrarMensagem(
        context,
        'Notificações do aparelho desativadas. Os lembretes continuarão '
        'disponíveis no sino do aplicativo.',
      );
    }
  }

  void _aoMudar() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navegacao;
    _visitadas.add(nav.aba);
    return PopScope(
      canPop: nav.aba == Aba.inicio,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.irPara(Aba.inicio);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: IndexedStack(
            index: nav.aba.index,
            children: [
              for (final aba in Aba.values)
                _visitadas.contains(aba)
                    ? _telas[aba]!
                    : const SizedBox.shrink(),
            ],
          ),
          // Assistente de voz em todas as abas, menos no Perfil.
          floatingActionButton: nav.aba == Aba.perfil
              ? null
              : const BotaoAssistente(),
          bottomNavigationBar: BarraNavegacao(
            atual: nav.aba,
            onTap: nav.irPara,
          ),
        ),
      ),
    );
  }
}
