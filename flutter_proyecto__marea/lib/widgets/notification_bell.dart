import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/app_theme.dart';
import '../flows/notifications/screens/notifications_screen.dart';
import '../providers/notifications_provider.dart';
import 'diary_widgets.dart';

// Punto rojo que avisa que hay algo pendiente.
class NotificationDot extends StatelessWidget {
  const NotificationDot({super.key, this.size = 11, this.borderColor});

  static const dotKey = Key('notification-dot');

  final double size;
  // Color del aro: el del fondo, para que el punto se vea recortado.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: dotKey,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.alert,
        shape: BoxShape.circle,
        border: Border.all(
          color: borderColor ?? Theme.of(context).scaffoldBackgroundColor,
          width: 2,
        ),
      ),
    );
  }
}

// Icono de notificaciones del encabezado. Muestra un punto rojo mientras haya
// notificaciones sin leer y abre la pantalla de notificaciones al tocarlo.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, this.onPressed});

  // Por defecto abre NotificationsScreen.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final unread = context.select<NotificationsProvider, int>(
      (provider) => provider.unreadCount,
    );

    return Semantics(
      label: unread == 0
          ? 'Notificaciones'
          : unread == 1
          ? 'Notificaciones, 1 sin leer'
          : 'Notificaciones, $unread sin leer',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          RoundIconButton(
            icon: Icons.notifications_none,
            onPressed:
                onPressed ??
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                ),
          ),
          if (unread > 0)
            Positioned(
              top: 9,
              right: 10,
              // IgnorePointer: el toque llega al botón, no al punto.
              child: IgnorePointer(
                child: NotificationDot(borderColor: surfaceColor(context)),
              ),
            ),
        ],
      ),
    );
  }
}
