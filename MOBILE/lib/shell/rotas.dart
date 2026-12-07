import 'package:flutter/material.dart';

import '../models/modelos.dart';
import '../screens/atividades/atividade_form_screen.dart';
import '../screens/financeiro/movimentacao_form_screen.dart';
import '../screens/financeiro/movimentacoes_screen.dart';
import '../screens/importancias/importancia_form_screen.dart';
import '../screens/perfil/notificacoes_screen.dart';
import '../screens/perfil/perfil_screen.dart';

export '../screens/detalhes.dart';

/// Atalhos de navegação para as telas de cadastro e consultas.

Future<void> abrirFormAtividade(
  BuildContext context, {
  DateTime? data,
  Atividade? editar,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AtividadeFormScreen(dataInicial: data, editar: editar),
    ),
  );
}

Future<void> abrirPerfil(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PerfilScreen()));

Future<void> abrirFormImportancia(BuildContext context, {Importancia? editar}) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ImportanciaFormScreen(editar: editar)),
  );
}

Future<bool?> abrirFormReceita(BuildContext context) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => const MovimentacaoFormScreen(tipo: TipoMov.receita),
    ),
  );
}

Future<bool?> abrirFormDespesa(
  BuildContext context, {
  Importancia? importancia,
}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => MovimentacaoFormScreen(
        tipo: TipoMov.despesa,
        importancia: importancia,
      ),
    ),
  );
}

/// Edição de um lançamento existente (receita ou despesa).
Future<bool?> abrirFormMovimentacao(BuildContext context, Movimentacao m) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => MovimentacaoFormScreen(tipo: m.tipo, editar: m),
    ),
  );
}

Future<void> abrirMovimentacoes(
  BuildContext context, {
  required int ano,
  required int mes,
  TipoMov? tipo,
  String? categoria,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => MovimentacoesScreen(
        ano: ano,
        mes: mes,
        tipo: tipo,
        categoria: categoria,
      ),
    ),
  );
}

Future<void> abrirNotificacoes(BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const NotificacoesScreen()));
}
