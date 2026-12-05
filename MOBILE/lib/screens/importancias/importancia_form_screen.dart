import 'package:flutter/material.dart';

import '../../core/categorias.dart';
import '../../core/formatadores.dart';
import '../../core/theme.dart';
import '../../core/validadores.dart';
import '../../models/modelos.dart';
import '../../shell/rotas.dart';
import '../../state/app_scope.dart';
import '../../widgets/comuns.dart';
import '../../widgets/formulario.dart';

/// Tela 8 - Cadastrar importância (e edição).
class ImportanciaFormScreen extends StatefulWidget {
  const ImportanciaFormScreen({super.key, this.editar});
  final Importancia? editar;

  @override
  State<ImportanciaFormScreen> createState() => _ImportanciaFormScreenState();
}

class _ImportanciaFormScreenState extends State<ImportanciaFormScreen> {
  final _nome = TextEditingController();
  final _data = TextEditingController();
  final _valor = TextEditingController();
  final _descricao = TextEditingController();
  final _dataFinal = TextEditingController();

  String? _categoria;
  bool _temDespesa = false;
  int? _horario;
  Periodicidade _repetir = Periodicidade.nenhuma;
  bool _ateData = false;

  final _erros = <String, String?>{};
  String? _erroGeral;
  bool _salvando = false;
  bool _iniciado = false;
  late String _assinaturaInicial;

  bool get _edicao => widget.editar != null;
  bool get _paga => widget.editar?.paga ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    final e = widget.editar;
    if (e != null) {
      _nome.text = e.nome;
      _categoria = e.categoria;
      _data.text = Fmt.data(e.data);
      _temDespesa = e.temDespesa;
      if (e.temDespesa) _valor.text = Fmt.valorSemSimbolo(e.valorPrevisto);
      _horario = e.horario;
      _descricao.text = e.descricao;
    }
    _assinaturaInicial = _assinatura();
  }

  @override
  void dispose() {
    for (final c in [_nome, _data, _valor, _descricao, _dataFinal]) {
      c.dispose();
    }
    super.dispose();
  }

  String _assinatura() => [
    _nome.text,
    _categoria,
    _data.text,
    _temDespesa,
    _valor.text,
    _horario,
    _repetir.name,
    _ateData,
    _dataFinal.text,
    _descricao.text,
  ].join('|');

  bool get _alterado => _assinatura() != _assinaturaInicial;

  void _limpa(String campo) {
    if (_erros[campo] != null) setState(() => _erros[campo] = null);
  }

  Future<void> _mudarDespesa(bool v) async {
    if (v == _temDespesa) return;
    if (!v && _valor.text.trim().isNotEmpty) {
      final ok = await confirmar(
        context,
        titulo: 'Remover o valor previsto?',
        mensagem: 'Ao escolher “Não”, o valor digitado será removido.',
        confirmarTexto: 'Remover valor',
        perigo: true,
      );
      if (!ok || !mounted) return;
      _valor.clear();
    }
    setState(() {
      _temDespesa = v;
      _erros['valor'] = null;
    });
  }

  ImportanciaForm? _validar() {
    final hoje = AppScope.of(context).hoje;
    final erros = <String, String?>{};
    erros['nome'] = Valida.nome(_nome.text, 'Informe o nome da importância');
    erros['categoria'] = _categoria == null ? 'Selecione uma categoria' : null;
    final data = Conv.data(_data.text);
    erros['data'] = data == null ? 'Informe uma data válida' : null;

    var valor = 0;
    if (_temDespesa) {
      final (c, e) = Valida.valor(
        _valor.text,
        mensagemInvalido: 'Informe um valor previsto maior que zero',
      );
      erros['valor'] = e;
      valor = c ?? 0;
    }

    DateTime? dataFinal;
    if (_repetir != Periodicidade.nenhuma && _ateData) {
      dataFinal = Conv.data(_dataFinal.text);
      if (dataFinal == null) {
        erros['dataFinal'] = 'Informe uma data válida';
      } else if (data != null && dataFinal.isBefore(data)) {
        erros['dataFinal'] =
            'A data final não pode ser anterior à primeira ocorrência';
      }
    }

    // Data passada não impede o cadastro (apenas é informada na tela).
    if (data != null && data.isBefore(hoje)) {
      // sem erro
    }

    setState(() {
      _erros
        ..clear()
        ..addAll(erros);
      _erroGeral = null;
    });
    if (erros.values.any((e) => e != null)) return null;
    return ImportanciaForm(
      nome: _nome.text.trim(),
      categoria: _categoria!,
      data: data!,
      temDespesa: _temDespesa,
      valorPrevisto: valor,
      horario: _horario,
      periodicidade: _repetir,
      dataFinal: dataFinal,
      descricao: _descricao.text.trim(),
    );
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final form = _validar();
    if (form == null) return;
    final escopo = AppScope.of(context);
    final repo = escopo.repositorio;

    var alcance = EscopoSerie.somenteEsta;
    final e = widget.editar;
    if (e != null && e.serieId != null && !e.concluida) {
      final r = await perguntarEscopo(
        context,
        titulo: 'Editar importância recorrente',
        confirmar: 'Salvar alterações',
      );
      if (r == null || !mounted) return;
      alcance = r;
    }

    setState(() {
      _salvando = true;
      _erroGeral = null;
    });
    try {
      Importancia salva;
      if (e == null) {
        salva = await repo.criarImportancia(form);
      } else {
        await repo.editarImportancia(e.id, form, alcance);
        salva = e;
      }
      if (!mounted) return;
      escopo.dados.mudou();
      ProtecaoSaida.de(context)?.liberar();
      escopo.navegacao.ir(
        IntencaoAba(
          Aba.importancias,
          filtroImportancia: FiltroImportancia.todos,
          destaqueId: salva.id,
        ),
      );
      Navigator.of(context).pop();
      mostrarMensagem(
        context,
        e == null
            ? 'Importância cadastrada com sucesso'
            : 'Importância atualizada com sucesso',
      );
    } on ErroApp catch (er) {
      if (mounted) setState(() => _erroGeral = er.mensagem);
    } catch (_) {
      if (mounted) {
        setState(
          () => _erroGeral =
              'Não foi possível salvar a importância. Tente novamente',
        );
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoje = AppScope.of(context).hoje;
    final dataDigitada = Conv.data(_data.text);
    final dataPassada = dataDigitada != null && dataDigitada.isBefore(hoje);

    return ProtecaoSaida(
      alterado: () => _alterado,
      pergunta: 'Deseja sair sem salvar a importância?',
      bloqueado: _salvando,
      child: FormularioScaffold(
        titulo: _edicao ? 'Editar importância' : 'Cadastrar importância',
        textoSalvar: _edicao ? 'Salvar alterações' : 'Salvar importância',
        salvando: _salvando,
        onSalvar: _salvar,
        erroGeral: _erroGeral,
        children: [
          CampoTexto(
            rotulo: 'Nome da importância',
            obrigatorio: true,
            ajuda: 'Ex.: Pagamento da internet',
            controller: _nome,
            maxCaracteres: 100,
            capitalizacao: TextCapitalization.sentences,
            erro: _erros['nome'],
            onChanged: (_) {
              _limpa('nome');
              setState(() {});
            },
          ),
          const SizedBox(height: Espaco.x16),
          CampoSelecao<String>(
            rotulo: 'Categoria',
            obrigatorio: true,
            dica: 'Selecione uma categoria',
            valor: _categoria,
            opcoes: Categorias.importancias,
            rotuloDe: (c) => c,
            erro: _erros['categoria'],
            aoEscolher: (c) => setState(() {
              _categoria = c;
              _erros['categoria'] = null;
            }),
          ),
          const SizedBox(height: Espaco.x16),
          CampoData(
            rotulo: 'Data do compromisso ou vencimento',
            obrigatorio: true,
            controller: _data,
            erro: _erros['data'],
            onChanged: (_) {
              _limpa('data');
              setState(() {});
            },
          ),
          if (dataPassada && _erros['data'] == null)
            const TextoAjuda(
              'Esta data já passou: a importância aparecerá como atrasada.',
            ),
          const SizedBox(height: Espaco.x16),
          const Rotulo('Possui despesa?', obrigatorio: true),
          Segmentado<bool>(
            opcoes: const [true, false],
            valor: _temDespesa,
            rotuloDe: (v) => v ? 'Sim' : 'Não',
            habilitado: !_paga,
            aoMudar: _mudarDespesa,
          ),
          if (_paga)
            const TextoAjuda(
              'Esta importância já foi paga. Altere o pagamento em “Ver despesa”.',
            ),
          if (_temDespesa) ...[
            const SizedBox(height: Espaco.x16),
            CampoValor(
              rotulo: 'Valor previsto',
              obrigatorio: true,
              controller: _valor,
              erro: _erros['valor'],
              onChanged: (_) => _limpa('valor'),
            ),
            if (_erros['valor'] == null)
              const TextoAjuda('Maior que zero, com até duas casas decimais.'),
          ],
          const SizedBox(height: Espaco.x24),
          MaisDetalhes(
            resumo: _edicao
                ? 'horário e descrição'
                : 'horário, repetição e descrição',
            aberto:
                _horario != null ||
                _descricao.text.isNotEmpty ||
                _erros['dataFinal'] != null,
            children: [
              CampoHora(
                rotulo: 'Horário (opcional)',
                valor: _horario,
                dica: '--:--',
                aoLimpar: () => setState(() => _horario = null),
                aoEscolher: (v) => setState(() => _horario = v),
              ),
              const SizedBox(height: Espaco.x16),
              if (_edicao)
                const TextoAjuda(
                  'A repetição é escolhida no cadastro e não pode ser '
                  'mudada aqui.',
                )
              else
                CampoSelecao<Periodicidade>(
                  rotulo: 'Repetir (opcional)',
                  valor: _repetir,
                  opcoes: Periodicidade.values,
                  rotuloDe: (p) => p.rotulo,
                  aoEscolher: (p) => setState(() => _repetir = p),
                ),
              if (_repetir != Periodicidade.nenhuma && !_edicao) ...[
                const SizedBox(height: Espaco.x16),
                TerminoRepeticao(
                  ateData: _ateData,
                  controller: _dataFinal,
                  erro: _erros['dataFinal'],
                  aoMudar: (v) => setState(() => _ateData = v),
                  aoDigitar: () => _limpa('dataFinal'),
                ),
              ],
              const SizedBox(height: Espaco.x16),
              CampoTexto(
                rotulo: 'Descrição ou referência (opcional)',
                ajuda: 'Ex.: Vivo Fibra',
                controller: _descricao,
                linhas: 2,
                maxCaracteres: 200,
                contador: '${_descricao.text.length}/200',
                capitalizacao: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
          const SizedBox(height: Espaco.x16),
          _AvisoAutomatico(horario: _horario),
        ],
      ),
    );
  }
}

/// O lembrete é automático (8.5.6): informa quando o usuário será avisado.
class _AvisoAutomatico extends StatelessWidget {
  const _AvisoAutomatico({required this.horario});
  final int? horario;

  @override
  Widget build(BuildContext context) {
    final hora = Fmt.hora(Lembrete.automatico(horario).horario);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(
            Icons.notifications_none,
            size: 20,
            color: context.cores.textoSecundario,
          ),
        ),
        const SizedBox(width: Espaco.x8),
        Expanded(
          child: Text(
            'Você será avisado no dia do vencimento, às $hora, no '
            'celular e no sino do aplicativo.',
            style: Tipo.secundario.copyWith(
              color: context.cores.textoSecundario,
            ),
          ),
        ),
      ],
    );
  }
}
