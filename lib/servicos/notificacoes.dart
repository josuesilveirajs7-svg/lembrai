import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../links.dart';
import '../modelos.dart';

class Aviso {
  final DateTime quando;
  final String titulo, corpo, eventoId;
  Aviso(this.quando, this.titulo, this.corpo, this.eventoId);
}

/// Próximos avisos, do mais cedo ao mais tarde.
List<Aviso> proximosAvisos(
  List<Evento> eventos,
  DateTime agora, {
  int dias = 90,
  required int maximo,
}) {
  final avisos = <Aviso>[];
  // A janela vai uma semana além, por causa dos lembretes antecipados.
  for (final o in ocorrenciasDe(eventos, agora, somaDias(agora, dias + 7))) {
    // Dia inteiro avisa às 9h.
    final base = o.evento.diaInteiro
        ? DateTime(o.inicio.year, o.inicio.month, o.inicio.day, 9)
        : o.inicio;
    for (final m in o.evento.lembretes) {
      final q = base.subtract(Duration(minutes: m));
      if (!q.isAfter(agora)) continue;
      final dia = DateFormat("EEE, d 'de' MMM", 'pt_BR').format(o.inicio);
      avisos.add(
        Aviso(
          q,
          semEnderecos(o.evento.titulo),
          [
            o.evento.diaInteiro
                ? dia
                : '$dia, ${DateFormat.Hm().format(o.inicio)}',
            if (o.evento.local.isNotEmpty) semEnderecos(o.evento.local),
          ].join(' · '),
          o.evento.id,
        ),
      );
    }
  }
  avisos.sort((a, b) => a.quando.compareTo(b.quando));
  return avisos.take(maximo).toList();
}

class Notificacoes {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _pronto = false;
  Future<void> _fila = Future.value();

  Future<void> inicia(void Function(String eventoId) aoTocar) async {
    if (kIsWeb) return;
    tzdata.initializeTimeZones();
    try {
      final z = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(z.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notificacao'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) aoTocar(r.payload!);
      },
    );
    _pronto = true;
    final abriu = await _plugin.getNotificationAppLaunchDetails();
    final p = abriu?.notificationResponse?.payload;
    if (abriu?.didNotificationLaunchApp == true && p != null) aoTocar(p);
  }

  Future<void> pedePermissao() async {
    if (!_pronto) return;
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, sound: true, badge: true);
  }

  /// Refaz todos os avisos agendados.
  void reagenda(List<Evento> eventos) {
    if (!_pronto) return;
    _fila = _fila.then((_) => _reagenda(eventos)).catchError((Object e) {
      debugPrint('Falha ao agendar avisos: $e');
    });
  }

  Future<void> _reagenda(List<Evento> eventos) async {
    await _plugin.cancelAllPendingNotifications();
    // O iPhone guarda no máximo 64 avisos por app.
    final maximo = defaultTargetPlatform == TargetPlatform.iOS ? 60 : 300;
    final avisos = proximosAvisos(eventos, DateTime.now(), maximo: maximo);
    var id = 1;
    for (final a in avisos) {
      final q = a.quando;
      await _plugin.zonedSchedule(
        id: id++,
        title: a.titulo,
        body: a.corpo,
        payload: a.eventoId,
        scheduledDate: tz.TZDateTime(
          tz.local,
          q.year,
          q.month,
          q.day,
          q.hour,
          q.minute, //
        ),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'compromissos',
            'Compromissos',
            channelDescription: 'Lembretes da agenda',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    }
  }
}
