import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../flows/notifications/screens/notifications_screen.dart';
import '../providers/notifications_provider.dart';

// Navigator global de la app. Sirve para abrir una pantalla desde fuera del
// árbol de widgets, por ejemplo al tocar un aviso de la barra del celular.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

// Se llama al tocar un aviso de la barra del celular: lo marca como leído y
// abre la pantalla de notificaciones.
void openNotificationsFromTap(String? notificationId) {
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
