import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/reminder_provider.dart';

/// Tarjeta para Ajustes/Perfil: activar el recordatorio diario y elegir la hora.
/// En modo debug muestra además dos botones para probar la notificación.
/// Usa los colores del tema de la app, no define colores propios.
class ReminderSettingsCard extends StatelessWidget {
  const ReminderSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final reminder = context.watch<ReminderProvider>();
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('Recordatorio diario'),
              subtitle: const Text(
                'Una sola notificación al día, a la hora que elijas. '
                'Si ya escribiste hoy, no te la enviamos.',
              ),
              value: reminder.enabled,
              onChanged: (value) async {
                final ok = await reminder.setEnabled(value);
                if (!ok && value && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Para recibir el recordatorio, activa las notificaciones '
                        'de Marea en los ajustes del teléfono.',
                      ),
                    ),
                  );
                }
              },
            ),
            if (reminder.enabled)
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Hora del recordatorio'),
                trailing: Text(
                  reminder.time.format(context),
                  style: theme.textTheme.titleMedium,
                ),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: reminder.time,
                  );
                  if (picked != null) await reminder.setTime(picked);
                },
              ),
            if (kDebugMode) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Solo debug', style: theme.textTheme.labelMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text('Lanzar ahora'),
                          onPressed: reminder.debugShowNow,
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('En ~1 min'),
                          onPressed: () async {
                            await reminder
                                .debugScheduleIn(const Duration(minutes: 1));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Programada. Manda la app a segundo plano '
                                    'o bloquea el teléfono y espera.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
