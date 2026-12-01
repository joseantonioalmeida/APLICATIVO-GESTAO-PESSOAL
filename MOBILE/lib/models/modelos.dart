import 'package:flutter/material.dart';

/// Erro de negócio com mensagem pronta para exibir ao usuário.
class ErroApp implements Exception {
  const ErroApp(
    this.mensagem, {
    this.campo,
    this.codigo,
    this.status,
    this.detalhes,
  });
  final String mensagem;
  final String? campo;

  /// Código de negócio devolvido pela API (ex.: `IMPORTANCIA_JA_PAGA`).
  final String? codigo;

  /// Status HTTP, quando o erro veio da API.
  final int? status;

  /// Dados extras do erro (ex.: estado atual da conversa da assistente).
  final Map<String, dynamic>? detalhes;
  @override
  String toString() => mensagem;
}

enum Prioridade {
  baixa('Baixa', Color(0xFF34D399)),
  media('Média', Color(0xFFFCC431)),
  alta('Alta', Color(0xFFFF7E96));

  const Prioridade(this.rotulo, this.cor);
  final String rotulo;
  final Color cor;
}

enum Periodicidade {
  nenhuma('Não repetir'),
  diaria('Diariamente'),
  semanal('Semanalmente'),
  mensal('Mensalmente'),
  anual('Anualmente');

  const Periodicidade(this.rotulo);
  final String rotulo;

  /// "Repete diariamente", "Repete anualmente"...
  String get textoRepete {
    switch (this) {
      case Periodicidade.nenhuma:
        return '';
      case Periodicidade.diaria:
        return 'Repete diariamente';
      case Periodicidade.semanal:
        return 'Repete semanalmente';
      case Periodicidade.mensal:
        return 'Repete mensalmente';
      case Periodicidade.anual:
        return 'Repete anualmente';
    }
  }
}

enum TipoMov {
  receita('Receita'),
  despesa('Despesa');

  const TipoMov(this.rotulo);
  final String rotulo;
}

enum EscopoSerie { somenteEsta, estaEProximas }

class Usuario {
  const Usuario({
    required this.id,
    required this.nome,
    required this.email,
    required this.nascimento,
  });
  final String id;
  final String nome;
  final String email;
  final DateTime nascimento;

  String get primeiroNome => nome.trim().split(RegExp(r'\s+')).first;

  String get iniciais {
    final p = nome.trim().split(RegExp(r'\s+'));
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first[0] + p.last[0]).toUpperCase();
  }
}

class Atividade {
  Atividade({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.prioridade,
    required this.data,
    required this.inicio,
    required this.fim,
    required this.criadoEm,
    this.descricao = '',
    this.serieId,
    this.numero,
    this.periodicidade = Periodicidade.nenhuma,
    this.concluidaEm,
    this.excluida = false,
  });

  final String id;
  String nome;
  String categoria;
  Prioridade prioridade;
  DateTime data;
  int inicio; // minutos desde 00:00
  int fim;
  final DateTime criadoEm;
  String descricao;
  final String? serieId;
  final int? numero;
  Periodicidade periodicidade;
  DateTime? concluidaEm;
  bool excluida;

  bool get concluida => concluidaEm != null;
  int get duracaoMin => fim - inicio;

  /// Prévia da descrição: até 30 caracteres, com reticências.
  String get previa =>
      descricao.length <= 30 ? descricao : '${descricao.substring(0, 30)}…';

  Atividade copia() => Atividade(
    id: id,
    nome: nome,
    categoria: categoria,
    prioridade: prioridade,
    data: data,
    inicio: inicio,
    fim: fim,
    criadoEm: criadoEm,
    descricao: descricao,
    serieId: serieId,
    numero: numero,
    periodicidade: periodicidade,
    concluidaEm: concluidaEm,
    excluida: excluida,
  );
}

/// Lembrete de uma importância. É automático: no dia do compromisso, no
/// horário dele ou, sem horário, às 09:00 (não há como desativar).
class Lembrete {
  const Lembrete({required this.diasAntes, required this.horario});

  /// Regra automática a partir do horário opcional do compromisso.
  const Lembrete.automatico(int? horarioCompromisso)
    : diasAntes = 0,
      horario = horarioCompromisso ?? horarioPadrao;

  /// 09:00, em minutos desde 00:00.
  static const horarioPadrao = 9 * 60;

  final int diasAntes; // sempre 0 (no dia) na regra atual
  final int horario; // minutos desde 00:00
}

class Importancia {
  Importancia({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.data,
    required this.criadoEm,
    this.horario,
    this.temDespesa = false,
    this.valorPrevisto = 0,
    this.descricao = '',
    this.serieId,
    this.numero,
    this.periodicidade = Periodicidade.nenhuma,
    this.lembrete,
    this.concluidaEm,
    this.movimentacaoId,
    this.excluida = false,
  });

  final String id;
  String nome;
  String categoria;
  DateTime data;
  final DateTime criadoEm;
  int? horario;
  bool temDespesa;
  int valorPrevisto; // centavos
  String descricao;
  final String? serieId;
  final int? numero;
  Periodicidade periodicidade;
  Lembrete? lembrete;
  DateTime? concluidaEm;
  String? movimentacaoId;
  bool excluida;

  /// Preenchidos pelo repositório quando há despesa vinculada.
  int? valorPago; // centavos
  DateTime? dataPagamento;

  bool get concluida => concluidaEm != null;
  bool get paga => movimentacaoId != null;

  Importancia copia() => Importancia(
    id: id,
    nome: nome,
    categoria: categoria,
    data: data,
    criadoEm: criadoEm,
    horario: horario,
    temDespesa: temDespesa,
    valorPrevisto: valorPrevisto,
    descricao: descricao,
    serieId: serieId,
    numero: numero,
    periodicidade: periodicidade,
    lembrete: lembrete,
    concluidaEm: concluidaEm,
    movimentacaoId: movimentacaoId,
    excluida: excluida,
  );
}

class Movimentacao {
  Movimentacao({
    required this.id,
    required this.tipo,
    required this.nome,
    required this.valor,
    required this.categoria,
    required this.data,
    required this.criadoEm,
    this.descricao = '',
    this.contraparte = '',
    this.forma,
    this.importanciaId,
  });

  final String id;
  final TipoMov tipo;
  String nome;
  int valor; // centavos, sempre positivo
  String categoria;
  DateTime data;
  final DateTime criadoEm;
  String descricao;
  String contraparte; // origem/pagador ou destinatário/estabelecimento
  String? forma;
  String? importanciaId;

  bool get receita => tipo == TipoMov.receita;
}

/// Origem de uma notificação do sino ou de um aviso do aparelho.
enum TipoAviso { atividade, importancia }

/// Notificação do sino: início de uma atividade ou lembrete de importância.
class Notificacao {
  const Notificacao({
    required this.id,
    required this.tipo,
    required this.referenciaId,
    required this.titulo,
    required this.mensagem,
    required this.geradaEm,
    required this.lida,
    this.data,
    this.disponivel = true,
  });
  final String id;
  final TipoAviso tipo;

  /// Id da atividade ou da importância de origem.
  final String referenciaId;
  final String titulo;
  final String mensagem;
  final DateTime geradaEm;
  final bool lida;

  /// Data da atividade (só em [TipoAviso.atividade]).
  final DateTime? data;

  /// Falso quando o registro de origem foi excluído.
  final bool disponivel;
}

/// Aviso futuro que o aplicativo agenda no aparelho (barra do Android).
class AvisoAgendado {
  const AvisoAgendado({
    required this.chave,
    required this.tipo,
    required this.referenciaId,
    required this.data,
    required this.titulo,
    required this.mensagem,
    required this.quando,
  });

  /// Identifica a programação; muda quando o aviso é reagendado.
  final String chave;
  final TipoAviso tipo;
  final String referenciaId;
  final DateTime data;
  final String titulo;
  final String mensagem;

  /// Instante do aviso (UTC).
  final DateTime quando;
}

// ---------------------------------------------------------------------------
// Formulários (dados enviados ao repositório)
// ---------------------------------------------------------------------------

class AtividadeForm {
  const AtividadeForm({
    required this.nome,
    required this.categoria,
    required this.prioridade,
    required this.data,
    required this.inicio,
    required this.fim,
    this.descricao = '',
    this.periodicidade = Periodicidade.nenhuma,
    this.dataFinal,
  });
  final String nome;
  final String categoria;
  final Prioridade prioridade;
  final DateTime data;
  final int inicio;
  final int fim;
  final String descricao;
  final Periodicidade periodicidade;
  final DateTime? dataFinal;
}

class ImportanciaForm {
  const ImportanciaForm({
    required this.nome,
    required this.categoria,
    required this.data,
    this.temDespesa = false,
    this.valorPrevisto = 0,
    this.horario,
    this.periodicidade = Periodicidade.nenhuma,
    this.dataFinal,
    this.descricao = '',
  });
  final String nome;
  final String categoria;
  final DateTime data;
  final bool temDespesa;
  final int valorPrevisto;
  final int? horario;
  final Periodicidade periodicidade;
  final DateTime? dataFinal;
  final String descricao;
}

class MovimentacaoForm {
  const MovimentacaoForm({
    required this.tipo,
    required this.nome,
    required this.valor,
    required this.categoria,
    required this.data,
    this.descricao = '',
    this.contraparte = '',
    this.forma,
    this.importanciaId,
  });
  final TipoMov tipo;
  final String nome;
  final int valor;
  final String categoria;
  final DateTime data;
  final String descricao;
  final String contraparte;
  final String? forma;
  final String? importanciaId;
}

// ---------------------------------------------------------------------------
// Consultas e resumos
// ---------------------------------------------------------------------------

enum SituacaoFiltro {
  todas('Todas'),
  pendentes('Pendentes'),
  concluidas('Concluídas');

  const SituacaoFiltro(this.rotulo);
  final String rotulo;
}

enum OrdemAtividade {
  horario('Horário inicial'),
  prioridade('Prioridade'),
  recentes('Mais recentes');

  const OrdemAtividade(this.rotulo);
  final String rotulo;
}

class FiltroAtividades {
  const FiltroAtividades({
    required this.data,
    this.categoria,
    this.situacao = SituacaoFiltro.todas,
    this.prioridade,
    this.busca = '',
    this.ordem = OrdemAtividade.horario,
  });
  final DateTime data;
  final String? categoria;
  final SituacaoFiltro situacao;
  final Prioridade? prioridade;
  final String busca;
  final OrdemAtividade ordem;

  /// Há algum filtro ativo além da data (a ordenação não conta).
  bool get filtrado =>
      categoria != null ||
      situacao != SituacaoFiltro.todas ||
      prioridade != null ||
      busca.trim().isNotEmpty;

  FiltroAtividades copiar({
    DateTime? data,
    Object? categoria = _n,
    SituacaoFiltro? situacao,
    Object? prioridade = _n,
    String? busca,
    OrdemAtividade? ordem,
  }) => FiltroAtividades(
    data: data ?? this.data,
    categoria: identical(categoria, _n) ? this.categoria : categoria as String?,
    situacao: situacao ?? this.situacao,
    prioridade: identical(prioridade, _n)
        ? this.prioridade
        : prioridade as Prioridade?,
    busca: busca ?? this.busca,
    ordem: ordem ?? this.ordem,
  );

  FiltroAtividades limpo() => FiltroAtividades(data: data, ordem: ordem);
}

const _n = Object();

class ConsultaAtividades {
  const ConsultaAtividades({
    required this.itens,
    required this.total,
    required this.concluidas,
    required this.pendentes,
    required this.minutos,
  });
  final List<Atividade> itens;
  final int total;
  final int concluidas;
  final int pendentes;
  final int minutos;

  bool get temMais => itens.length < total;
}

class PendenciasAnteriores {
  const PendenciasAnteriores({required this.quantidade, this.maisAntiga});
  final int quantidade;
  final DateTime? maisAntiga;
}

enum FiltroImportancia {
  todos('Todos'),
  hoje('Vencendo hoje'),
  mes('Este mês'),
  proximos('Próximos'),
  concluidos('Concluídos'),
  atrasados('Atrasados');

  const FiltroImportancia(this.rotulo);
  final String rotulo;
}

class ResumoDia {
  const ResumoDia({required this.receitas, required this.despesas});
  final int receitas;
  final int despesas;
  int get saldo => receitas - despesas;
}

class DiaFinanceiro {
  const DiaFinanceiro(this.dia, this.receitas, this.despesas);
  final int dia;
  final int receitas;
  final int despesas;
}

class CategoriaTotal {
  const CategoriaTotal(this.categoria, this.total);
  final String categoria;
  final int total;
}

class Comparacao {
  const Comparacao({this.percentual, this.mensagem, this.intervalo = ''});

  /// Variação em %; null quando não há base ou o mês é futuro.
  final double? percentual;

  /// Texto alternativo ("Sem base de comparação"...).
  final String? mensagem;

  /// Ex.: "01–29/08".
  final String intervalo;
}

class ResumoFinanceiro {
  const ResumoFinanceiro({
    required this.ano,
    required this.mes,
    required this.receitas,
    required this.despesas,
    this.saldoAnterior = 0,
    required this.compReceitas,
    required this.compDespesas,
    required this.dias,
    required this.categorias,
  });
  final int ano;
  final int mes;
  final int receitas;
  final int despesas;

  /// Tudo o que foi recebido e pago antes deste mês (9.2.9).
  final int saldoAnterior;
  final Comparacao compReceitas;
  final Comparacao compDespesas;
  final List<DiaFinanceiro> dias;
  final List<CategoriaTotal> categorias;

  /// Resultado do mês isolado (receitas − despesas).
  int get saldo => receitas - despesas;

  /// O que realmente sobra: o saldo dos meses anteriores mais o do mês.
  int get saldoAcumulado => saldoAnterior + saldo;
}

class FiltroMov {
  const FiltroMov({
    required this.ano,
    required this.mes,
    this.busca = '',
    this.tipo,
    this.categoria,
  });
  final int ano;
  final int mes;
  final String busca;
  final TipoMov? tipo;
  final String? categoria;

  bool get filtrado =>
      busca.trim().isNotEmpty || tipo != null || categoria != null;
}

class ConsultaMov {
  const ConsultaMov({required this.itens, required this.total});
  final List<Movimentacao> itens;
  final int total;
  bool get temMais => itens.length < total;
}

// ======================================================= Assistente de voz

/// Etapa da conversa com a assistente (definida pela API).
enum EtapaAssistente {
  coletando,
  revisao,
  concluida,
  cancelada;

  bool get encerrada => this == concluida || this == cancelada;
}

/// O que a conversa da assistente está cadastrando.
enum TipoCadastroVoz {
  atividade('Atividade cadastrada com sucesso'),
  importancia('Importância cadastrada com sucesso'),
  receita('Receita cadastrada com sucesso'),
  despesa('Despesa cadastrada com sucesso');

  const TipoCadastroVoz(this.mensagemSucesso);

  /// Mesma mensagem do formulário manual (6.4.9, 8.5.7, 10.4.4, 11.4.5).
  final String mensagemSucesso;
}

/// Estado de uma conversa da assistente após um turno.
class SessaoAssistente {
  const SessaoAssistente({
    required this.id,
    required this.etapa,
    required this.versao,
    required this.mensagem,
    this.tipo,
    this.registroId,
    this.atividadeId,
    this.data,
  });

  final String id;
  final EtapaAssistente etapa;

  /// Turno lido; enviado de volta para que um "sim" valha só para ele.
  final int versao;

  /// O que a assistente diz agora (pergunta, resumo ou conclusão).
  final String mensagem;

  /// Tipo do cadastro, quando já definido na conversa.
  final TipoCadastroVoz? tipo;

  /// Registro gravado (atividade, importância ou movimentação), quando
  /// [etapa] é concluída.
  final String? registroId;

  /// Atividade gravada (mantido por compatibilidade; ver [registroId]).
  final String? atividadeId;

  /// Data já entendida (para abrir a tela certa nesse dia ou mês).
  final DateTime? data;
}
