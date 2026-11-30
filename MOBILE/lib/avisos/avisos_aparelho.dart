import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_dados;
import 'package:timezone/timezone.dart' as tz;

import '../models/modelos.dart';

/// Toque do usuário numa notificação do aparelho.
class ToqueAviso {
  const ToqueAviso({
    required this.tipo,
    required this.referenciaId,
    required this.data,
  });

  final TipoAviso tipo;
  final String referenciaId;
  final DateTime data;

  Map<String, Object> paraJson() => {
    'tipo': tipo.name,
    'id': referenciaId,
    'data':
        '${data.year.toString().padLeft(4, '0')}-'
        '${data.month.toString().padLeft(2, '0')}-'
        '${data.day.toString().padLeft(2, '0')}',
  };

  /// `null` se o conteúdo não for de um aviso deste aplicativo.
  static ToqueAviso? deJson(String? texto) {
    if (texto == null || texto.isEmpty) return null;
    try {
      final j = jsonDecode(texto) as Map<String, dynamic>;
      final partes = (j['data'] as String).split('-').map(int.parse).toList();
      return ToqueAviso(
        tipo: TipoAviso.values.byName(j['tipo'] as String),
        referenciaId: j['id'] as String,
        data: DateTime(partes[0], partes[1], partes[2]),
      );
    } on Object {
      return null;
    }
  }
}

/// Notificações na barra do aparelho, agendadas a partir da agenda da API.
///
/// O próprio sistema dispara cada aviso na hora, mesmo com o aplicativo
/// fechado ou depois de reiniciar o aparelho.
abstract class AvisosAparelho {
  /// Falso onde não há notificação agendada (web, testes).
  bool get suportado;

  /// Prepara o canal e registra o tratamento do toque.
  Future<void> iniciar(void Function(ToqueAviso) aoTocar);

  /// Toque que abriu o aplicativo (se ele estava fechado).
  Future<ToqueAviso?> toqueDeAbertura();

  /// Pede a permissão de notificações (Android 13+); devolve se ficou ativa.
  Future<bool> pedirPermissao();

  /// Deixa agendados exatamente os [avisos] futuros informados.
  Future<void> sincronizar(List<AvisoAgendado> avisos);

  /// Remove todos os avisos agendados (ao sair da conta).
  Future<void> limpar();
}

/// Fábrica substituível nos testes.
AvisosAparelho Function() criarAvisosAparelho = () =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? AvisosAndroid()
    : AvisosIndisponiveis();

/// Sem notificações no aparelho: o sino continua funcionando.
class AvisosIndisponiveis implements AvisosAparelho {
  @override
  bool get suportado => false;

  @override
  Future<void> iniciar(void Function(ToqueAviso) aoTocar) async {}

  @override
  Future<ToqueAviso?> toqueDeAbertura() async => null;

  @override
  Future<bool> pedirPermissao() async => false;

  @override
  Future<void> sincronizar(List<AvisoAgendado> avisos) async {}

  @override
  Future<void> limpar() async {}
}

/// Identificador numérico estável (FNV-1a de 31 bits) a partir da chave.
int idDoAviso(String chave) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(chave)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// Conteúdo guardado em cada notificação: identifica o destino do toque e
/// permite saber se uma notificação agendada ainda está atual.
String conteudoDoAviso(AvisoAgendado a) => jsonEncode({
  ...ToqueAviso(
    tipo: a.tipo,
    referenciaId: a.referenciaId,
    data: a.data,
  ).paraJson(),
  'chave': a.chave,
  'titulo': a.titulo,
  'mensagem': a.mensagem,
});

class AvisosAndroid implements AvisosAparelho {
  AvisosAndroid({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Margem abaixo do limite de alarmes por aplicativo de alguns aparelhos.
  static const limite = 200;
  static const _canal = AndroidNotificationChannel(
    'lembretes',
    'Lembretes',
    description: 'Hora das atividades e vencimento das importâncias',
    importance: Importance.high,
  );

  /// Detalhes de um aviso; o texto longo repete a mensagem para que ela
  /// continue visível com a notificação expandida.
  static NotificationDetails detalhes(AvisoAgendado a) => NotificationDetails(
    android: AndroidNotificationDetails(
      _canal.id,
      _canal.name,
      channelDescription: _canal.description,
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_notificacao',
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(a.mensagem),
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _iniciado = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  bool get suportado => true;

  @override
  Future<void> iniciar(void Function(ToqueAviso) aoTocar) async {
    if (_iniciado) return;
    tz_dados.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notificacao'),
      ),
      onDidReceiveNotificationResponse: (resposta) {
        final toque = ToqueAviso.deJson(resposta.payload);
        if (toque != null) aoTocar(toque);
      },
    );
    await _android?.createNotificationChannel(_canal);
    _iniciado = true;
  }

  @override
  Future<ToqueAviso?> toqueDeAbertura() async {
    final detalhes = await _plugin.getNotificationAppLaunchDetails();
    if (detalhes == null || !detalhes.didNotificationLaunchApp) return null;
    return ToqueAviso.deJson(detalhes.notificationResponse?.payload);
  }

  @override
  Future<bool> pedirPermissao() async {
    final android = _android;
    if (android == null) return false;
    if (await android.areNotificationsEnabled() ?? false) return true;
    return await android.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> sincronizar(List<AvisoAgendado> avisos) async {
    final agora = DateTime.now().toUtc();
    final desejados = <int, AvisoAgendado>{};
    for (final a in avisos) {
      if (!a.quando.isAfter(agora)) continue;
      desejados[idDoAviso(a.chave)] = a;
      if (desejados.length >= limite) break;
    }
    final agendados = {
      for (final p in await _plugin.pendingNotificationRequests())
        p.id: p.payload,
    };
    for (final id in agendados.keys) {
      if (!desejados.containsKey(id)) await _plugin.cancel(id: id);
    }
    // Alarme exato quando permitido; senão, o sistema pode atrasar alguns
    // minutos para economizar bateria.
    final exato = await _android?.canScheduleExactNotifications() ?? false;
    final modo = exato
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    for (final MapEntry(key: id, value: a) in desejados.entries) {
      final conteudo = conteudoDoAviso(a);
      if (agendados[id] == conteudo) continue;
      await _plugin.zonedSchedule(
        id: id,
        title: a.titulo,
        body: a.mensagem,
        payload: conteudo,
        scheduledDate: tz.TZDateTime.from(a.quando, tz.UTC),
        notificationDetails: detalhes(a),
        androidScheduleMode: modo,
      );
    }
  }

  @override
  Future<void> limpar() => _plugin.cancelAllPendingNotifications();
}
