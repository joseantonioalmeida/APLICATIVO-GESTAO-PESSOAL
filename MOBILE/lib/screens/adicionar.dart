// O que dá para cadastrar: usado pelo "+" do menu e pelas ações rápidas do
// Início, para os dois nunca ficarem diferentes.
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../shell/rotas.dart';
import '../widgets/comuns.dart';
import 'assistente/painel_assistente.dart';

/// [data] é o dia sugerido para uma nova atividade.
List<Acao> acoesDeCadastro(BuildContext context, {required DateTime data}) => [
  Acao(
    rotuloAssistente,
    Icons.mic_none,
    () => abrirAssistente(context),
    curto: 'Assistente',
    desenho: IconeMicrofone(cor: context.cores.acao),
  ),
  Acao(
    'Nova atividade',
    Icons.format_list_bulleted,
    () => abrirFormAtividade(context, data: data),
  ),
  Acao(
    'Nova importância',
    Icons.event_outlined,
    () => abrirFormImportancia(context),
  ),
  Acao('Nova receita', Icons.north_east, () => abrirFormReceita(context)),
  Acao('Nova despesa', Icons.south_east, () => abrirFormDespesa(context)),
];
