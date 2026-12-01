import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/app_navigator.dart';
import 'services/local_notification_service.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'providers/reminder_provider.dart';
// Ajusta esta ruta según la ubicación real de tu archivo:
// import 'flows/mental_health_map/screens/firestore_seed_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // funcion que se ejecuta al recibir una notificacion
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Inicializa el plugin de notificaciones locales (ÚNICO lugar donde se hace).
  // El recordatorio diario reutiliza este mismo plugin.
  await LocalNotificationService.instance.init(
    onTap: openNotificationsFromTap,
  );

  // Recordatorio diario: se activa al iniciar sesión y se cancela al cerrarla.
  // Va DESPUÉS de LocalNotificationService.init (depende de que el plugin esté listo).
  final reminder = ReminderProvider();
  FirebaseAuth.instance.authStateChanges().listen((user) {
    if (user == null) {
      reminder.detach();
    } else {
      reminder.attach(user.uid);
    }
  });

  if (kDebugMode) {
    try {
      // Descomenta cuando se importa firestore_seed_data.dart:
      // await seedJaliscoCareCenters(FirebaseFirestore.instance);
    } catch (e) {
      debugPrint('No se pudo ejecutar seedJaliscoCareCenters: $e');
    }
  }

  runApp(
    // ReminderProvider queda por encima de MareaApp, así que cualquier pantalla
    // puede hacer context.read<ReminderProvider>() sin tocar app.dart.
    ChangeNotifierProvider<ReminderProvider>.value(
      value: reminder,
      child: const MareaApp(),
    ),
  );

  // Si la app estaba cerrada y la persona tocó el recordatorio, abre el diario.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => openDiaryIfLaunchedByReminder(),
  );
}

// muestra en consola la notificacion recibida
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print("Title del mensaje: ${message.notification?.title}");
  print("Body del mensaje: ${message.notification?.body}");
  print("ID del mensaje: ${message.messageId}");
}
