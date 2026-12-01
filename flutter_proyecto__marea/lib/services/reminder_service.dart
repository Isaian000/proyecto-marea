import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

/// Preferencias del recordatorio de una persona (se guardan solo en el teléfono).
class ReminderPrefs {
  final bool enabled;
  final int hour;
  final int minute;

  /// Por defecto apagado: la persona decide si quiere recibirlo (opt-in).
  const ReminderPrefs({this.enabled = false, this.hour = 20, this.minute = 0});

  ReminderPrefs copyWith({bool? enabled, int? hour, int? minute}) {
    return ReminderPrefs(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }
}

/// Recordatorio diario de Marea.
///
/// Principios (cuidamos la salud y la ansiedad de quien usa la app):
///  * UNA sola notificación al día, a la hora que la persona elige.
///  * Si ya escribió su registro de hoy, no llega: se programa desde mañana.
///  * Máximo [_daysAhead] días seguidos sin abrir la app; después, silencio.
///    (No hay "rachas", ni culpa, ni insistencia.)
///  * Mensajes suaves y neutros: la notificación se ve en la pantalla de bloqueo,
///    así que nunca mencionan ansiedad, depresión ni nada sensible.
///  * Todo es local: funciona sin internet y no sale información del teléfono.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const String payloadDiary = 'open_diary';

  static const String _channelId = 'daily_reminder';
  static const String _channelName = 'Recordatorio diario';
  static const String _channelDesc =
      'Un recordatorio suave al día para registrar cómo te sientes.';

  // IDs de notificación. 1000 = pruebas de debug; 1001..1003 = recordatorios.
  static const int _debugId = 1000;
  static const int _baseId = 1001;
  static const int _daysAhead = 3;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void> _last = Future<void>.value();

  // ---------------------------------------------------------------- mensajes

  static const List<(String, String)> _messages = [
    ('Marea', '¿Cómo va tu día? Si quieres, cuéntalo aquí.'),
    ('Un momento para ti', 'Tómate un minuto para notar cómo te sientes hoy.'),
    ('Tu diario te espera', 'Sin prisa: una nota corta es suficiente.'),
    ('Marea', 'Respira hondo. ¿Qué emoción te acompañó hoy?'),
    ('Un espacio tranquilo', 'Cuando quieras, escribe cómo estuvo tu día.'),
    ('Marea', 'No hay respuestas correctas, solo cómo te sientes hoy.'),
    ('Pausa del día', '¿Qué te gustaría recordar de hoy?'),
  ];

  (String, String) _messageFor(DateTime day) {
    final dayOfYear = day.difference(DateTime(day.year)).inDays;
    return _messages[dayOfYear % _messages.length];
  }

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      // Importancia normal: suena suave pero no salta como pop-up sobre otras apps.
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
      enableVibration: false,
      // Igual que LocalNotificationService: contenido oculto si el teléfono
      // tiene la pantalla de bloqueo configurada como privada.
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
    ),
  );

  // ------------------------------------------------------------------ plugin
  // OJO: este servicio NO inicializa el plugin. Usa el que ya inicializa
  // LocalNotificationService en main.dart (el plugin es un singleton), así no
  // se pisa su callback de toque (openNotificationsFromTap).

  /// Payload de la notificación que abrió la app desde cerrada (o null).
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details!.notificationResponse?.payload;
    }
    return null;
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(
              alert: true, badge: false, sound: true) ??
          false;
    }
    return false;
  }

  // ------------------------------------------------------------- preferencias

  Future<ReminderPrefs> loadPrefs(String uid) async {
    final p = await SharedPreferences.getInstance();
    return ReminderPrefs(
      enabled: p.getBool('reminderEnabled_$uid') ?? false,
      hour: p.getInt('reminderHour_$uid') ?? 20,
      minute: p.getInt('reminderMinute_$uid') ?? 0,
    );
  }

  Future<void> savePrefs(String uid, ReminderPrefs prefs) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('reminderEnabled_$uid', prefs.enabled);
    await p.setInt('reminderHour_$uid', prefs.hour);
    await p.setInt('reminderMinute_$uid', prefs.minute);
  }

  // -------------------------------------------------------------- programación

  /// Reprograma los próximos recordatorios. Llamar al iniciar sesión, al volver
  /// a la app y al guardar el registro de hoy (con `wroteToday: true`).
  ///
  /// Las llamadas se encolan para que no se pisen entre sí.
  Future<void> sync(String uid, {bool? wroteToday}) {
    _last = _last.then((_) => _sync(uid, wroteToday));
    return _last;
  }

  Future<void> _sync(String uid, bool? wroteToday) async {
    if (kIsWeb) return;
    try {
      await _cancelScheduled();

      final prefs = await loadPrefs(uid);
      if (!prefs.enabled) return;

      final done = wroteToday ?? await _hasRecordToday(uid);
      final now = DateTime.now();
      var first = DateTime(now.year, now.month, now.day, prefs.hour, prefs.minute);

      // Si ya escribió hoy, o la hora de hoy ya pasó: empezamos mañana.
      if (done || !first.isAfter(now)) {
        first = DateTime(now.year, now.month, now.day + 1, prefs.hour, prefs.minute);
      }

      for (var i = 0; i < _daysAhead; i++) {
        final when = DateTime(
            first.year, first.month, first.day + i, prefs.hour, prefs.minute);
        await _schedule(_baseId + i, when);
      }
    } catch (e, st) {
      debugPrint('ReminderService.sync falló: $e\n$st');
    }
  }

  Future<void> _schedule(int id, DateTime when) async {
    final (title, body) = _messageFor(when);
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      // Truco: programamos un instante absoluto (UTC) calculado con la hora local
      // del teléfono. Así no hace falta el paquete flutter_timezone. Si cambia el
      // horario de verano, se corrige solo la próxima vez que se abra la app.
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: _details,
      // "Inexact" = no requiere el permiso de alarmas exactas en Android 12+.
      // Puede llegar con unos minutos de diferencia, lo cual es perfecto aquí.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payloadDiary,
    );
  }

  Future<void> _cancelScheduled() async {
    for (var i = 0; i < _daysAhead; i++) {
      await _plugin.cancel(id: _baseId + i);
    }
  }

  /// Cancela todo (cerrar sesión).
  Future<void> cancelAll() async {
    if (kIsWeb) return;
    try {
      await _cancelScheduled();
      await _plugin.cancel(id: _debugId);
    } catch (e) {
      debugPrint('ReminderService.cancelAll falló: $e');
    }
  }

  /// ¿Ya existe users/{uid}/records/{yyyy-MM-dd} de hoy?
  /// (Si ya tienen un método para esto en su servicio de registros, pueden usarlo.)
  Future<bool> _hasRecordToday(String uid) async {
    try {
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final id = '${now.year}-${two(now.month)}-${two(now.day)}';
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('records')
          .doc(id)
          .get()
          .timeout(const Duration(seconds: 5));
      return snap.exists;
    } catch (_) {
      return false; // sin internet o timeout: asumimos que aún no escribe
    }
  }

  // -------------------------------------------------------------------- debug
  // Ambos métodos no hacen nada fuera de modo debug, aunque alguien deje
  // el botón visible por error en una build de release.

  /// Muestra la notificación inmediatamente.
  Future<void> debugShowNow() async {
    if (!kDebugMode) return;
    await requestPermission();
    final (title, body) = _messageFor(DateTime.now());
    await _plugin.show(
      id: _debugId,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: payloadDiary,
    );
  }

  /// Programa una notificación de prueba dentro de [delay].
  /// Útil para probarla con la app en segundo plano o con el teléfono bloqueado.
  Future<void> debugScheduleIn(Duration delay) async {
    if (!kDebugMode) return;
    await requestPermission();
    await _schedule(_debugId, DateTime.now().add(delay));
  }
}
