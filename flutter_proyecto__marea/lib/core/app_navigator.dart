import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../flows/notifications/screens/notifications_screen.dart';
import '../providers/notifications_provider.dart';
import '../services/reminder_service.dart';
// TODO: importa aquí la pantalla donde se crea el registro de hoy, por ejemplo:
// import '../flows/diary/screens/new_record_screen.dart';

// Navigator global de la app. Sirve para abrir una pantalla desde fuera del
// árbol de widgets, por ejemplo al tocar un aviso de la barra del celular.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

// Se llama al tocar un aviso de la barra del celular: lo marca como leído y
// abre la pantalla de notificaciones.
void openNotificationsFromTap(String? notificationId) {
  // El recordatorio diario NO es una notificación de Firestore: no hay nada que
  // marcar como leído y debe llevar al diario, no a la lista de notificaciones.
  if (notificationId == ReminderService.payloadDiary) {
    openDiaryFromReminder();
    return;
  }

  final context = appNavigatorKey.currentContext;
  final navigator = appNavigatorKey.currentState;
  if (context == null || navigator == null) return;

  if (notificationId != null) {
    // Si falla (sin internet), el aviso queda sin leer; no pasa nada grave.
    context.read<NotificationsProvider>().markAsRead(notificationId).ignore();
  }
  navigator.push(
    MaterialPageRoute(builder: (_) => const NotificationsScreen()),
  );
}

// Se llama al tocar el recordatorio diario. Debe abrir la pantalla para crear
// (o editar) el registro de hoy.
void openDiaryFromReminder() {
  // ignore: unused_local_variable
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) return;

  // TODO: descomenta y ajusta a su pantalla real del diario.
  // navigator.push(
  //   MaterialPageRoute(builder: (_) => const NewRecordScreen()),
  // );
}

// Si la app estaba CERRADA y la persona la abrió tocando el recordatorio, el
// plugin no llama a onTap: hay que preguntarlo aparte. Se llama desde main.dart
// después del primer frame.
Future<void> openDiaryIfLaunchedByReminder() async {
  final payload = await ReminderService.instance.launchPayload();
  if (payload == ReminderService.payloadDiary) {
    openDiaryFromReminder();
  }
}
