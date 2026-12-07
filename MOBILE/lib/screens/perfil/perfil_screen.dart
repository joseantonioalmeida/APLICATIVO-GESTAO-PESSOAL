import 'package:flutter/material.dart';

import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';

/// Área de Perfil (aberta pelo avatar do Início).
class PerfilScreen extends StatelessWidget {
  const PerfilScreen({super.key});

  static const _temas = {
    ThemeMode.system: 'Sistema',
    ThemeMode.light: 'Claro',
    ThemeMode.dark: 'Escuro',
  };

  Future<void> _sair(BuildContext context) async {
    final escopo = AppScope.of(context);
    final sair = await confirmar(
      context,
      titulo: 'Sair da sua conta?',
      mensagem: 'Para voltar, informe seu e-mail e sua senha.',
      confirmarTexto: 'Sair da conta',
      cancelarTexto: 'Continuar aqui',
      perigo: true,
    );
    if (sair) {
      escopo.repositorio.sair();
      escopo.aoSair();
    }
  }

  @override
  Widget build(BuildContext context) {
    final escopo = AppScope.of(context);
    final u = escopo.repositorio.usuario;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: barraDoTopo(
        context,
        leading: const BotaoVoltar(),
        titulo: Semantics(header: true, child: const Text('Perfil')),
      ),
      body: Builder(
        builder: (ctx) => ListView(
          padding: comBarras(
            ctx,
            const EdgeInsets.fromLTRB(
              Espaco.tela,
              Espaco.x8,
              Espaco.tela,
              Espaco.x24,
            ),
          ),
          children: [
            Secao(
              titulo: 'Sua conta',
              children: [
                LinhaDado('Nome completo', u?.nome ?? '-'),
                LinhaDado('E-mail', u?.email ?? '-'),
                LinhaDado(
                  'Data de nascimento',
                  u == null ? '-' : Fmt.data(u.nascimento),
                ),
              ],
            ),
            const SizedBox(height: Espaco.x24),
            const TituloSecao('Aparência'),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: escopo.tema,
              builder: (context, modo, _) => Segmentado<ThemeMode>(
                opcoes: _temas.keys.toList(),
                valor: modo,
                rotuloDe: (m) => _temas[m]!,
                aoMudar: escopo.tema.escolher,
              ),
            ),
            const TextoAjuda('Em "Sistema", o app acompanha o seu aparelho.'),
            const SizedBox(height: Espaco.x32),
            BotaoDestrutivo(
              texto: 'Sair da conta',
              icone: Icons.logout,
              onPressed: () => _sair(context),
            ),
          ],
        ),
      ),
    );
  }
}
