import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/app_notification.dart';

// Lo que necesita el provider para avisar en la barra del celular. Se separa
// en una clase abstracta para poder probar el provider sin el plugin.
abstract class NotificationPresenter {
  Future<void> requestPermission();
  Future<void> show(AppNotification notification);
}

// Muestra las notificaciones de Marea en la barra de notificaciones del
// sistema (Android e iOS) con flutter_local_notifications.
//
// Si la plataforma no lo soporta (web, escritorio) o el usuario no dio
// permiso, no hace nada: las notificaciones siguen viéndose dentro de la app.
class LocalNotificationService implements NotificationPresenter {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  // Mismo id que `default_notification_channel_id` en AndroidManifest.xml.
  static const channelId = 'marea_notifications';
  static const _channelName = 'Notificaciones de Marea';
  static const _channelDescription =
      'Mensajes, grupos y avisos de tu actividad en Marea.';
  // Archivo android/app/src/main/res/drawable/ic_stat_marea.xml
  static const _androidIcon = 'ic_stat_marea';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  // Se llama una vez al abrir la app. [onTap] recibe el id de la notificación
  // (el mismo de Firestore) cuando el usuario toca el aviso de la barra.
  Future<void> init({void Function(String? notificationId)? onTap}) async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
        // El permiso se pide en requestPermission(), no al iniciar.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) =>
            onTap?.call(response.payload),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notificaciones del sistema no disponibles: $e');
    }
  }

  // Android 13+ y iOS piden permiso al usuario. En Android 12 o menor no hace
  // falta. Si el usuario dice que no, show() simplemente no se ve.
  @override
  Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('No se pudo pedir el permiso de notificaciones: $e');
    }
  }

  @override
  Future<void> show(AppNotification notification) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: notificationIdFor(notification.id),
        title: notification.title,
        body: notification.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            icon: _androidIcon,
            // Marea es una app de salud mental: en pantalla bloqueada el
            // contenido se oculta si el usuario así lo tiene configurado.
            visibility: NotificationVisibility.private,
            styleInformation: BigTextStyleInformation(notification.body),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentList: true,
            presentSound: true,
          ),
        ),
        payload: notification.id,
      );
    } catch (e) {
      debugPrint('No se pudo mostrar la notificación del sistema: $e');
    }
  }

  // El sistema pide un id entero de 32 bits; se saca del id de Firestore con
  // un hash fijo (FNV-1a), igual en cada ejecución. Dos avisos con el mismo id
  // de Firestore se reemplazan en vez de duplicarse en la barra.
  @visibleForTesting
  static int notificationIdFor(String firestoreId) {
    var hash = 0x811c9dc5;
    for (final unit in firestoreId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
