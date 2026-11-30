import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/modelos.dart';
import '../../state/app_scope.dart';
import '../../voz/voz.dart';
import '../../widgets/comuns.dart';
import 'controlador_assistente.dart';

const rotuloBotaoAssistente = 'Cadastrar por voz';
const avisoPrivacidade =
    'Sua fala é convertida em texto pelo próprio aparelho. Esse texto é '
    'enviado ao servidor do MinhaVida e ao provedor de IA para ser '
    'interpretado; o áudio não é enviado.';

/// Botão flutuante do microfone (canto inferior direito do Início).
class BotaoAssistente extends StatelessWidget {
  const BotaoAssistente({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'assistente',
      tooltip: rotuloBotaoAssistente,
      backgroundColor: Cores.primaria,
      foregroundColor: Cores.sobrePrimaria,
      onPressed: () => abrirAssistente(context),
      child: const Icon(
        Icons.mic_rounded,
        semanticLabel: rotuloBotaoAssistente,
      ),
    );
  }
}

/// Abre o painel da assistente. Ao concluir um cadastro, atualiza os dados
/// e abre a mesma tela que o formulário manual abriria.
Future<void> abrirAssistente(BuildContext context) async {
  final escopo = AppScope.of(context);
  final resultado = await showModalBottomSheet<SessaoAssistente>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Cores.cartao,
    builder: (_) => PainelAssistente(voz: criarVoz()),
  );
  if (resultado == null || resultado.etapa != EtapaAssistente.concluida) {
    return;
  }
  final tipo = resultado.tipo ?? TipoCadastroVoz.atividade;
  final data = resultado.data ?? escopo.hoje;
  escopo.dados.mudou();
  escopo.navegacao.ir(switch (tipo) {
    TipoCadastroVoz.atividade => IntencaoAba(
      Aba.atividades,
      data: data,
      limparFiltros: true,
    ),
    TipoCadastroVoz.importancia => IntencaoAba(
      Aba.importancias,
      filtroImportancia: FiltroImportancia.todos,
      destaqueId: resultado.registroId,
    ),
    TipoCadastroVoz.receita || TipoCadastroVoz.despesa => IntencaoAba(
      Aba.financeiro,
      ano: data.year,
      mes: data.month,
    ),
  });
  if (context.mounted) mostrarMensagem(context, tipo.mensagemSucesso);
}

/// Painel inferior: pergunta atual, estado, transcrição e resposta digitada.
class PainelAssistente extends StatefulWidget {
  const PainelAssistente({super.key, required this.voz});

  final Voz voz;

  @override
  State<PainelAssistente> createState() => _PainelAssistenteState();
}

class _PainelAssistenteState extends State<PainelAssistente> {
  ControladorAssistente? _c;
  final _texto = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= ControladorAssistente(
      repositorio: AppScope.of(context).repositorio,
      voz: widget.voz,
      aoTerminar: _aoTerminar,
    )..iniciar();
  }

  void _aoTerminar(SessaoAssistente sessao) {
    if (mounted) Navigator.of(context).pop(sessao);
  }

  @override
  void dispose() {
    // Fechar o painel (arrastar, voltar ou "Encerrar") descarta o rascunho.
    _c?.encerrar();
    _c?.dispose();
    _texto.dispose();
    super.dispose();
  }

  void _enviarDigitado() {
    final texto = _texto.text;
    if (texto.trim().isEmpty) return;
    _texto.clear();
    _c!.enviar(texto);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Cores.borda,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text('Assistente de voz', style: Txt.secao),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Encerrar'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _Pergunta(controlador: c),
              const SizedBox(height: 16),
              _Situacao(controlador: c),
              const SizedBox(height: 16),
              _Resposta(
                controlador: c,
                texto: _texto,
                aoEnviar: _enviarDigitado,
              ),
              const SizedBox(height: 12),
              const Text(avisoPrivacidade, style: Txt.pequeno),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pergunta extends StatelessWidget {
  const _Pergunta({required this.controlador});
  final ControladorAssistente controlador;

  @override
  Widget build(BuildContext context) {
    final c = controlador;
    if (c.estado == EstadoAssistente.erro) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            c.erro ?? 'Algo deu errado.',
            style: Txt.corpo.copyWith(color: Cores.perigo),
          ),
          const SizedBox(height: 12),
          BotaoPrimario(
            texto: 'Tentar novamente',
            onPressed: c.tentarNovamente,
          ),
        ],
      );
    }
    final texto = c.mensagem.isEmpty ? 'Preparando…' : c.mensagem;
    return Semantics(
      liveRegion: true,
      child: Text(texto, style: Txt.tituloForm),
    );
  }
}

class _Situacao extends StatelessWidget {
  const _Situacao({required this.controlador});
  final ControladorAssistente controlador;

  @override
  Widget build(BuildContext context) {
    final c = controlador;
    final (rotulo, icone, cor) = switch (c.estado) {
      EstadoAssistente.iniciando => (
        'Preparando…',
        Icons.hourglass_top,
        Cores.dica,
      ),
      EstadoAssistente.falando => (
        'Falando…',
        Icons.volume_up_rounded,
        Cores.primaria,
      ),
      EstadoAssistente.ouvindo => (
        'Ouvindo…',
        Icons.mic_rounded,
        Cores.sucesso,
      ),
      EstadoAssistente.pensando => (
        'Pensando…',
        Icons.more_horiz,
        Cores.primaria,
      ),
      EstadoAssistente.aguardando => (
        c.microfone
            ? 'Toque no microfone para responder ou digite abaixo.'
            : 'Microfone indisponível. Digite sua resposta.',
        Icons.keyboard_rounded,
        Cores.textoSuave,
      ),
      EstadoAssistente.erro => (
        'Sem resposta',
        Icons.error_outline,
        Cores.perigo,
      ),
      EstadoAssistente.encerrado => (
        'Concluído',
        Icons.check_circle_outline,
        Cores.sucesso,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icone, size: 18, color: cor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(rotulo, style: Txt.corpo.copyWith(color: cor)),
            ),
          ],
        ),
        if (c.transcricao.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '“${c.transcricao}”',
            style: Txt.corpo.copyWith(color: Cores.textoSuave),
          ),
        ],
      ],
    );
  }
}

class _Resposta extends StatelessWidget {
  const _Resposta({
    required this.controlador,
    required this.texto,
    required this.aoEnviar,
  });
  final ControladorAssistente controlador;
  final TextEditingController texto;
  final VoidCallback aoEnviar;

  @override
  Widget build(BuildContext context) {
    final c = controlador;
    final ativo = c.podeResponder;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: texto,
            enabled: ativo,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => aoEnviar(),
            decoration: const InputDecoration(
              hintText: 'Ou digite sua resposta',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Enviar resposta',
          onPressed: ativo ? aoEnviar : null,
          icon: const Icon(Icons.send_rounded),
        ),
        if (c.microfone)
          IconButton.filled(
            tooltip: 'Falar resposta',
            onPressed: c.estado == EstadoAssistente.aguardando ? c.ouvir : null,
            icon: const Icon(Icons.mic_rounded),
          ),
      ],
    );
  }
}
