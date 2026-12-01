import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/notifications_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../widgets/diary_widgets.dart';
import '../../../widgets/profile_widgets.dart';
import '../../../widgets/settings_widgets.dart';
import '../../../widgets/reminder_settings_card.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../mental_health_map/screens/care_centers_map_page.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  void _open(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => page));
  }

  void _changeDarkMode(bool value) {
    context.read<ThemeProvider>().setDark(value);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      children: [
        const TopHeader(
          title: 'Ajustes',
          subtitle: 'Personaliza tu experiencia',
          showProfile: true,
        ),
        const SizedBox(height: 28),
        const SettingsSectionTitle('Apariencia'),
        SettingsSwitchTile(
          icon: Icons.dark_mode_outlined,
          title: 'Modo oscuro',
          subtitle: 'Usa colores oscuros en toda la app',
          value: context.watch<ThemeProvider>().isDark,
          onChanged: _changeDarkMode,
        ),
        const SizedBox(height: 28),
        const SettingsSectionTitle('Cuenta'),
        ProfileOption(
          icon: Icons.person_outline,
          label: 'Mi perfil',
          onTap: () => _open(const ProfileScreen()),
        ),
        const SizedBox(height: 12),
        ProfileOption(
          icon: Icons.notifications_none,
          label: 'Notificaciones',
          showBadge: context.select<NotificationsProvider, bool>(
            (provider) => provider.hasUnread,
          ),
          onTap: () => _open(const NotificationsScreen()),
        ),
        const SizedBox(height: 12),
        ProfileOption(
          icon: Icons.timer,
          label: 'Recordatorios',
          onTap: () => _open(const ReminderSettingsCard()),
        ),
        const SizedBox(height: 12),
        ProfileOption(
          icon: Icons.map,
          label: 'Centros de apoyo cercanos',
          onTap: () => _open(const CareCentersMapPage()),
        ),
        const SizedBox(height: 12),
        ProfileOption(
          icon: Icons.logout,
          label: 'Cerrar sesión',
          onTap: () => logOut(context),
        ),
      ],
    );
  }
}
