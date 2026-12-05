import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'comuns.dart';

/// Estrutura das telas de cadastro: título com voltar, formulário rolável e
/// botões "Salvar" e "Cancelar" fixos na base.
class FormularioScaffold extends StatelessWidget {
  const FormularioScaffold({
    super.key,
    required this.titulo,
    required this.children,
    required this.textoSalvar,
    required this.onSalvar,
    this.salvando = false,
    this.subtitulo,
    this.erroGeral,
    this.cabecalho,
  });
  final String titulo;
  final String? subtitulo;
  final List<Widget> children;
  final String textoSalvar;
  final VoidCallback onSalvar;
  final bool salvando;
  final String? erroGeral;
  final Widget? cabecalho;

  @override
  Widget build(BuildContext context) {
    void sair() =>
        ProtecaoSaida.de(context)?.tentarSair() ?? Navigator.maybePop(context);
    return Scaffold(
      appBar: AppBar(
        leading: BotaoVoltar(onTap: sair),
        title: Semantics(header: true, child: Text(titulo)),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  Espaco.tela,
                  Espaco.x8,
                  Espaco.tela,
                  Espaco.x24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (subtitulo != null) ...[
                      Text(
                        subtitulo!,
                        style: Tipo.secundario.copyWith(
                          color: context.cores.textoSecundario,
                        ),
                      ),
                      const SizedBox(height: Espaco.x16),
                    ],
                    if (cabecalho != null) ...[
                      cabecalho!,
                      const SizedBox(height: Espaco.x16),
                    ],
                    ...children,
                  ],
                ),
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Espaco.tela,
                Espaco.x12,
                Espaco.tela,
                Espaco.x4,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (erroGeral != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Espaco.x8),
                      child: TextoAjuda(erroGeral!, erro: true),
                    ),
                  BotaoPrimario(
                    texto: textoSalvar,
                    textoCarregando: 'Salvando…',
                    onPressed: onSalvar,
                    carregando: salvando,
                  ),
                  TextButton(
                    onPressed: salvando ? null : sair,
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Término da repetição": Sem data final / Até uma data.
class TerminoRepeticao extends StatelessWidget {
  const TerminoRepeticao({
    super.key,
    required this.ateData,
    required this.controller,
    required this.aoMudar,
    required this.aoDigitar,
    this.erro,
  });
  final bool ateData;
  final TextEditingController controller;
  final ValueChanged<bool> aoMudar;
  final VoidCallback aoDigitar;
  final String? erro;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Rotulo('Término da repetição'),
        Segmentado<bool>(
          opcoes: const [false, true],
          valor: ateData,
          rotuloDe: (v) => v ? 'Até uma data' : 'Sem data final',
          aoMudar: aoMudar,
        ),
        if (ateData) ...[
          const SizedBox(height: 12),
          CampoData(
            rotulo: 'Data final',
            obrigatorio: true,
            controller: controller,
            erro: erro,
            onChanged: (_) => aoDigitar(),
          ),
        ],
      ],
    );
  }
}

/// Campos opcionais recolhidos para encurtar o cadastro. Abre sozinho quando
/// já há conteúdo ou um erro lá dentro.
class MaisDetalhes extends StatefulWidget {
  const MaisDetalhes({
    super.key,
    required this.resumo,
    required this.children,
    this.aberto = false,
  });

  /// O que há dentro ("descrição e repetição").
  final String resumo;
  final List<Widget> children;
  final bool aberto;

  @override
  State<MaisDetalhes> createState() => _MaisDetalhesState();
}

class _MaisDetalhesState extends State<MaisDetalhes> {
  late bool _aberto = widget.aberto;

  @override
  void didUpdateWidget(MaisDetalhes old) {
    super.didUpdateWidget(old);
    if (widget.aberto && !old.aberto) _aberto = true;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          expanded: _aberto,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _aberto = !_aberto),
            icon: Icon(_aberto ? Icons.expand_less : Icons.expand_more),
            label: Text(
              _aberto ? 'Menos detalhes' : 'Mais detalhes',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        if (!_aberto) TextoAjuda('Opcional: ${widget.resumo}.'),
        if (_aberto) ...[
          const SizedBox(height: Espaco.x16),
          ...widget.children,
        ],
      ],
    );
  }
}
